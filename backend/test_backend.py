"""Defensive security & regression tests for SoundBloom Backend API.

Executable both directly via `python -m unittest backend/test_backend.py`
and via `pytest`.
"""

import base64
import hashlib
import hmac
import os
import sqlite3
import struct
import tempfile
import time
import unittest
from contextlib import closing
from pathlib import Path
from unittest.mock import patch

os.environ["SOUNDBLOOM_ENV"] = "test"
os.environ["SOUNDBLOOM_JWT_SECRET"] = "test-only-32-byte-minimum-hmac-secret-value"
os.environ["SOUNDBLOOM_DB_PATH"] = str(Path(tempfile.gettempdir()) / "soundbloom_backend_sec_test.sqlite3")

import main as soundbloom_main
from fastapi.testclient import TestClient
from main import app, reset_security_state_for_tests


def _totp_now(secret_b32: str) -> str:
    padded = secret_b32 + "=" * ((8 - len(secret_b32) % 8) % 8)
    key = base64.b32decode(padded)
    counter = int(time.time()) // 30
    msg = struct.pack(">Q", counter)
    digest = hmac.new(key, msg, hashlib.sha1).digest()
    offset = digest[-1] & 0x0F
    code = (
        ((digest[offset] & 0x7F) << 24)
        | (digest[offset + 1] << 16)
        | (digest[offset + 2] << 8)
        | digest[offset + 3]
    )
    return f"{code % 1_000_000:06d}"


class BackendSecurityTests(unittest.TestCase):
    def setUp(self) -> None:
        reset_security_state_for_tests()
        self.tmp_dir = tempfile.TemporaryDirectory()
        db_file = Path(self.tmp_dir.name) / "test.sqlite3"
        os.environ["SOUNDBLOOM_DB_PATH"] = str(db_file)
        self.client = TestClient(app)

    def tearDown(self) -> None:
        self.client.close()
        self.tmp_dir.cleanup()

    def _register_and_login(self, email: str, name: str, pw: str = "StrongPass!2026") -> dict:
        reg = self.client.post(
            "/api/v1/auth/register",
            json={"email": email, "display_name": name, "password": pw},
        )
        self.assertEqual(reg.status_code, 200)
        verify_tok = reg.json().get("devVerificationToken")
        self.assertIsNotNone(verify_tok)
        self.assertEqual(
            self.client.post("/api/v1/auth/verify-email", json={"token": verify_tok}).status_code,
            200,
        )
        login = self.client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": pw, "device_label": "UnitTestPC"},
        )
        self.assertEqual(login.status_code, 200)
        return login.json()

    def test_argon2id_anti_enumeration_refresh_rotation_and_reuse_revocation(self) -> None:
        res1 = self.client.post(
            "/api/v1/auth/register",
            json={"email": "alice@example.com", "display_name": "Alice", "password": "StrongPass!2026"},
        )
        self.assertEqual(res1.status_code, 200)
        # Duplicate email registration must NOT reveal existence via 409 oracle
        res_dup = self.client.post(
            "/api/v1/auth/register",
            json={"email": "alice@example.com", "display_name": "Alice", "password": "StrongPass!2026"},
        )
        self.assertEqual(res_dup.status_code, 200)
        self.assertEqual(res_dup.json()["status"], "verification_pending")

        # Verify password hash stored as Argon2id, never plaintext
        with closing(sqlite3.connect(os.environ["SOUNDBLOOM_DB_PATH"])) as conn:
            phash = conn.execute("SELECT password_hash FROM users WHERE email = 'alice@example.com'").fetchone()[0]
        self.assertTrue(phash.startswith("$argon2id$"))
        self.assertNotIn("StrongPass!2026", phash)

        auth = self._register_and_login("bob@example.com", "Bob")
        old_refresh = auth["refreshToken"]
        rot = self.client.post("/api/v1/auth/refresh", json={"refresh_token": old_refresh})
        self.assertEqual(rot.status_code, 200)
        new_access = rot.json()["accessToken"]

        # Replaying old single-use refresh token triggers reuse detection and revokes family!
        replay = self.client.post("/api/v1/auth/refresh", json={"refresh_token": old_refresh})
        self.assertEqual(replay.status_code, 401)
        sessions = self.client.get(
            "/api/v1/auth/sessions", headers={"Authorization": f"Bearer {new_access}"}
        )
        self.assertEqual(sessions.status_code, 401)

    def test_mfa_totp_password_reset_and_logout_all_devices(self) -> None:
        auth = self._register_and_login("mfa@example.com", "MFAUser")
        headers = {"Authorization": f"Bearer {auth['accessToken']}"}

        setup = self.client.post("/api/v1/auth/mfa/setup", headers=headers)
        self.assertEqual(setup.status_code, 200)
        secret_b32 = setup.json()["secretBase32"]
        code = _totp_now(secret_b32)
        self.assertEqual(
            self.client.post("/api/v1/auth/mfa/enable", headers=headers, json={"code": code}).status_code,
            200,
        )

        # Login without TOTP fails now
        no_totp = self.client.post(
            "/api/v1/auth/login",
            json={"email": "mfa@example.com", "password": "StrongPass!2026"},
        )
        self.assertEqual(no_totp.status_code, 401)

        with_totp = self.client.post(
            "/api/v1/auth/login",
            json={"email": "mfa@example.com", "password": "StrongPass!2026", "totp_code": _totp_now(secret_b32)},
        )
        self.assertEqual(with_totp.status_code, 200)

        # Logout-all revokes all device sessions
        h2 = {"Authorization": f"Bearer {with_totp.json()['accessToken']}"}
        self.assertEqual(self.client.post("/api/v1/auth/logout-all", headers=h2).status_code, 200)
        self.assertEqual(self.client.get("/api/v1/auth/sessions", headers=headers).status_code, 401)

    def test_bola_ownership_rbac_and_workshop_xss_rejection(self) -> None:
        alice = self._register_and_login("alice2@example.com", "Alice2")
        bob = self._register_and_login("bob2@example.com", "Bob2")
        h_alice = {"Authorization": f"Bearer {alice['accessToken']}"}
        h_bob = {"Authorization": f"Bearer {bob['accessToken']}"}

        # BOLA check on synced playlists
        self.assertEqual(
            self.client.put(
                "/api/v1/playlists/pl-1",
                headers=h_alice,
                json={"payloadJson": '{"tracks": ["t1"]}'},
            ).status_code,
            200,
        )
        self.assertEqual(
            self.client.get("/api/v1/playlists/pl-1", headers=h_bob).status_code,
            404,
        )

        # Stored XSS rejected on Workshop publish
        xss = self.client.post(
            "/api/v1/workshop/themes",
            headers=h_alice,
            json={
                "name": "<script>alert(1)</script>",
                "description": "bad",
                "themeJson": '{"schemaVersion": 1, "name": "Ok"}',
            },
        )
        self.assertEqual(xss.status_code, 400)

        # Unknown shader/executable keys rejected in .sbtheme JSON
        evil_key = self.client.post(
            "/api/v1/workshop/themes",
            headers=h_alice,
            json={
                "name": "Valid Name",
                "themeJson": '{"schemaVersion": 1, "name": "Valid", "shaderCode": "evil()"}',
            },
        )
        self.assertEqual(evil_key.status_code, 400)

        # Valid publish + cross-user delete forbidden (BOLA)
        pub = self.client.post(
            "/api/v1/workshop/themes",
            headers=h_alice,
            json={
                "name": "Ice Bloom",
                "description": "Clean preset",
                "themeJson": '{"schemaVersion": 1, "name": "Ice Bloom"}',
            },
        )
        self.assertEqual(pub.status_code, 200)
        tid = pub.json()["id"]
        self.assertEqual(self.client.delete(f"/api/v1/workshop/themes/{tid}", headers=h_bob).status_code, 403)

        # Regular user cannot invoke moderator route (privilege escalation check)
        self.assertEqual(
            self.client.post(
                f"/api/v1/admin/workshop/themes/{tid}/moderation",
                headers=h_bob,
                json={"status": "quarantined"},
            ).status_code,
            403,
        )

        # Account data export & deletion
        exp = self.client.get("/api/v1/account/export", headers=h_alice)
        self.assertEqual(exp.status_code, 200)
        self.assertEqual(len(exp.json()["publishedThemes"]), 1)
        self.assertEqual(self.client.delete("/api/v1/account", headers=h_alice).status_code, 200)
        self.assertEqual(self.client.get("/api/v1/account/export", headers=h_alice).status_code, 401)

    def test_sqli_bruteforce_lockout_and_password_reset_revocation(self) -> None:
        auth = self._register_and_login("reset@example.com", "ResetUser")
        old_headers = {"Authorization": f"Bearer {auth['accessToken']}"}

        # SQL injection attempt in login email fails cleanly without DB error
        sqli = self.client.post(
            "/api/v1/auth/login",
            json={"email": "' OR '1'='1' --", "password": "x"},
        )
        self.assertEqual(sqli.status_code, 401)

        # Brute-force failed logins trigger account lockout (429) after 8 failures
        for _ in range(8):
            r = self.client.post(
                "/api/v1/auth/login",
                json={"email": "reset@example.com", "password": "wrong-password"},
            )
            self.assertEqual(r.status_code, 401)
        locked = self.client.post(
            "/api/v1/auth/login",
            json={"email": "reset@example.com", "password": "StrongPass!2026"},
        )
        self.assertEqual(locked.status_code, 429)

        # Password reset revokes prior active sessions
        reset_req = self.client.post(
            "/api/v1/auth/password-reset/request",
            json={"email": "reset@example.com"},
        )
        self.assertEqual(reset_req.status_code, 200)
        reset_tok = reset_req.json()["devResetToken"]
        confirm = self.client.post(
            "/api/v1/auth/password-reset/confirm",
            json={"token": reset_tok, "new_password": "NewStrongPass!2026"},
        )
        self.assertEqual(confirm.status_code, 200)
        self.assertEqual(self.client.get("/api/v1/auth/sessions", headers=old_headers).status_code, 401)

    def test_workshop_search_versions_reviews_creator_and_sync(self) -> None:
        creator = self._register_and_login("creator@example.com", "AuroraCreator")
        reviewer = self._register_and_login("reviewer@example.com", "ListenerTwo")
        hc = {"Authorization": f"Bearer {creator['accessToken']}"}
        hr = {"Authorization": f"Bearer {reviewer['accessToken']}"}

        # Profile read & update
        self.assertEqual(self.client.get("/api/v1/profile", headers=hc).status_code, 200)
        self.assertEqual(
            self.client.patch("/api/v1/profile", headers=hc, json={"display_name": "Creator Pro"}).status_code,
            200,
        )

        # Publish theme v1.0.0 -> update to v1.1.0
        pub = self.client.post(
            "/api/v1/workshop/themes",
            headers=hc,
            json={
                "name": "Nordic Frost",
                "description": "Cool aurora preset",
                "version": "1.0.0",
                "themeJson": '{"schemaVersion": 1, "name": "Nordic Frost"}',
            },
        )
        self.assertEqual(pub.status_code, 200)
        tid = pub.json()["id"]
        author_id = pub.json()["authorId"]

        # Reviewer cannot update creator's theme
        self.assertEqual(
            self.client.put(
                f"/api/v1/workshop/themes/{tid}",
                headers=hr,
                json={"version": "1.1.0", "themeJson": '{"schemaVersion": 1, "name": "Hijack"}'},
            ).status_code,
            403,
        )
        upd = self.client.put(
            f"/api/v1/workshop/themes/{tid}",
            headers=hc,
            json={"version": "1.1.0", "themeJson": '{"schemaVersion": 1, "name": "Nordic Frost v1.1"}'},
        )
        self.assertEqual(upd.status_code, 200)
        self.assertEqual(upd.json()["version"], "1.1.0")

        # Search Workshop & Creator profile
        found = self.client.get("/api/v1/workshop/themes?search=Nordic").json()
        self.assertEqual(len(found), 1)
        self.assertEqual(found[0]["version"], "1.1.0")

        prof = self.client.get(f"/api/v1/workshop/creators/{author_id}")
        self.assertEqual(prof.status_code, 200)
        self.assertEqual(prof.json()["displayName"], "Creator Pro")

        # Download + Rating/Review
        dl = self.client.post(f"/api/v1/workshop/themes/{tid}/download")
        self.assertEqual(dl.status_code, 200)
        self.assertEqual(dl.json()["downloads"], 1)

        rev = self.client.post(
            f"/api/v1/workshop/themes/{tid}/reviews",
            headers=hr,
            json={"rating": 5, "comment": "Crisp Liquid Glass!"},
        )
        self.assertEqual(rev.status_code, 200)
        self.assertEqual(rev.json()["ratingAvg"], 5.0)
        self.assertEqual(rev.json()["ratingCount"], 1)

        # Favorites & Personal Themes sync
        self.assertEqual(
            self.client.put(
                "/api/v1/sync/favorites",
                headers=hr,
                json={"payloadJson": '["audius:123", "local:456"]'},
            ).status_code,
            200,
        )
        favs = self.client.get("/api/v1/sync/favorites", headers=hr).json()
        self.assertIn("audius:123", favs["payloadJson"])

        self.assertEqual(
            self.client.put(
                "/api/v1/sync/themes/my-custom",
                headers=hr,
                json={"payloadJson": '{"schemaVersion": 1, "name": "My Custom"}'},
            ).status_code,
            200,
        )
        synced_themes = self.client.get("/api/v1/sync/themes", headers=hr).json()
        self.assertEqual(len(synced_themes), 1)


    def test_duplicate_workshop_reports_do_not_inflate_quarantine_count(self) -> None:
        creator = self._register_and_login("theme-owner@example.com", "Theme Owner")
        reporter = self._register_and_login("reporter-once@example.com", "Reporter")
        owner_headers = {"Authorization": f"Bearer {creator['accessToken']}"}
        reporter_headers = {"Authorization": f"Bearer {reporter['accessToken']}"}

        published = self.client.post(
            "/api/v1/workshop/themes",
            headers=owner_headers,
            json={
                "name": "Quiet Glass",
                "themeJson": '{"schemaVersion": 1, "name": "Quiet Glass"}',
            },
        )
        self.assertEqual(published.status_code, 200)
        theme_id = published.json()["id"]

        for _ in range(3):
            response = self.client.post(
                f"/api/v1/workshop/themes/{theme_id}/report",
                headers=reporter_headers,
                json={"reason": "Needs review"},
            )
            self.assertEqual(response.status_code, 200)

        with closing(sqlite3.connect(os.environ["SOUNDBLOOM_DB_PATH"])) as conn:
            count, status = conn.execute(
                "SELECT report_count, moderation_status FROM workshop_themes WHERE id = ?",
                (theme_id,),
            ).fetchone()
        self.assertEqual(count, 1)
        self.assertEqual(status, "approved")

    def test_production_email_tokens_sent_and_not_returned(self) -> None:
        self._register_and_login("reset-recipient@example.com", "Reset Recipient")
        with (
            patch.object(soundbloom_main, "ENV", "production"),
            patch.object(soundbloom_main, "ensure_delivery_configured"),
            patch.object(soundbloom_main, "send_account_token_email") as send,
        ):
            registered = self.client.post(
                "/api/v1/auth/register",
                json={
                    "email": "new-recipient@example.com",
                    "display_name": "New Recipient",
                    "password": "StrongPass!2026",
                },
            )
            self.assertEqual(registered.status_code, 200)
            self.assertNotIn("devVerificationToken", registered.json())

            reset = self.client.post(
                "/api/v1/auth/password-reset/request",
                json={"email": "reset-recipient@example.com"},
            )
            self.assertEqual(reset.status_code, 200)
            self.assertNotIn("devResetToken", reset.json())

        self.assertEqual(send.call_count, 2)
        self.assertEqual(send.call_args_list[0].args[0], "new-recipient@example.com")
        self.assertEqual(send.call_args_list[0].kwargs["purpose"], "verify")
        self.assertEqual(send.call_args_list[1].args[0], "reset-recipient@example.com")
        self.assertEqual(send.call_args_list[1].kwargs["purpose"], "reset")

    def test_production_registration_rolls_back_on_email_failure(self) -> None:
        with (
            patch.object(soundbloom_main, "ENV", "production"),
            patch.object(soundbloom_main, "ensure_delivery_configured"),
            patch.object(
                soundbloom_main,
                "send_account_token_email",
                side_effect=soundbloom_main.EmailDeliveryError("SMTP unavailable"),
            ),
        ):
            response = self.client.post(
                "/api/v1/auth/register",
                json={
                    "email": "unmailed@example.com",
                    "display_name": "Unmailed",
                    "password": "StrongPass!2026",
                },
            )
        self.assertEqual(response.status_code, 503)
        self.assertNotIn("SMTP unavailable", response.text)
        with closing(sqlite3.connect(os.environ["SOUNDBLOOM_DB_PATH"])) as conn:
            count = conn.execute(
                "SELECT COUNT(*) FROM users WHERE email = ?",
                ("unmailed@example.com",),
            ).fetchone()[0]
        self.assertEqual(count, 0)

    def test_production_registration_and_reset_fail_without_smtp(self) -> None:
        with (
            patch.object(soundbloom_main, "ENV", "production"),
            patch.object(
                soundbloom_main,
                "ensure_delivery_configured",
                side_effect=soundbloom_main.EmailDeliveryError("SMTP missing"),
            ),
        ):
            registration = self.client.post(
                "/api/v1/auth/register",
                json={
                    "email": "no-smtp@example.com",
                    "display_name": "No SMTP",
                    "password": "StrongPass!2026",
                },
            )
            reset = self.client.post(
                "/api/v1/auth/password-reset/request",
                json={"email": "unknown@example.com"},
            )
        self.assertEqual(registration.status_code, 503)
        self.assertEqual(reset.status_code, 503)

    def test_postgres_adapter_sets_rls_context_and_rolls_back_on_error(self) -> None:
        recorded_sql: list[tuple[str, tuple[object, ...] | list[object]]] = []
        state = {"committed": 0, "rolled_back": 0, "closed": 0}

        class FakePgConn:
            def execute(self, sql: str, params=()):
                recorded_sql.append((sql, params))
                return self

            def fetchone(self):
                return None

            def fetchall(self):
                return []

            def commit(self) -> None:
                state["committed"] += 1

            def rollback(self) -> None:
                state["rolled_back"] += 1

            def close(self) -> None:
                state["closed"] += 1

        fake_pg = FakePgConn()
        with (
            patch.dict(os.environ, {"SOUNDBLOOM_DATABASE_URL": "postgresql://soundbloom:pw@db.example.test:5432/soundbloom"}),
            patch.object(soundbloom_main, "_open_pg_connection", return_value=fake_pg),
        ):
            with soundbloom_main.db_session(user_id="user_42", refresh_hash="rhash_1") as conn:
                conn.execute("SELECT playlist_id FROM synced_playlists WHERE user_id = ?", ("user_42",))
            self.assertEqual(state["committed"], 1)
            self.assertEqual(state["closed"], 1)
            self.assertEqual(
                recorded_sql,
                [
                    ("SELECT set_config('app.current_user_id', %s, true)", ("user_42",)),
                    ("SELECT set_config('app.current_refresh_hash', %s, true)", ("rhash_1",)),
                    ("SELECT playlist_id FROM synced_playlists WHERE user_id = %s", ("user_42",)),
                ],
            )

            recorded_sql.clear()
            with self.assertRaises(RuntimeError), soundbloom_main.db_session(user_id="user_42") as conn:
                conn.execute("INSERT INTO synced_playlists VALUES (?, ?, ?, ?)", ("user_42", "p1", "{}", 1))
                raise RuntimeError("abort")
            self.assertEqual(state["committed"], 1)
            self.assertEqual(state["rolled_back"], 1)
            self.assertEqual(state["closed"], 2)

    def test_serverless_production_rejects_local_sqlite_and_local_storage(self) -> None:
        from storage_adapter import WorkshopObjectStorage

        with (
            patch.object(soundbloom_main, "ENV", "production"),
            patch.dict(
                os.environ,
                {
                    "VERCEL": "1",
                    "SOUNDBLOOM_ENV": "production",
                    "SOUNDBLOOM_DATABASE_URL": "",
                    "SUPABASE_URL": "",
                    "SUPABASE_SERVICE_ROLE_KEY": "",
                },
            ),
        ):
            with self.assertRaises(RuntimeError), soundbloom_main.db_session():
                pass
            store = WorkshopObjectStorage()
            payload = '{"schemaVersion":2}'
            digest = hashlib.sha256(payload.encode("utf-8")).hexdigest()
            with self.assertRaises(RuntimeError):
                store.put_theme("theme_serverless_1", payload, digest)


if __name__ == "__main__":
    unittest.main()
