# SoundBloom — Verified Code Gaps and Release Gates

Review basis: GitHub `master` + integrated branch updates (`2026-12-02`).

## Addressed Since Initial `7195f87` Review

- **Scoped Library Pruning (`packages/music_library`):** Missing-file pruning is limited to paths underneath accessible directories included in the current scan; disconnected/unscanned folders retain their indexed metadata cleanly.
- **Resilient Unified Search (`packages/discovery_engine`):** `DiscoveryEngine.searchAll` now enforces per-provider `providerTimeout` and isolates individual provider exceptions so partial results survive provider outages.
- **Production TLS Account Email Delivery (`backend/email_delivery.py` & `backend/main.py`):** Production `register` and `password-reset/request` fail closed with HTTP `503` if TLS SMTP (`ssl` / `starttls`) is unconfigured and roll back database transactions if SMTP sending fails, without exposing tokens in production API responses.
- **PostgreSQL Dialect & RLS Context (`backend/main.py`, `backend/migrations/001_security_rls.sql`, `backend/migrations/004_rls_preauth_and_sync_tables.sql`):** Replaced `INSERT OR IGNORE` / SQLite-only syntax with `ON CONFLICT(...) DO NOTHING`, made `CREATE ROLE soundbloom_app` idempotent with explicit table/sequence grants, added RLS on `synced_favorites` and `synced_themes` plus pre-auth `app.current_refresh_hash` `SELECT` policy on `auth_sessions`, and wired `_PgConnectionAdapter.set_rls_context` (`set_config('app.current_user_id', ..., true)`) and explicit transaction rollbacks across routes.

## Remaining Production Gates (Not Replaceable by Mocks or Emulators)

### P0 — Live PostgreSQL Integration Run Under Least-Privileged Role

- Adapter placeholder translation (`?` -> `%s`), RLS GUC propagation (`app.current_user_id`, `app.current_refresh_hash`), and rollback behavior are tested in `backend/test_backend.py` using fake connections; no local PostgreSQL server or Docker daemon is installed on this workstation to execute live `migrations/000`–`004` against `postgresql://`.
- Before public launch: provision an isolated staging PostgreSQL instance with `soundbloom_app`, run `backend/migrate.py`, and exercise end-to-end auth, RLS isolation, refresh reuse revocation, sync, Workshop, and GDPR delete routes against live Postgres.

### P0 — Live Email Provider Verification & Asynchronous Outbox

- TLS SMTP behavior is verified via mocked `smtplib` transport tests (`backend/test_email_delivery.py` and `backend/test_backend.py`).
- Before public registration: configure a real authenticated SMTP relay (`EXTERNAL_SETUP_GUIDE.md`), validate SPF/DKIM/DMARC deliverability, and add a durable background outbox before scaling traffic.

### P0 — Global Catalog & Streaming Rights

- `packages/music_providers/lib/src/providers.dart` integrates local files, Audius, Radio Browser, Internet Archive, OpenSubsonic, and optional Jamendo (`JAMENDO_CLIENT_ID`). Live radio is not on-demand song playback, and commercial streaming catalogs (Spotify, Apple Music, Tidal, Qobuz) require external partner agreements and client credentials.

### P0 — Public Backend & Workshop Deployment

- Live hosting (`SOUNDBLOOM_DATABASE_URL`, Supabase Storage bucket, TLS reverse proxy, Cloudflare WAF, `SOUNDBLOOM_JWT_SECRET`, `SOUNDBLOOM_SMTP_*`) must be provisioned outside Git per `DEPLOYMENT_GUIDE.md` and `EXTERNAL_SETUP_GUIDE.md`.

### P1 — Release Code Signing & Physical Device Acceptance

- Windows binaries lack an EV/OV Authenticode signature (`scripts/sign_windows.ps1`).
- Android emulator (`Medium_Phone_API_37.0`) and workstation USB DAC checks must be complemented by physical Android handset acceptance (Bluetooth AVRCP, wired/USB-C DAC hot-plug, real incoming cellular call focus, multi-hour Doze battery endurance) and manual Windows tray/media-key QA.
