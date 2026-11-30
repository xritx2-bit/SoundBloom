# SoundBloom — Production Deployment Guide

**Updated:** 2026-11-30  
Follow this guide after provisioning external credentials listed in [EXTERNAL_SETUP_GUIDE.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/EXTERNAL_SETUP_GUIDE.md).

---

## 1. Provision Supabase PostgreSQL & Theme Object Storage
1. Create a Supabase project in your target production region.
2. In **Storage**, create a bucket named `soundbloom-themes`:
   - Set allowed MIME type: `application/json` (or `.sbtheme` JSON packages).
   - Keep public direct anonymous uploads disabled (`backend/main.py` uploads objects server-side with `SUPABASE_SERVICE_ROLE_KEY`).
3. Copy your PostgreSQL URI (`db.<project_ref>.supabase.co:5432`) and `service_role` key.

## 2. Configure Backend Environment & Run Migrations
1. Copy `backend/.env.example` to `backend/.env` (never commit `backend/.env`):
   ```powershell
   Copy-Item backend\.env.example backend\.env
   ```
2. Populate real secrets in `backend/.env` (`SOUNDBLOOM_JWT_SECRET`, `SOUNDBLOOM_DATABASE_URL`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SOUNDBLOOM_CORS_ORIGINS=https://workshop.soundbloom.app`).
3. Apply SQL migrations (`000`, `001_security_rls.sql`, `002`, `003_workshop_reviews_sync.sql`) using [migrate.py](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/migrate.py):
   ```powershell
   cd backend
   pip install -r requirements.txt
   python migrate.py
   ```

## 3. Deploy API & Reverse Proxy with Docker Compose
Launch the FastAPI container + Caddy TLS reverse proxy defined in [docker-compose.yml](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/docker-compose.yml) and [Caddyfile](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/Caddyfile):
```bash
cd backend
docker compose up -d --build
```
Verify local/origin readiness:
```bash
curl -fsS http://127.0.0.1:8000/health
```
Expected payload: `{"status":"ok","db_engine":"postgresql","object_storage":"supabase"}`

## 4. Configure Cloudflare DNS, TLS & WAF
1. Add a proxied (Orange Cloud) `A`/`AAAA` DNS record for `workshop.soundbloom.app` pointing to your origin server.
2. Under **SSL/TLS -> Overview**, set encryption mode to **Full (Strict)**.
3. Under **SSL/TLS -> Edge Certificates**, enable **Always Use HTTPS** and **Automatic HTTPS Rewrites**.
4. Configure Cloudflare WAF rate-limiting rules on:
   - `POST /api/v1/auth/login`
   - `POST /api/v1/auth/register`
   - `POST /api/v1/workshop/themes`
   - `POST /api/v1/workshop/themes/*/reviews`

## 5. Publish Signed Desktop & Android Releases
1. **(Windows) Authenticode Sign:** Sign `apps/desktop/build/windows/x64/runner/Release/SoundBloom.exe`, repackage with `scripts/package_windows.ps1`, then sign `dist/SoundBloom-Setup.exe` via [sign_windows.ps1](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/scripts/sign_windows.ps1).
2. **(Android) Store Submission:** Upload signed `dist/android/SoundBloom.aab` (verified against `CN=SoundBloom Release, O=SoundBloom, C=IN`) to Google Play Console or distribute `dist/android/SoundBloom.apk`.
3. **(Update Feeds) Ed25519 Manifests:** Re-run [sign_update_manifest.py](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/scripts/sign_update_manifest.py) if installer SHA-256 changes after Authenticode signing, and host `dist/SoundBloom-windows-update.json` and `dist/android/SoundBloom-android-update.json` on your HTTPS CDN alongside the binaries.
