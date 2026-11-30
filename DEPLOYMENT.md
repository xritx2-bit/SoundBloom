# SoundBloom — Production Deployment & Credential Guide

## 1. Required Credentials & External Accounts
Before deploying SoundBloom's online services publicly or submitting signed store binaries, provision these credentials outside Git:

1. **PostgreSQL / Supabase Project**
   - `SOUNDBLOOM_DATABASE_URL`: Supabase Postgres connection string (`postgresql://postgres:<password>@db.<project_ref>.supabase.co:5432/postgres`).
   - `SUPABASE_URL`: `https://<project_ref>.supabase.co`
   - `SUPABASE_SERVICE_ROLE_KEY`: Used only on the FastAPI server (never embedded in desktop or mobile apps).
   - `SUPABASE_STORAGE_BUCKET`: Private or authenticated bucket named `soundbloom-themes` for `.sbtheme` packages.
2. **Backend Token Signing & CORS**
   - `SOUNDBLOOM_JWT_SECRET`: Cryptographic 64+ character random secret (`python -c "import secrets; print(secrets.token_hex(32))"`).
   - `SOUNDBLOOM_CORS_ORIGINS`: Exact HTTPS origin allowlist (never `*`).
3. **Cloudflare DNS & WAF**
   - Domain DNS A/AAAA record proxied (Orange Cloud) to your origin host running `backend/Caddyfile`.
   - SSL/TLS Mode: **Full (Strict)** with Origin Certificate or Caddy Let's Encrypt TLS.
   - Rate-limit / WAF rules on `/api/v1/auth/login`, `/api/v1/auth/register`, and `/api/v1/workshop/themes`.
4. **Release Signing Keys (Outside Git)**
   - **Android Upload Keystore:** Generated locally at `%USERPROFILE%\.soundbloom\signing\soundbloom-upload.jks` + `key.properties` via `scripts/generate_release_keys.ps1` (back up securely in a hardware vault/password manager for Google Play App Signing).
   - **Ed25519 Update Manifest Signing Key:** Generated at `%USERPROFILE%\.soundbloom\signing\update_ed25519.key`; sign update manifests via `scripts/sign_update_manifest.py`.
   - **Windows Authenticode Code-Signing Certificate:** Trusted EV/OV `.pfx` or hardware token + `scripts/sign_windows.ps1`.
5. **Global Music Catalog Credentials (Optional Commercial Providers)**
   - **Built-in / Zero-Key Authorized Providers:** Audius (`discoveryprovider.audius.co`), Radio Browser (`de1.api.radio-browser.info`), Internet Archive Audio (`archive.org`), and LRCLIB synced lyrics (`lrclib.net`).
   - **Jamendo Developer Key (Free/Commercial CC Catalog):** `JAMENDO_CLIENT_ID` from `devportal.jamendo.com`.
   - **Spotify / Tidal / Qobuz / Apple Music:** Require commercial partner agreements, registered OAuth Client IDs, and user subscriptions under each provider's Developer Terms of Service.
   - **Personal Media Server:** User-provided OpenSubsonic / Navidrome server URL, username, and password in Settings.

---

## 2. Step-by-Step Supabase + Cloudflare + Docker Deployment
1. In **Supabase**, create a new project, create storage bucket `soundbloom-themes` (public read disabled, 100 KB max object size, `application/json` MIME allowed), and copy the Postgres connection URI + `service_role` key.
2. Copy `backend/.env.example` to `backend/.env` (never commit `.env`) and populate real secrets.
3. Run PostgreSQL schema & RLS migrations:
   ```bash
   cd backend
   pip install -r requirements.txt
   python migrate.py
   ```
4. Launch the containerized API + Caddy TLS reverse proxy:
   ```bash
   cd backend
   docker compose up -d --build
   ```
5. In **Cloudflare**, point `workshop.soundbloom.app` to the server IP, enable **Full (Strict)** TLS, enable **Always Use HTTPS**, and verify `https://workshop.soundbloom.app/health` returns `{"status":"ok","db_engine":"postgresql","object_storage":"supabase"}`.
