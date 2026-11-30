# SoundBloom — Verified Code Gaps and Release Gates

Review basis: GitHub `master` at `7195f8700a4564d1f637e6cfb7cb546bfb93d627` (2026-11-30). This is a **source review**, not a successful local Flutter/Android/Windows build. Reports in the repository describe past tests; they were not independently rerun here.

## Addressed in this branch

- `packages/music_library/lib/src/library_scanner.dart` previously checked **every** indexed local track for existence after scanning **any** folder. Rescanning `Music` while a USB drive was unplugged therefore deleted library metadata for tracks on the absent drive.
- Missing-file pruning is now limited to paths underneath **accessible directories included in the current scan**. A disconnected or unscanned directory retains its records.
- A self-contained regression test synthesizes a minimal WAV header and verifies both cleanup of genuinely removed local files and preservation of offline-library entries.
- CI runs this targeted regression test without requiring local, untracked `test-media` assets.

## Production blockers found during source inspection

### P0 — Production database path is not end-to-end validated

- `backend/main.py::db_session` selects PostgreSQL when `SOUNDBLOOM_DATABASE_URL` is set, but most backend tests only exercise SQLite.
- `backend/main.py` includes SQLite syntax such as `INSERT OR IGNORE` and catches `sqlite3.IntegrityError`; these are not portable to PostgreSQL as written.
- `backend/migrations/001_security_rls.sql` enables row-level security on `auth_sessions` and `synced_playlists` using `current_setting('app.current_user_id', true)`. `db_session` does not set this context for authenticated operations, and account login/refresh must operate before a user context is established.
- Before deploying: create an isolated PostgreSQL test environment with a **least-privileged** app role; run migrations; test registration, verification, login, token refresh and revocation, playlist isolation, theme publishing, reporting and deletion. Correct SQL dialect differences and RLS design; do not disable RLS as a shortcut or use a database superuser for the app.

### P0 — Real account email delivery

- `backend/main.py::register` and password-reset routes generate verification/reset tokens, but production responses claim messages were queued without demonstrating an email delivery integration.
- Before public registration: add an approved email provider/SMTP integration, enqueue and audit delivery without exposing tokens, test failure/retry behavior, and prevent silent account lockout when mail is unavailable.

### P0 — Global catalog and streaming rights

- `packages/music_providers/lib/src/providers.dart` integrates local files, Audius, Radio Browser, Internet Archive, OpenSubsonic, and optional Jamendo.
- This is **not a licensed commercial catalog equivalent to Spotify or YouTube Music**. Live radio is not on-demand song playback; individual providers have separate terms, catalog limitations and permissions.
- Verify current provider API contracts, full-track rights, offline caching/download rights, audio-quality claims, and rate limits before public distribution. Do not bypass access controls.

### P0 — Public backend and Workshop deployment

- The repository's `EXTERNAL_SETUP_GUIDE.md` names required production database, Supabase Storage, TLS proxy, secrets and code-signing inputs. These are not evidence that a live production service is deployed.
- Do not expose a Workshop server before the PostgreSQL/RLS and email issues have been resolved and tested under the actual deployment configuration.

### P1 — Release and device acceptance

- `FINAL_TEST_REPORT.md` contains a reported Android emulator run and Windows-specific hardware results. These are not substitutes for physical Android device tests, a signed Windows installer, or current CI results.
- Confirm app lifecycle/uninstaller behavior, media key and Bluetooth controls, Android lock-screen/background operation, exclusive-mode coexistence, playback, catalog availability, accessible UI and long-running resource use.

## Next engineering sequence

1. Verify CI on this branch; review and merge the narrow library-scanner change.
2. Add PostgreSQL integration tests against a disposable database and least-privileged role. Fix dialect compatibility and design an RLS policy that supports pre-auth session creation safely.
3. Implement secure email delivery and reliable recovery for registration and password reset.
4. Run a live, authorized end-to-end provider playback matrix; label unavailable commercial catalogs clearly.
5. Deploy a private staging Workshop, test theme uploads, permissions, moderation and backups; only then consider public hosting.
6. Perform physical Windows and Android acceptance, security checks, production signing and release review.

No public rollout or claims of “every song in the world” until these gates are satisfied.
