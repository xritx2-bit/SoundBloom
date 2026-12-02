"""Hardened SoundBloom Sync & Community Workshop Backend API.

Security architecture:
- Argon2id password hashing via PyNaCl (libsodium).
- Short-lived HMAC-SHA256 access tokens (15 min) + rotating single-use refresh tokens
  with reuse/theft detection, device sessions, and logout-all-devices revocation.
- Optional RFC 6238 TOTP MFA + single-use hashed recovery/verification/reset tokens.
- Anti-enumeration registration/reset responses, IP + account brute-force rate limiting.
- Strict CORS, request size limits, security response headers, RBAC & object-level authorization.
- Workshop theme validation (JSON schema allowlist, stored-XSS sanitization, ZIP/SVG/asset checks,
  quotas, quarantine/moderation flags, and user reporting).
- Security audit log (never logging passwords, raw tokens, or keys) + GDPR export/deletion.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import ipaddress
import json
import os
import re
import secrets
import sqlite3
import struct
import time
from collections import defaultdict, deque
from collections.abc import Iterator
from contextlib import contextmanager
from pathlib import Path
from typing import Annotated, Any

from email_delivery import (
    EmailDeliveryError,
    ensure_delivery_configured,
    send_account_token_email,
)
from fastapi import Depends, FastAPI, Header, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from nacl.exceptions import InvalidkeyError
from nacl.pwhash import argon2id
from pydantic import BaseModel, Field
from storage_adapter import WorkshopObjectStorage

ENV = os.environ.get("SOUNDBLOOM_ENV", "development").strip().lower()
DB_PATH_RAW = os.environ.get("SOUNDBLOOM_DB_PATH", "soundbloom_backend.sqlite3")
DATABASE_URL = os.environ.get("SOUNDBLOOM_DATABASE_URL", "").strip()
TRUST_PROXY = os.environ.get("SOUNDBLOOM_TRUST_PROXY", "false").strip().lower() == "true"
_TRUSTED_PROXY_NETS = [
    ipaddress.ip_network(cidr.strip(), strict=False)
    for cidr in os.environ.get(
        "SOUNDBLOOM_TRUSTED_PROXIES", "127.0.0.1/32,::1/128,10.0.0.0/8,172.16.0.0/12"
    ).split(",")
    if cidr.strip()
]
_OBJECT_STORAGE = WorkshopObjectStorage()
ACCESS_TTL_SECONDS = int(os.environ.get("SOUNDBLOOM_ACCESS_TTL_SEC", "900"))  # 15 minutes
REFRESH_TTL_SECONDS = int(os.environ.get("SOUNDBLOOM_REFRESH_TTL_SEC", str(14 * 86400)))
MAX_REQUEST_BYTES = int(os.environ.get("SOUNDBLOOM_MAX_BODY_BYTES", str(512 * 1024)))
WORKSHOP_QUOTA_PER_USER = int(os.environ.get("SOUNDBLOOM_WORKSHOP_QUOTA", "20"))

_RAW_SECRET = os.environ.get("SOUNDBLOOM_JWT_SECRET", "")
_INSECURE_PLACEHOLDERS = {"", "replace-with-32-byte-random-secret", "dev-secret", "changeme"}
if ENV == "production" and (_RAW_SECRET in _INSECURE_PLACEHOLDERS or len(_RAW_SECRET) < 32):
    raise RuntimeError(
        "SOUNDBLOOM_JWT_SECRET must be at least 32 characters in production (fail-closed)."
    )
TOKEN_SECRET = (
    _RAW_SECRET if _RAW_SECRET not in _INSECURE_PLACEHOLDERS else secrets.token_hex(32)
).encode("utf-8")

_CORS_ORIGINS = [
    o.strip()
    for o in os.environ.get("SOUNDBLOOM_CORS_ORIGINS", "http://localhost:8080").split(",")
    if o.strip() and o.strip() != "*"
]

app = FastAPI(
    title="SoundBloom Optional Sync & Workshop API",
    version="0.2.0",
    docs_url=None if ENV == "production" else "/docs",
    redoc_url=None,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=_CORS_ORIGINS,
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "DELETE"],
    allow_headers=["Authorization", "Content-Type"],
)


# ---------------------------------------------------------------------------
# Request Limits, Rate Limiting, & Security Headers
# ---------------------------------------------------------------------------

_RATE_WINDOWS: dict[str, deque[float]] = defaultdict(deque)
_FAILED_LOGINS: dict[str, deque[float]] = defaultdict(deque)


def reset_security_state_for_tests() -> None:
    _RATE_WINDOWS.clear()
    _FAILED_LOGINS.clear()


def _check_rate_limit(bucket_key: str, max_requests: int, window_seconds: int) -> None:
    now = time.monotonic()
    q = _RATE_WINDOWS[bucket_key]
    cutoff = now - window_seconds
    while q and q[0] < cutoff:
        q.popleft()
    if len(q) >= max_requests:
        raise HTTPException(status_code=429, detail="Rate limit exceeded. Retry later.")
    q.append(now)


def _record_login_failure(account_key: str) -> None:
    now = time.monotonic()
    q = _FAILED_LOGINS[account_key]
    while q and q[0] < now - 900:
        q.popleft()
    q.append(now)


def _is_login_locked(account_key: str) -> bool:
    now = time.monotonic()
    q = _FAILED_LOGINS[account_key]
    while q and q[0] < now - 900:
        q.popleft()
    return len(q) >= 8


def _extract_client_ip(request: Request) -> str:
    peer = request.client.host if request.client else "unknown"
    if not TRUST_PROXY or peer == "unknown":
        return peer
    try:
        peer_ip = ipaddress.ip_address(peer)
    except ValueError:
        return peer
    if not any(peer_ip in net for net in _TRUSTED_PROXY_NETS):
        return peer
    cf_ip = request.headers.get("CF-Connecting-IP", "").strip()
    if cf_ip:
        try:
            return str(ipaddress.ip_address(cf_ip))
        except ValueError:
            pass
    xff = request.headers.get("X-Forwarded-For", "").strip()
    if xff:
        first = xff.split(",")[0].strip()
        try:
            return str(ipaddress.ip_address(first))
        except ValueError:
            pass
    return peer


@app.middleware("http")
async def security_middleware(request: Request, call_next: Any) -> Response:
    content_length = request.headers.get("content-length")
    if content_length is not None:
        try:
            if int(content_length) > MAX_REQUEST_BYTES:
                return JSONResponse(status_code=413, content={"detail": "Request payload too large"})
        except ValueError:
            return JSONResponse(status_code=400, content={"detail": "Invalid Content-Length header"})

    raw_body = await request.body()
    if len(raw_body) > MAX_REQUEST_BYTES:
        return JSONResponse(status_code=413, content={"detail": "Request payload too large"})

    client_ip = _extract_client_ip(request)
    try:
        _check_rate_limit(f"ip:{client_ip}", max_requests=180, window_seconds=60)
    except HTTPException as exc:
        return JSONResponse(status_code=exc.status_code, content={"detail": exc.detail})

    response = await call_next(request)
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Cache-Control"] = "no-store"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["Content-Security-Policy"] = "default-src 'none'; frame-ancestors 'none'"
    if ENV == "production":
        response.headers["Strict-Transport-Security"] = "max-age=63072000; includeSubDomains"
    return response


# ---------------------------------------------------------------------------
# Database Schema (Parameterized SQLite; RLS equivalent in migrations/)
# ---------------------------------------------------------------------------


def get_conn() -> sqlite3.Connection:
    db_path = Path(os.environ.get("SOUNDBLOOM_DB_PATH", str(DB_PATH_RAW)))
    conn = sqlite3.connect(db_path)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON;")
    conn.executescript(
        """
        CREATE TABLE IF NOT EXISTS users (
            id TEXT PRIMARY KEY,
            email TEXT UNIQUE NOT NULL,
            display_name TEXT NOT NULL,
            password_hash TEXT NOT NULL,
            role TEXT NOT NULL DEFAULT 'user',
            email_verified INTEGER NOT NULL DEFAULT 0,
            mfa_secret TEXT,
            mfa_enabled INTEGER NOT NULL DEFAULT 0,
            recovery_hashes_json TEXT NOT NULL DEFAULT '[]',
            created_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS auth_sessions (
            session_id TEXT PRIMARY KEY,
            user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            device_label TEXT NOT NULL,
            family_id TEXT NOT NULL,
            refresh_hash TEXT NOT NULL,
            expires_at INTEGER NOT NULL,
            revoked INTEGER NOT NULL DEFAULT 0,
            last_used_at INTEGER NOT NULL,
            created_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS revoked_access_tokens (
            jti TEXT PRIMARY KEY,
            expires_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS one_time_tokens (
            token_hash TEXT PRIMARY KEY,
            user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            purpose TEXT NOT NULL,
            expires_at INTEGER NOT NULL,
            used INTEGER NOT NULL DEFAULT 0
        );
        CREATE TABLE IF NOT EXISTS workshop_themes (
            id TEXT PRIMARY KEY,
            author_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            author_name TEXT NOT NULL,
            name TEXT NOT NULL,
            description TEXT NOT NULL DEFAULT '',
            version TEXT NOT NULL DEFAULT '1.0.0',
            theme_json TEXT NOT NULL,
            package_sha256 TEXT NOT NULL,
            moderation_status TEXT NOT NULL DEFAULT 'approved',
            report_count INTEGER NOT NULL DEFAULT 0,
            downloads INTEGER NOT NULL DEFAULT 0,
            rating_avg REAL NOT NULL DEFAULT 0.0,
            rating_count INTEGER NOT NULL DEFAULT 0,
            published_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS workshop_reviews (
            id TEXT PRIMARY KEY,
            theme_id TEXT NOT NULL REFERENCES workshop_themes(id) ON DELETE CASCADE,
            user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            author_name TEXT NOT NULL,
            rating INTEGER NOT NULL,
            comment TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL,
            UNIQUE(theme_id, user_id)
        );
        CREATE TABLE IF NOT EXISTS workshop_reports (
            id TEXT PRIMARY KEY,
            theme_id TEXT NOT NULL REFERENCES workshop_themes(id) ON DELETE CASCADE,
            reporter_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            reason TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            UNIQUE(theme_id, reporter_id)
        );
        CREATE TABLE IF NOT EXISTS synced_playlists (
            user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            playlist_id TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (user_id, playlist_id)
        );
        CREATE TABLE IF NOT EXISTS synced_favorites (
            user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
            payload_json TEXT NOT NULL,
            updated_at INTEGER NOT NULL
        );
        CREATE TABLE IF NOT EXISTS synced_themes (
            user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            theme_id TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            updated_at INTEGER NOT NULL,
            PRIMARY KEY (user_id, theme_id)
        );
        CREATE TABLE IF NOT EXISTS audit_logs (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            actor_user_id TEXT,
            action TEXT NOT NULL,
            target_id TEXT,
            outcome TEXT NOT NULL,
            metadata_json TEXT NOT NULL DEFAULT '{}',
            created_at INTEGER NOT NULL
        );
        """
    )
    return conn


class _PgConnectionAdapter:
    """Thin psycopg v3 adapter translating '?' placeholders and RLS session GUCs."""

    def __init__(self, pg_conn: Any) -> None:
        self._conn = pg_conn

    def execute(self, sql: str, params: tuple[Any, ...] | list[Any] = ()) -> Any:
        pg_sql = sql.replace("?", "%s")
        return self._conn.execute(pg_sql, params)

    def set_rls_context(
        self,
        *,
        user_id: str | None = None,
        refresh_hash: str | None = None,
    ) -> None:
        if user_id is not None:
            self._conn.execute(
                "SELECT set_config('app.current_user_id', %s, true)",
                (user_id,),
            )
        if refresh_hash is not None:
            self._conn.execute(
                "SELECT set_config('app.current_refresh_hash', %s, true)",
                (refresh_hash,),
            )

    def commit(self) -> None:
        self._conn.commit()

    def rollback(self) -> None:
        self._conn.rollback()

    def close(self) -> None:
        self._conn.close()


def _set_pg_rls_context(
    conn: Any,
    *,
    user_id: str | None = None,
    refresh_hash: str | None = None,
) -> None:
    if hasattr(conn, "set_rls_context"):
        conn.set_rls_context(user_id=user_id, refresh_hash=refresh_hash)


def _open_pg_connection(db_url: str, *, sslmode: str) -> Any:
    import psycopg  # type: ignore[import-not-found]
    from psycopg.rows import dict_row  # type: ignore[import-not-found]

    return psycopg.connect(db_url, row_factory=dict_row, sslmode=sslmode)


@contextmanager
def db_session(
    *,
    user_id: str | None = None,
    refresh_hash: str | None = None,
) -> Iterator[Any]:
    db_url = os.environ.get("SOUNDBLOOM_DATABASE_URL", DATABASE_URL).strip()
    is_serverless = os.environ.get("VERCEL", "").strip() == "1" or (
        os.environ.get("SOUNDBLOOM_STRICT_CLOUD", "").strip() == "1"
    )
    if ENV == "production" and is_serverless and not db_url.startswith(("postgresql://", "postgres://")):
        raise RuntimeError(
            "Serverless production requires SOUNDBLOOM_DATABASE_URL (PostgreSQL/Supabase)."
        )
    if db_url.startswith(("postgresql://", "postgres://")):
        sslmode = os.environ.get("SOUNDBLOOM_PG_SSLMODE", "require")
        pg = _open_pg_connection(db_url, sslmode=sslmode)
        adapter = _PgConnectionAdapter(pg)
        try:
            adapter.set_rls_context(user_id=user_id, refresh_hash=refresh_hash)
            yield adapter
            adapter.commit()
        except BaseException:
            adapter.rollback()
            raise
        finally:
            adapter.close()
        return

    conn = get_conn()
    try:
        yield conn
        conn.commit()
    except BaseException:
        conn.rollback()
        raise
    finally:
        conn.close()


def _audit(
    conn: sqlite3.Connection,
    *,
    actor_user_id: str | None,
    action: str,
    outcome: str,
    target_id: str | None = None,
    metadata: dict[str, Any] | None = None,
) -> None:
    # Never place passwords, tokens, or secrets inside metadata.
    safe_meta = json.dumps(metadata or {}, separators=(",", ":"))
    conn.execute(
        "INSERT INTO audit_logs (actor_user_id, action, target_id, outcome, metadata_json, created_at) "
        "VALUES (?, ?, ?, ?, ?, ?)",
        (actor_user_id, action, target_id, outcome, safe_meta, int(time.time())),
    )


# ---------------------------------------------------------------------------
# Cryptography: Argon2id, Short-Lived HMAC Tokens, Refresh Rotation, TOTP MFA
# ---------------------------------------------------------------------------


def _hash_password(password: str) -> str:
    return argon2id.str(password.encode("utf-8")).decode("ascii")


def _verify_password(password: str, stored: str) -> bool:
    try:
        return bool(argon2id.verify(stored.encode("ascii"), password.encode("utf-8")))
    except (InvalidkeyError, ValueError):
        return False


def _sha256_hex(raw: str) -> str:
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def _sign_access_token(user_id: str, session_id: str, role: str) -> tuple[str, str, int]:
    jti = secrets.token_hex(12)
    exp = int(time.time()) + ACCESS_TTL_SECONDS
    body_b64 = base64.urlsafe_b64encode(
        json.dumps(
            {"sub": user_id, "sid": session_id, "role": role, "jti": jti, "exp": exp},
            separators=(",", ":"),
        ).encode("utf-8")
    ).decode("ascii").rstrip("=")
    sig = hmac.new(TOKEN_SECRET, body_b64.encode("ascii"), hashlib.sha256).hexdigest()
    return f"{body_b64}.{sig}", jti, exp


def _verify_totp(secret_b32: str, code: str, window_steps: int = 1) -> bool:
    clean = code.strip().replace(" ", "")
    if not re.fullmatch(r"\d{6}", clean):
        return False
    padded = secret_b32.upper() + "=" * ((8 - len(secret_b32) % 8) % 8)
    key = base64.b32decode(padded)
    counter = int(time.time()) // 30
    for delta in range(-window_steps, window_steps + 1):
        msg = struct.pack(">Q", counter + delta)
        digest = hmac.new(key, msg, hashlib.sha1).digest()
        offset = digest[-1] & 0x0F
        bin_code = (
            ((digest[offset] & 0x7F) << 24)
            | (digest[offset + 1] << 16)
            | (digest[offset + 2] << 8)
            | digest[offset + 3]
        )
        candidate = f"{bin_code % 1_000_000:06d}"
        if hmac.compare_digest(candidate, clean):
            return True
    return False


class AuthContext(BaseModel):
    user_id: str
    session_id: str
    role: str
    jti: str


def _require_auth(authorization: str | None = Header(default=None)) -> AuthContext:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing bearer token")
    token = authorization.split(" ", 1)[1].strip()
    parts = token.split(".")
    if len(parts) != 2:
        raise HTTPException(status_code=401, detail="Invalid access token format")
    body_b64, sig = parts
    expected = hmac.new(TOKEN_SECRET, body_b64.encode("ascii"), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(sig, expected):
        raise HTTPException(status_code=401, detail="Invalid token signature")

    padded = body_b64 + "=" * ((4 - len(body_b64) % 4) % 4)
    try:
        claims = json.loads(base64.urlsafe_b64decode(padded).decode("utf-8"))
    except Exception as exc:
        raise HTTPException(status_code=401, detail="Malformed token claims") from exc

    if int(claims.get("exp", 0)) < int(time.time()):
        raise HTTPException(status_code=401, detail="Expired access token")

    uid = str(claims.get("sub", ""))
    sid = str(claims.get("sid", ""))
    jti = str(claims.get("jti", ""))

    with db_session(user_id=uid) as conn:
        revoked_jti = conn.execute(
            "SELECT 1 FROM revoked_access_tokens WHERE jti = ?", (jti,)
        ).fetchone()
        sess = conn.execute(
            "SELECT user_id, revoked, expires_at FROM auth_sessions WHERE session_id = ?", (sid,)
        ).fetchone()
        user = conn.execute("SELECT role FROM users WHERE id = ?", (uid,)).fetchone()
        if (
            revoked_jti
            or not sess
            or sess["revoked"] == 1
            or sess["user_id"] != uid
            or int(sess["expires_at"]) < int(time.time())
            or not user
        ):
            raise HTTPException(status_code=401, detail="Session revoked or expired")

    # Authoritative role always read from server DB row, never trusted from client claims alone.
    return AuthContext(user_id=uid, session_id=sid, role=str(user["role"]), jti=jti)


def _require_moderator(auth: Annotated[AuthContext, Depends(_require_auth)]) -> AuthContext:
    if auth.role not in {"moderator", "admin"}:
        raise HTTPException(status_code=403, detail="Moderator role required")
    return auth


# ---------------------------------------------------------------------------
# Strict Theme & XSS Validation (Server-Side)
# ---------------------------------------------------------------------------

_SAFE_TEXT_RX = re.compile(
    r"<|>|javascript:|vbscript:|data:text/html|on[a-z]{2,}\s*=", re.IGNORECASE
)
_ALLOWED_THEME_KEYS = {
    "schemaVersion",
    "format",
    "id",
    "name",
    "author",
    "description",
    "category",
    "preset",
    "brightness",
    "backgroundHex",
    "secondaryBackgroundHex",
    "surfaceHex",
    "primaryTextHex",
    "secondaryTextHex",
    "accentHex",
    "secondaryAccentHex",
    "iceBlueHex",
    "violetHex",
    "fontFamily",
    "fontSizeScale",
    "compactDensity",
    "glassBlurSigma",
    "glassTintOpacity",
    "panelRadius",
    "artworkShape",
    "nowPlayingLayout",
    "visualEffect",
    "visualizerStyle",
    "fullscreenLayout",
    "effectIntensity",
    "effectSpeed",
    "effectSensitivity",
    "effectOpacity",
    "effectColorHex",
    "useArtworkColors",
    "ringThickness",
    "ringRadiusFactor",
    "waveformThickness",
    "waveformMirrored",
    "waveformFilled",
    "silkRibbonCount",
    "rippleMaxCount",
    "rippleThickness",
    "artworkEffect",
    "artworkAnimationIntensity",
    "artworkAnimationSpeed",
    "artworkDiffusionBlur",
    "artworkFloatingDistance",
    "lyricPreset",
    "lyricFontScale",
    "lyricLineSpacing",
    "lyricAlignment",
    "lyricHighlightHex",
    "lyricSoftFocusBlur",
    "lyricAnimationIntensity",
    "poetrySerif",
}

_LEGACY_V1_MIGRATED_KEYS = {
    "auroraEnabled",
    "auroraBrightness",
    "auroraSpeedSeconds",
    "auroraCornerOnly",
}


def _sanitize_text(raw: str, max_len: int) -> str:
    cleaned = re.sub(r"[\x00-\x1F\x7F]", "", raw).strip()
    if _SAFE_TEXT_RX.search(cleaned):
        raise HTTPException(status_code=400, detail="Disallowed HTML/script content in text field")
    return cleaned[:max_len]


def _validate_sbtheme_json(theme_json: str) -> tuple[str, str]:
    if len(theme_json) > 65536:
        raise HTTPException(status_code=400, detail="Theme JSON exceeds 64 KB limit")
    try:
        parsed = json.loads(theme_json)
    except json.JSONDecodeError as exc:
        raise HTTPException(status_code=400, detail="Invalid .sbtheme JSON") from exc

    version = parsed.get("schemaVersion") if isinstance(parsed, dict) else None
    if not isinstance(parsed, dict) or version not in (1, 2):
        raise HTTPException(status_code=400, detail="Unsupported .sbtheme schemaVersion")

    allowed = _ALLOWED_THEME_KEYS | (_LEGACY_V1_MIGRATED_KEYS if version == 1 else set())
    unknown = set(parsed.keys()) - allowed
    if unknown:
        raise HTTPException(
            status_code=400,
            detail=f"Disallowed keys in .sbtheme payload: {sorted(unknown)}",
        )
    for k, v in parsed.items():
        if isinstance(v, str):
            _sanitize_text(v, 240)
        elif not isinstance(v, (int, float, bool)):
            raise HTTPException(status_code=400, detail=f"Invalid field type for {k}")

    # Strip removed legacy Aurora properties during ingestion so stored themes remain migrated
    for legacy_key in _LEGACY_V1_MIGRATED_KEYS:
        parsed.pop(legacy_key, None)
    clean_json = json.dumps(parsed, separators=(",", ":"))
    digest = _sha256_hex(clean_json)
    return clean_json, digest


# ---------------------------------------------------------------------------
# Request Schemas
# ---------------------------------------------------------------------------


class RegisterRequest(BaseModel):
    email: str = Field(min_length=5, max_length=120)
    display_name: str = Field(min_length=1, max_length=60)
    password: str = Field(min_length=10, max_length=128)


class LoginRequest(BaseModel):
    email: str = Field(min_length=5, max_length=120)
    password: str = Field(min_length=1, max_length=128)
    device_label: str = Field(default="Windows Desktop", min_length=1, max_length=64)
    totp_code: str | None = Field(default=None, max_length=12)


class RefreshRequest(BaseModel):
    refresh_token: str = Field(min_length=16, max_length=256)


class EmailVerifyConfirmRequest(BaseModel):
    token: str = Field(min_length=16, max_length=256)


class PasswordResetRequest(BaseModel):
    email: str = Field(min_length=5, max_length=120)


class PasswordResetConfirmRequest(BaseModel):
    token: str = Field(min_length=16, max_length=256)
    new_password: str = Field(min_length=10, max_length=128)


class MfaVerifyRequest(BaseModel):
    code: str = Field(min_length=6, max_length=8)


class WorkshopPublishRequest(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    description: str = Field(default="", max_length=240)
    version: str = Field(default="1.0.0", pattern=r"^\d+\.\d+\.\d+$")
    themeJson: str = Field(min_length=2, max_length=65536)


class WorkshopUpdateRequest(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=80)
    description: str | None = Field(default=None, max_length=240)
    version: str = Field(pattern=r"^\d+\.\d+\.\d+$")
    themeJson: str = Field(min_length=2, max_length=65536)


class WorkshopReviewRequest(BaseModel):
    rating: int = Field(ge=1, le=5)
    comment: str = Field(default="", max_length=400)


class ProfileUpdateRequest(BaseModel):
    display_name: str = Field(min_length=1, max_length=60)


class FavoritesSyncRequest(BaseModel):
    payloadJson: str = Field(min_length=2, max_length=65536)


class ThemeSyncRequest(BaseModel):
    payloadJson: str = Field(min_length=2, max_length=65536)


class WorkshopReportRequest(BaseModel):
    reason: str = Field(min_length=3, max_length=240)


class ModerationUpdateRequest(BaseModel):
    status: str = Field(pattern="^(approved|quarantined|rejected)$")


class PlaylistSyncRequest(BaseModel):
    payloadJson: str = Field(min_length=2, max_length=65536)


# ---------------------------------------------------------------------------
# Endpoints: Health, Auth, MFA, Sessions, Workshop, Synced Playlists, Privacy
# ---------------------------------------------------------------------------


@app.get("/health")
def health() -> dict[str, str]:
    db_url = os.environ.get("SOUNDBLOOM_DATABASE_URL", DATABASE_URL).strip()
    return {
        "status": "ok",
        "db_engine": "postgresql" if db_url.startswith(("postgresql://", "postgres://")) else "sqlite",
        "object_storage": "supabase" if _OBJECT_STORAGE.uses_supabase else "local",
    }


@app.post("/api/v1/auth/register")
def register(body: RegisterRequest, request: Request) -> dict[str, Any]:
    client_ip = _extract_client_ip(request)
    _check_rate_limit(f"reg:{client_ip}", max_requests=10, window_seconds=300)

    email = body.email.lower().strip()
    display = _sanitize_text(body.display_name, 60)
    if "@" not in email or "." not in email.split("@", 1)[-1]:
        raise HTTPException(status_code=400, detail="Invalid email address")
    if ENV == "production":
        try:
            ensure_delivery_configured()
        except EmailDeliveryError as exc:
            raise HTTPException(
                status_code=503, detail="Account email delivery temporarily unavailable"
            ) from exc

    now = int(time.time())
    verify_token = secrets.token_urlsafe(32)
    with db_session() as conn:
        existing = conn.execute("SELECT id FROM users WHERE email = ?", (email,)).fetchone()
        if existing:
            # Anti-enumeration: identical generic acknowledgement, no 409 oracle.
            _audit(conn, actor_user_id=None, action="auth.register", outcome="duplicate_suppressed")
            return {
                "status": "verification_pending",
                "message": "If this email is eligible, verification instructions have been queued.",
            }

        uid = secrets.token_hex(12)
        conn.execute(
            "INSERT INTO users (id, email, display_name, password_hash, role, created_at) "
            "VALUES (?, ?, ?, ?, 'user', ?)",
            (uid, email, display, _hash_password(body.password), now),
        )
        conn.execute(
            "INSERT INTO one_time_tokens (token_hash, user_id, purpose, expires_at) VALUES (?, ?, 'email_verify', ?)",
            (_sha256_hex(verify_token), uid, now + 3600),
        )
        _audit(conn, actor_user_id=uid, action="auth.register", outcome="created")
        if ENV == "production":
            try:
                # Deliver before committing so failed delivery does not strand a
                # newly created account without a usable verification token.
                send_account_token_email(email, verify_token, purpose="verify")
            except EmailDeliveryError as exc:
                raise HTTPException(
                    status_code=503, detail="Account email delivery temporarily unavailable"
                ) from exc

    # Return verification token only in dev/test; production dispatches out-of-band email.
    resp: dict[str, Any] = {
        "status": "verification_pending",
        "message": "If this email is eligible, verification instructions have been queued.",
    }
    if ENV != "production":
        resp["devVerificationToken"] = verify_token
    return resp


@app.post("/api/v1/auth/verify-email")
def verify_email(body: EmailVerifyConfirmRequest) -> dict[str, str]:
    now = int(time.time())
    thash = _sha256_hex(body.token)
    with db_session() as conn:
        row = conn.execute(
            "SELECT user_id, expires_at, used FROM one_time_tokens WHERE token_hash = ? AND purpose = 'email_verify'",
            (thash,),
        ).fetchone()
        if not row or row["used"] == 1 or int(row["expires_at"]) < now:
            raise HTTPException(status_code=400, detail="Invalid or expired verification token")
        conn.execute("UPDATE one_time_tokens SET used = 1 WHERE token_hash = ?", (thash,))
        conn.execute("UPDATE users SET email_verified = 1 WHERE id = ?", (row["user_id"],))
        _audit(conn, actor_user_id=row["user_id"], action="auth.verify_email", outcome="verified")
    return {"status": "verified"}


@app.post("/api/v1/auth/login")
def login(body: LoginRequest, request: Request) -> dict[str, Any]:
    client_ip = _extract_client_ip(request)
    email = body.email.lower().strip()
    _check_rate_limit(f"login-ip:{client_ip}", max_requests=25, window_seconds=60)
    if _is_login_locked(email):
        raise HTTPException(status_code=429, detail="Account temporarily locked after failed attempts")

    with db_session() as conn:
        row = conn.execute(
            "SELECT id, password_hash, role, mfa_enabled, mfa_secret FROM users WHERE email = ?",
            (email,),
        ).fetchone()
        if not row or not _verify_password(body.password, row["password_hash"]):
            _record_login_failure(email)
            _audit(conn, actor_user_id=row["id"] if row else None, action="auth.login", outcome="failed")
            conn.commit()
            raise HTTPException(status_code=401, detail="Invalid credentials")

        if row["mfa_enabled"] == 1 and (
            not body.totp_code or not row["mfa_secret"] or not _verify_totp(row["mfa_secret"], body.totp_code)
        ):
            _record_login_failure(email)
            _audit(conn, actor_user_id=row["id"], action="auth.login_mfa", outcome="failed")
            conn.commit()
            raise HTTPException(status_code=401, detail="Valid MFA code required")

        _FAILED_LOGINS.pop(email, None)
        _set_pg_rls_context(conn, user_id=row["id"])
        now = int(time.time())
        sid = secrets.token_hex(12)
        family_id = secrets.token_hex(12)
        refresh_token = secrets.token_urlsafe(40)
        device_label = _sanitize_text(body.device_label, 64)

        conn.execute(
            "INSERT INTO auth_sessions (session_id, user_id, device_label, family_id, refresh_hash, expires_at, last_used_at, created_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (
                sid,
                row["id"],
                device_label,
                family_id,
                _sha256_hex(refresh_token),
                now + REFRESH_TTL_SECONDS,
                now,
                now,
            ),
        )
        access_token, _, exp = _sign_access_token(row["id"], sid, row["role"])
        _audit(conn, actor_user_id=row["id"], action="auth.login", outcome="success", target_id=sid)

    return {
        "userId": row["id"],
        "sessionId": sid,
        "accessToken": access_token,
        "refreshToken": refresh_token,
        "expiresAt": exp,
    }


@app.post("/api/v1/auth/refresh")
def refresh_session(body: RefreshRequest) -> dict[str, Any]:
    now = int(time.time())
    rhash = _sha256_hex(body.refresh_token)
    with db_session(refresh_hash=rhash) as conn:
        row = conn.execute(
            "SELECT s.*, u.role FROM auth_sessions s JOIN users u ON u.id = s.user_id WHERE s.refresh_hash = ?",
            (rhash,),
        ).fetchone()
        if not row:
            raise HTTPException(status_code=401, detail="Invalid refresh token")
        _set_pg_rls_context(conn, user_id=row["user_id"])
        if row["revoked"] == 1:
            # Refresh reuse detection: commit revocation of entire family BEFORE raising HTTPException!
            conn.execute("UPDATE auth_sessions SET revoked = 1 WHERE family_id = ?", (row["family_id"],))
            _audit(conn, actor_user_id=row["user_id"], action="auth.refresh_reuse_detected", outcome="family_revoked", target_id=row["family_id"])
            conn.commit()
            raise HTTPException(status_code=401, detail="Refresh token reuse detected; session family revoked")
        if int(row["expires_at"]) < now:
            raise HTTPException(status_code=401, detail="Refresh token expired")

        # Rotate: revoke old refresh row & issue fresh child row in same family
        conn.execute("UPDATE auth_sessions SET revoked = 1 WHERE session_id = ?", (row["session_id"],))
        new_sid = secrets.token_hex(12)
        new_refresh = secrets.token_urlsafe(40)
        conn.execute(
            "INSERT INTO auth_sessions (session_id, user_id, device_label, family_id, refresh_hash, expires_at, last_used_at, created_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            (
                new_sid,
                row["user_id"],
                row["device_label"],
                row["family_id"],
                _sha256_hex(new_refresh),
                now + REFRESH_TTL_SECONDS,
                now,
                int(row["created_at"]),
            ),
        )
        access_token, _, exp = _sign_access_token(row["user_id"], new_sid, row["role"])
        _audit(conn, actor_user_id=row["user_id"], action="auth.refresh", outcome="rotated", target_id=new_sid)

    return {
        "sessionId": new_sid,
        "accessToken": access_token,
        "refreshToken": new_refresh,
        "expiresAt": exp,
    }


@app.post("/api/v1/auth/logout")
def logout_current(auth: Annotated[AuthContext, Depends(_require_auth)]) -> dict[str, str]:
    with db_session(user_id=auth.user_id) as conn:
        conn.execute("UPDATE auth_sessions SET revoked = 1 WHERE session_id = ?", (auth.session_id,))
        conn.execute(
            "INSERT INTO revoked_access_tokens (jti, expires_at) VALUES (?, ?) ON CONFLICT(jti) DO NOTHING",
            (auth.jti, int(time.time()) + ACCESS_TTL_SECONDS),
        )
        _audit(conn, actor_user_id=auth.user_id, action="auth.logout", outcome="revoked", target_id=auth.session_id)
    return {"status": "logged_out"}


@app.post("/api/v1/auth/logout-all")
def logout_all_devices(auth: Annotated[AuthContext, Depends(_require_auth)]) -> dict[str, str]:
    with db_session(user_id=auth.user_id) as conn:
        conn.execute("UPDATE auth_sessions SET revoked = 1 WHERE user_id = ?", (auth.user_id,))
        conn.execute(
            "INSERT INTO revoked_access_tokens (jti, expires_at) VALUES (?, ?) ON CONFLICT(jti) DO NOTHING",
            (auth.jti, int(time.time()) + ACCESS_TTL_SECONDS),
        )
        _audit(conn, actor_user_id=auth.user_id, action="auth.logout_all", outcome="revoked_all")
    return {"status": "all_sessions_revoked"}


@app.get("/api/v1/auth/sessions")
def list_sessions(auth: Annotated[AuthContext, Depends(_require_auth)]) -> list[dict[str, Any]]:
    with db_session(user_id=auth.user_id) as conn:
        rows = conn.execute(
            "SELECT session_id, device_label, expires_at, revoked, last_used_at, created_at "
            "FROM auth_sessions WHERE user_id = ? AND revoked = 0 ORDER BY last_used_at DESC LIMIT 50",
            (auth.user_id,),
        ).fetchall()
    return [
        {
            "sessionId": r["session_id"],
            "deviceLabel": r["device_label"],
            "expiresAt": r["expires_at"],
            "lastUsedAt": r["last_used_at"],
            "current": r["session_id"] == auth.session_id,
        }
        for r in rows
    ]


@app.post("/api/v1/auth/mfa/setup")
def mfa_setup(auth: Annotated[AuthContext, Depends(_require_auth)]) -> dict[str, Any]:
    secret_b32 = base64.b32encode(secrets.token_bytes(20)).decode("ascii").rstrip("=")
    recovery_codes = [secrets.token_hex(4) for _ in range(6)]
    recovery_hashes = [_sha256_hex(c) for c in recovery_codes]
    with db_session(user_id=auth.user_id) as conn:
        conn.execute(
            "UPDATE users SET mfa_secret = ?, recovery_hashes_json = ?, mfa_enabled = 0 WHERE id = ?",
            (secret_b32, json.dumps(recovery_hashes), auth.user_id),
        )
        _audit(conn, actor_user_id=auth.user_id, action="auth.mfa_setup", outcome="pending_confirm")
    return {"secretBase32": secret_b32, "recoveryCodes": recovery_codes}


@app.post("/api/v1/auth/mfa/enable")
def mfa_enable(
    body: MfaVerifyRequest, auth: Annotated[AuthContext, Depends(_require_auth)]
) -> dict[str, str]:
    with db_session(user_id=auth.user_id) as conn:
        row = conn.execute("SELECT mfa_secret FROM users WHERE id = ?", (auth.user_id,)).fetchone()
        if not row or not row["mfa_secret"] or not _verify_totp(row["mfa_secret"], body.code):
            raise HTTPException(status_code=400, detail="Invalid TOTP code")
        conn.execute("UPDATE users SET mfa_enabled = 1 WHERE id = ?", (auth.user_id,))
        _audit(conn, actor_user_id=auth.user_id, action="auth.mfa_enable", outcome="enabled")
    return {"status": "mfa_enabled"}


@app.post("/api/v1/auth/password-reset/request")
def request_password_reset(body: PasswordResetRequest) -> dict[str, Any]:
    email = body.email.lower().strip()
    if ENV == "production":
        try:
            ensure_delivery_configured()
        except EmailDeliveryError as exc:
            raise HTTPException(
                status_code=503, detail="Account email delivery temporarily unavailable"
            ) from exc
    now = int(time.time())
    reset_token = secrets.token_urlsafe(32)
    with db_session() as conn:
        row = conn.execute("SELECT id FROM users WHERE email = ?", (email,)).fetchone()
        if row:
            conn.execute(
                "INSERT INTO one_time_tokens (token_hash, user_id, purpose, expires_at) VALUES (?, ?, 'pw_reset', ?)",
                (_sha256_hex(reset_token), row["id"], now + 1800),
            )
            _audit(conn, actor_user_id=row["id"], action="auth.pw_reset_req", outcome="queued")
            if ENV == "production":
                try:
                    send_account_token_email(email, reset_token, purpose="reset")
                except EmailDeliveryError as exc:
                    raise HTTPException(
                        status_code=503, detail="Account email delivery temporarily unavailable"
                    ) from exc
    resp: dict[str, Any] = {
        "status": "ok",
        "message": "If an account exists for that email, reset instructions have been issued.",
    }
    if ENV != "production" and row:
        resp["devResetToken"] = reset_token
    return resp


@app.post("/api/v1/auth/password-reset/confirm")
def confirm_password_reset(body: PasswordResetConfirmRequest) -> dict[str, str]:
    now = int(time.time())
    thash = _sha256_hex(body.token)
    with db_session() as conn:
        row = conn.execute(
            "SELECT user_id, expires_at, used FROM one_time_tokens WHERE token_hash = ? AND purpose = 'pw_reset'",
            (thash,),
        ).fetchone()
        if not row or row["used"] == 1 or int(row["expires_at"]) < now:
            raise HTTPException(status_code=400, detail="Invalid or expired password reset token")
        conn.execute("UPDATE one_time_tokens SET used = 1 WHERE token_hash = ?", (thash,))
        conn.execute(
            "UPDATE users SET password_hash = ? WHERE id = ?",
            (_hash_password(body.new_password), row["user_id"]),
        )
        _set_pg_rls_context(conn, user_id=row["user_id"])
        # Revoke all existing sessions upon password reset
        conn.execute("UPDATE auth_sessions SET revoked = 1 WHERE user_id = ?", (row["user_id"],))
        _audit(conn, actor_user_id=row["user_id"], action="auth.pw_reset_confirm", outcome="completed")
    return {"status": "password_updated"}


# ---------------------------------------------------------------------------
# Community SoundBloom Workshop (Validated, Object-Auth, Quarantined Moderation)
# ---------------------------------------------------------------------------


@app.get("/api/v1/workshop/themes")
def list_workshop_themes(
    limit: int = 25,
    offset: int = 0,
    search: str = "",
    author_id: str = "",
    sort: str = "recent",
) -> list[dict[str, Any]]:
    safe_limit = max(1, min(limit, 50))
    safe_offset = max(0, min(offset, 5000))
    q = _sanitize_text(search, 80).lower()
    clauses = ["moderation_status = 'approved'"]
    params: list[Any] = []
    if q:
        escaped = q.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        like = f"%{escaped}%"
        clauses.append(
            "(LOWER(name) LIKE ? ESCAPE '\\' OR LOWER(description) LIKE ? ESCAPE '\\' OR LOWER(author_name) LIKE ? ESCAPE '\\')"
        )
        params.extend([like, like, like])
    if author_id.strip():
        clauses.append("author_id = ?")
        params.append(author_id.strip())
    order_sql = switch_sort = {
        "popular": "downloads DESC, rating_avg DESC, published_at DESC",
        "featured": "rating_avg DESC, downloads DESC, published_at DESC",
    }.get(sort.strip().lower(), "published_at DESC")
    _ = switch_sort
    where_sql = " AND ".join(clauses)
    params.extend([safe_limit, safe_offset])
    with db_session() as conn:
        rows = conn.execute(
            f"SELECT id, author_id, author_name, name, description, version, theme_json, package_sha256, downloads, rating_avg, rating_count, published_at "
            f"FROM workshop_themes WHERE {where_sql} "
            f"ORDER BY {order_sql} LIMIT ? OFFSET ?",
            tuple(params),
        ).fetchall()
    return [
        {
            "id": r["id"],
            "authorId": r["author_id"],
            "author": r["author_name"],
            "name": r["name"],
            "description": r["description"],
            "version": r["version"],
            "themeJson": r["theme_json"],
            "sha256": r["package_sha256"],
            "downloads": r["downloads"],
            "ratingAvg": float(r["rating_avg"]),
            "ratingCount": int(r["rating_count"]),
            "publishedAt": r["published_at"],
        }
        for r in rows
    ]


@app.post("/api/v1/workshop/themes")
def publish_workshop_theme(
    body: WorkshopPublishRequest, auth: Annotated[AuthContext, Depends(_require_auth)]
) -> dict[str, Any]:
    clean_name = _sanitize_text(body.name, 80)
    clean_desc = _sanitize_text(body.description, 240)
    safe_json, pkg_hash = _validate_sbtheme_json(body.themeJson)

    tid = secrets.token_hex(12)
    now = int(time.time())
    with db_session(user_id=auth.user_id) as conn:
        count_row = conn.execute(
            "SELECT COUNT(*) AS c FROM workshop_themes WHERE author_id = ?", (auth.user_id,)
        ).fetchone()
        if count_row and int(count_row["c"]) >= WORKSHOP_QUOTA_PER_USER:
            raise HTTPException(status_code=429, detail="Creator theme quota reached")
        user_row = conn.execute(
            "SELECT display_name FROM users WHERE id = ?", (auth.user_id,)
        ).fetchone()
        author_name = str(user_row["display_name"]) if user_row else "Creator"

        object_key = _OBJECT_STORAGE.put_theme(tid, safe_json, pkg_hash)
        conn.execute(
            "INSERT INTO workshop_themes "
            "(id, author_id, author_name, name, description, version, theme_json, package_sha256, moderation_status, downloads, rating_avg, rating_count, published_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'approved', 0, 0.0, 0, ?)",
            (tid, auth.user_id, author_name, clean_name, clean_desc, body.version, safe_json, pkg_hash, now),
        )
        _audit(
            conn,
            actor_user_id=auth.user_id,
            action="workshop.publish",
            outcome="approved",
            target_id=tid,
            metadata={"storage_key": object_key, "version": body.version},
        )

    return {
        "id": tid,
        "authorId": auth.user_id,
        "author": author_name,
        "name": clean_name,
        "description": clean_desc,
        "version": body.version,
        "themeJson": safe_json,
        "sha256": pkg_hash,
        "downloads": 0,
        "ratingAvg": 0.0,
        "ratingCount": 0,
    }


@app.put("/api/v1/workshop/themes/{theme_id}")
def update_workshop_theme(
    theme_id: str,
    body: WorkshopUpdateRequest,
    auth: Annotated[AuthContext, Depends(_require_auth)],
) -> dict[str, Any]:
    safe_json, pkg_hash = _validate_sbtheme_json(body.themeJson)
    with db_session(user_id=auth.user_id) as conn:
        row = conn.execute(
            "SELECT author_id, author_name, name, description, downloads, rating_avg, rating_count "
            "FROM workshop_themes WHERE id = ?",
            (theme_id,),
        ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Theme not found")
        if row["author_id"] != auth.user_id and auth.role not in {"moderator", "admin"}:
            raise HTTPException(status_code=403, detail="Not authorized to update this theme")
        new_name = _sanitize_text(body.name, 80) if body.name is not None else row["name"]
        new_desc = (
            _sanitize_text(body.description, 240)
            if body.description is not None
            else row["description"]
        )
        _OBJECT_STORAGE.put_theme(theme_id, safe_json, pkg_hash)
        conn.execute(
            "UPDATE workshop_themes SET name = ?, description = ?, version = ?, theme_json = ?, package_sha256 = ? WHERE id = ?",
            (new_name, new_desc, body.version, safe_json, pkg_hash, theme_id),
        )
        _audit(
            conn,
            actor_user_id=auth.user_id,
            action="workshop.update",
            outcome="updated",
            target_id=theme_id,
            metadata={"version": body.version},
        )
    return {
        "id": theme_id,
        "authorId": row["author_id"],
        "author": row["author_name"],
        "name": new_name,
        "description": new_desc,
        "version": body.version,
        "themeJson": safe_json,
        "sha256": pkg_hash,
        "downloads": int(row["downloads"]),
        "ratingAvg": float(row["rating_avg"]),
        "ratingCount": int(row["rating_count"]),
    }


@app.get("/api/v1/workshop/creators/{author_id}")
def get_workshop_creator(author_id: str) -> dict[str, Any]:
    with db_session() as conn:
        user = conn.execute(
            "SELECT id, display_name, created_at FROM users WHERE id = ?",
            (author_id,),
        ).fetchone()
        if not user:
            raise HTTPException(status_code=404, detail="Creator not found")
        themes = conn.execute(
            "SELECT id, name, description, version, downloads, rating_avg, rating_count, published_at "
            "FROM workshop_themes WHERE author_id = ? AND moderation_status = 'approved' "
            "ORDER BY published_at DESC",
            (author_id,),
        ).fetchall()
    total_downloads = sum(int(t["downloads"]) for t in themes)
    return {
        "authorId": user["id"],
        "displayName": user["display_name"],
        "joinedAt": user["created_at"],
        "totalDownloads": total_downloads,
        "themes": [
            {
                "id": t["id"],
                "name": t["name"],
                "description": t["description"],
                "version": t["version"],
                "downloads": int(t["downloads"]),
                "ratingAvg": float(t["rating_avg"]),
                "ratingCount": int(t["rating_count"]),
                "publishedAt": int(t["published_at"]),
            }
            for t in themes
        ],
    }


@app.post("/api/v1/workshop/themes/{theme_id}/reviews")
def submit_workshop_review(
    theme_id: str,
    body: WorkshopReviewRequest,
    auth: Annotated[AuthContext, Depends(_require_auth)],
) -> dict[str, Any]:
    clean_comment = _sanitize_text(body.comment, 400)
    now = int(time.time())
    rid = secrets.token_hex(12)
    with db_session(user_id=auth.user_id) as conn:
        theme_row = conn.execute(
            "SELECT id FROM workshop_themes WHERE id = ? AND moderation_status = 'approved'",
            (theme_id,),
        ).fetchone()
        if not theme_row:
            raise HTTPException(status_code=404, detail="Theme not found")
        user_row = conn.execute(
            "SELECT display_name FROM users WHERE id = ?", (auth.user_id,)
        ).fetchone()
        reviewer_name = str(user_row["display_name"]) if user_row else "Listener"
        conn.execute(
            "INSERT INTO workshop_reviews (id, theme_id, user_id, author_name, rating, comment, created_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?) "
            "ON CONFLICT(theme_id, user_id) DO UPDATE SET rating = excluded.rating, comment = excluded.comment, created_at = excluded.created_at",
            (rid, theme_id, auth.user_id, reviewer_name, body.rating, clean_comment, now),
        )
        agg = conn.execute(
            "SELECT COUNT(*) AS cnt, COALESCE(AVG(rating), 0.0) AS avg_r FROM workshop_reviews WHERE theme_id = ?",
            (theme_id,),
        ).fetchone()
        cnt = int(agg["cnt"]) if agg else 0
        avg_r = round(float(agg["avg_r"]), 2) if agg else 0.0
        conn.execute(
            "UPDATE workshop_themes SET rating_avg = ?, rating_count = ? WHERE id = ?",
            (avg_r, cnt, theme_id),
        )
    return {"themeId": theme_id, "ratingAvg": avg_r, "ratingCount": cnt}


@app.get("/api/v1/workshop/themes/{theme_id}/reviews")
def list_workshop_reviews(theme_id: str) -> list[dict[str, Any]]:
    with db_session() as conn:
        rows = conn.execute(
            "SELECT id, author_name, rating, comment, created_at FROM workshop_reviews "
            "WHERE theme_id = ? ORDER BY created_at DESC LIMIT 50",
            (theme_id,),
        ).fetchall()
    return [
        {
            "id": r["id"],
            "author": r["author_name"],
            "rating": int(r["rating"]),
            "comment": r["comment"],
            "createdAt": int(r["created_at"]),
        }
        for r in rows
    ]


@app.post("/api/v1/workshop/themes/{theme_id}/download")
def download_workshop_theme(theme_id: str) -> dict[str, Any]:
    with db_session() as conn:
        row = conn.execute(
            "SELECT id, author_name, name, description, theme_json, package_sha256, downloads, published_at "
            "FROM workshop_themes WHERE id = ? AND moderation_status = 'approved'",
            (theme_id,),
        ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Theme not found")
        conn.execute(
            "UPDATE workshop_themes SET downloads = downloads + 1 WHERE id = ?",
            (theme_id,),
        )
        new_downloads = int(row["downloads"]) + 1
    return {
        "id": row["id"],
        "author": row["author_name"],
        "name": row["name"],
        "description": row["description"],
        "themeJson": row["theme_json"],
        "sha256": row["package_sha256"],
        "downloads": new_downloads,
        "publishedAt": row["published_at"],
    }


@app.delete("/api/v1/workshop/themes/{theme_id}")
def delete_workshop_theme(
    theme_id: str, auth: Annotated[AuthContext, Depends(_require_auth)]
) -> dict[str, str]:
    with db_session(user_id=auth.user_id) as conn:
        row = conn.execute(
            "SELECT author_id FROM workshop_themes WHERE id = ?", (theme_id,)
        ).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Theme not found")
        if row["author_id"] != auth.user_id and auth.role not in {"moderator", "admin"}:
            _audit(conn, actor_user_id=auth.user_id, action="workshop.delete", outcome="forbidden", target_id=theme_id)
            conn.commit()
            raise HTTPException(status_code=403, detail="Not authorized to delete this theme")
        conn.execute("DELETE FROM workshop_themes WHERE id = ?", (theme_id,))
        _OBJECT_STORAGE.delete_theme(theme_id)
        _audit(conn, actor_user_id=auth.user_id, action="workshop.delete", outcome="deleted", target_id=theme_id)
    return {"status": "deleted"}


@app.post("/api/v1/workshop/themes/{theme_id}/report")
def report_workshop_theme(
    theme_id: str, body: WorkshopReportRequest, auth: Annotated[AuthContext, Depends(_require_auth)]
) -> dict[str, str]:
    clean_reason = _sanitize_text(body.reason, 240)
    now = int(time.time())
    with db_session(user_id=auth.user_id) as conn:
        row = conn.execute("SELECT id FROM workshop_themes WHERE id = ?", (theme_id,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Theme not found")
        # Portable SQLite/PostgreSQL upsert: duplicate reports must not inflate
        # the report counter or trigger moderation.
        inserted = conn.execute(
            "INSERT INTO workshop_reports (id, theme_id, reporter_id, reason, created_at) "
            "VALUES (?, ?, ?, ?, ?) ON CONFLICT(theme_id, reporter_id) DO NOTHING",
            (secrets.token_hex(12), theme_id, auth.user_id, clean_reason, now),
        )
        if inserted.rowcount > 0:
            conn.execute(
                "UPDATE workshop_themes SET report_count = report_count + 1, "
                "moderation_status = CASE WHEN report_count + 1 >= 3 THEN 'quarantined' ELSE moderation_status END "
                "WHERE id = ?",
                (theme_id,),
            )
        _audit(
            conn,
            actor_user_id=auth.user_id,
            action="workshop.report",
            outcome="recorded" if inserted.rowcount > 0 else "duplicate_ignored",
            target_id=theme_id,
        )
    return {"status": "reported"}


@app.post("/api/v1/admin/workshop/themes/{theme_id}/moderation")
def moderate_workshop_theme(
    theme_id: str,
    body: ModerationUpdateRequest,
    auth: Annotated[AuthContext, Depends(_require_moderator)],
) -> dict[str, str]:
    with db_session(user_id=auth.user_id) as conn:
        row = conn.execute("SELECT id FROM workshop_themes WHERE id = ?", (theme_id,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Theme not found")
        conn.execute(
            "UPDATE workshop_themes SET moderation_status = ? WHERE id = ?",
            (body.status, theme_id),
        )
        _audit(
            conn,
            actor_user_id=auth.user_id,
            action="admin.workshop.moderate",
            outcome=body.status,
            target_id=theme_id,
        )
    return {"status": body.status}


# ---------------------------------------------------------------------------
# Synced Playlists (Strict Object-Level Ownership Authorization)
# ---------------------------------------------------------------------------


@app.put("/api/v1/playlists/{playlist_id}")
def upsert_synced_playlist(
    playlist_id: str, body: PlaylistSyncRequest, auth: Annotated[AuthContext, Depends(_require_auth)]
) -> dict[str, Any]:
    if not re.fullmatch(r"[a-zA-Z0-9_\-]{1,64}", playlist_id):
        raise HTTPException(status_code=400, detail="Invalid playlist ID")
    try:
        json.loads(body.payloadJson)
    except json.JSONDecodeError as exc:
        raise HTTPException(status_code=400, detail="Invalid playlist JSON") from exc

    now = int(time.time())
    with db_session(user_id=auth.user_id) as conn:
        conn.execute(
            "INSERT INTO synced_playlists (user_id, playlist_id, payload_json, updated_at) "
            "VALUES (?, ?, ?, ?) "
            "ON CONFLICT(user_id, playlist_id) DO UPDATE SET payload_json = excluded.payload_json, updated_at = excluded.updated_at",
            (auth.user_id, playlist_id, body.payloadJson, now),
        )
    return {"playlistId": playlist_id, "updatedAt": now}


@app.get("/api/v1/playlists/{playlist_id}")
def get_synced_playlist(
    playlist_id: str, auth: Annotated[AuthContext, Depends(_require_auth)]
) -> dict[str, Any]:
    with db_session(user_id=auth.user_id) as conn:
        row = conn.execute(
            "SELECT playlist_id, payload_json, updated_at FROM synced_playlists WHERE user_id = ? AND playlist_id = ?",
            (auth.user_id, playlist_id),
        ).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Playlist not found")
    return {
        "playlistId": row["playlist_id"],
        "payloadJson": row["payload_json"],
        "updatedAt": row["updated_at"],
    }


@app.get("/api/v1/profile")
def get_profile(auth: Annotated[AuthContext, Depends(_require_auth)]) -> dict[str, Any]:
    with db_session(user_id=auth.user_id) as conn:
        row = conn.execute(
            "SELECT id, email, display_name, role, email_verified, mfa_enabled, created_at FROM users WHERE id = ?",
            (auth.user_id,),
        ).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="User not found")
    return dict(row)


@app.patch("/api/v1/profile")
def update_profile(
    body: ProfileUpdateRequest, auth: Annotated[AuthContext, Depends(_require_auth)]
) -> dict[str, Any]:
    clean = _sanitize_text(body.display_name, 60)
    with db_session(user_id=auth.user_id) as conn:
        conn.execute(
            "UPDATE users SET display_name = ? WHERE id = ?",
            (clean, auth.user_id),
        )
        _audit(conn, actor_user_id=auth.user_id, action="profile.update", outcome="updated")
    return {"displayName": clean}


@app.put("/api/v1/sync/favorites")
def put_synced_favorites(
    body: FavoritesSyncRequest, auth: Annotated[AuthContext, Depends(_require_auth)]
) -> dict[str, Any]:
    try:
        json.loads(body.payloadJson)
    except json.JSONDecodeError as exc:
        raise HTTPException(status_code=400, detail="Invalid favorites JSON") from exc
    now = int(time.time())
    with db_session(user_id=auth.user_id) as conn:
        conn.execute(
            "INSERT INTO synced_favorites (user_id, payload_json, updated_at) VALUES (?, ?, ?) "
            "ON CONFLICT(user_id) DO UPDATE SET payload_json = excluded.payload_json, updated_at = excluded.updated_at",
            (auth.user_id, body.payloadJson, now),
        )
    return {"updatedAt": now}


@app.get("/api/v1/sync/favorites")
def get_synced_favorites(auth: Annotated[AuthContext, Depends(_require_auth)]) -> dict[str, Any]:
    with db_session(user_id=auth.user_id) as conn:
        row = conn.execute(
            "SELECT payload_json, updated_at FROM synced_favorites WHERE user_id = ?",
            (auth.user_id,),
        ).fetchone()
    return {
        "payloadJson": row["payload_json"] if row else "[]",
        "updatedAt": int(row["updated_at"]) if row else 0,
    }


@app.put("/api/v1/sync/themes/{theme_id}")
def put_synced_theme(
    theme_id: str,
    body: ThemeSyncRequest,
    auth: Annotated[AuthContext, Depends(_require_auth)],
) -> dict[str, Any]:
    if not re.fullmatch(r"[a-zA-Z0-9_\-]{1,64}", theme_id):
        raise HTTPException(status_code=400, detail="Invalid theme ID")
    safe_json, _ = _validate_sbtheme_json(body.payloadJson)
    now = int(time.time())
    with db_session(user_id=auth.user_id) as conn:
        conn.execute(
            "INSERT INTO synced_themes (user_id, theme_id, payload_json, updated_at) VALUES (?, ?, ?, ?) "
            "ON CONFLICT(user_id, theme_id) DO UPDATE SET payload_json = excluded.payload_json, updated_at = excluded.updated_at",
            (auth.user_id, theme_id, safe_json, now),
        )
    return {"themeId": theme_id, "updatedAt": now}


@app.get("/api/v1/sync/themes")
def get_synced_themes(auth: Annotated[AuthContext, Depends(_require_auth)]) -> list[dict[str, Any]]:
    with db_session(user_id=auth.user_id) as conn:
        rows = conn.execute(
            "SELECT theme_id, payload_json, updated_at FROM synced_themes WHERE user_id = ? ORDER BY updated_at DESC",
            (auth.user_id,),
        ).fetchall()
    return [
        {
            "themeId": r["theme_id"],
            "payloadJson": r["payload_json"],
            "updatedAt": int(r["updated_at"]),
        }
        for r in rows
    ]


# ---------------------------------------------------------------------------
# Privacy: Personal Data Export & Account Deletion
# ---------------------------------------------------------------------------


@app.get("/api/v1/account/export")
def export_account_data(auth: Annotated[AuthContext, Depends(_require_auth)]) -> dict[str, Any]:
    with db_session(user_id=auth.user_id) as conn:
        user = conn.execute(
            "SELECT id, email, display_name, email_verified, mfa_enabled, created_at FROM users WHERE id = ?",
            (auth.user_id,),
        ).fetchone()
        playlists = conn.execute(
            "SELECT playlist_id, payload_json, updated_at FROM synced_playlists WHERE user_id = ?",
            (auth.user_id,),
        ).fetchall()
        themes = conn.execute(
            "SELECT id, name, description, moderation_status, published_at FROM workshop_themes WHERE author_id = ?",
            (auth.user_id,),
        ).fetchall()
        _audit(conn, actor_user_id=auth.user_id, action="account.export", outcome="exported")

    return {
        "user": dict(user) if user else None,
        "syncedPlaylists": [dict(p) for p in playlists],
        "publishedThemes": [dict(t) for t in themes],
    }


@app.delete("/api/v1/account")
def delete_account(auth: Annotated[AuthContext, Depends(_require_auth)]) -> dict[str, str]:
    with db_session(user_id=auth.user_id) as conn:
        conn.execute(
            "INSERT INTO revoked_access_tokens (jti, expires_at) VALUES (?, ?) ON CONFLICT(jti) DO NOTHING",
            (auth.jti, int(time.time()) + ACCESS_TTL_SECONDS),
        )
        conn.execute("DELETE FROM users WHERE id = ?", (auth.user_id,))
        _audit(conn, actor_user_id=auth.user_id, action="account.delete", outcome="deleted")
    return {"status": "account_deleted"}
