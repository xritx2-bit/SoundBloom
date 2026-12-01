# SoundBloom — External Accounts, Credentials & Hardware Setup Guide

**Updated:** 2026-11-30  
All local offline features, zero-key global discovery providers, Windows USB DAC playback, and Theme Studio `.sbtheme` exports work immediately with no third-party sign-up. This guide lists every optional external service, credential, signing certificate, and physical hardware item required for public deployment or commercial catalog extensions.

---

## 1. Backend Hosting & Cloud Storage Credentials (Required for Online Workshop & Cloud Sync)

| Environment Variable | Source / Provider | Notes |
| :--- | :--- | :--- |
| `SOUNDBLOOM_ENV` | Runtime config (`production`) | Enables fail-closed JWT secret and strict production rules. |
| `SOUNDBLOOM_JWT_SECRET` | `python -c "import secrets; print(secrets.token_hex(32))"` | Generate at least 64 random hex characters; never reuse defaults or commit to Git. |
| `SOUNDBLOOM_CORS_ORIGINS` | Your HTTPS domain | Exact origin allowlist (e.g., `https://workshop.soundbloom.app`); never `*`. |
| `SOUNDBLOOM_DATABASE_URL` | Supabase / Managed PostgreSQL | `postgresql://postgres:<password>@db.<project_ref>.supabase.co:5432/postgres` |
| `SOUNDBLOOM_PG_SSLMODE` | PostgreSQL TLS (`require`) | Enforces TLS transport between FastAPI API and Postgres. |
| `SUPABASE_URL` | Supabase Dashboard -> API | `https://<project_ref>.supabase.co` |
| `SUPABASE_SERVICE_ROLE_KEY` | Supabase Dashboard -> API | Server-only secret (`backend/.env`); **never** embed in desktop or Android binaries. |
| `SUPABASE_STORAGE_BUCKET` | Supabase Storage | Create bucket `soundbloom-themes` with public anonymous writes disabled. |
| `SOUNDBLOOM_TRUST_PROXY` & `SOUNDBLOOM_TRUSTED_PROXIES` | Caddy / Cloudflare proxy setup | Restrict trusted reverse-proxy CIDRs (e.g. `127.0.0.1/32,::1/128,172.16.0.0/12`). |

---

## 1A. Production Account Email Delivery (Mandatory Before Public Registration)

The production API now requires a configured authenticated SMTP provider for
email verification and password reset. Without valid SMTP settings, these
endpoints return HTTP 503 instead of misleading users that an email was sent.

Configure `SOUNDBLOOM_SMTP_HOST`, `SOUNDBLOOM_SMTP_PORT`,
`SOUNDBLOOM_SMTP_USERNAME`, `SOUNDBLOOM_SMTP_PASSWORD`,
`SOUNDBLOOM_SMTP_FROM` and `SOUNDBLOOM_SMTP_TLS_MODE` in the **backend-only**
secret store. Use `ssl` with implicit TLS, typically port 465, or
`starttls`, typically port 587. Do not enable plaintext SMTP.
Copy only the placeholder names from `backend/.env.example`; never commit values.

Verification tokens are delivered by email and are not returned by production
API responses. The receiving app must provide a way to paste a one-time token
into the appropriate email-verification or password-reset form.

Before public release, test actual mail delivery (including spam-folder
behavior, sender domain SPF/DKIM/DMARC, DNS, rate limits, retries and failure
recovery) against an approved email provider. A durable outbox/worker is still
recommended before scaling traffic: synchronous SMTP happens during account
database transactions at present.

---

## 2. Code Signing & Update Signing Credentials (Stored Outside Git)

1. **Android Upload Keystore & Ed25519 Manifest Key (Already Generated Locally Outside Git):**
   - Path: `%USERPROFILE%\.soundbloom\signing\soundbloom-upload.jks`, `key.properties`, `update_ed25519.key`, and `update_ed25519.pub.b64` via [generate_release_keys.ps1](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/scripts/generate_release_keys.ps1).
   - **Action Required Before Google Play Submission:** Back up `soundbloom-upload.jks` and `key.properties` into an offline hardware vault/password manager and enroll in **Play App Signing** in Google Play Console.
2. **Windows EV/OV Authenticode Certificate (Required Before Public Windows Distribution):**
   - Current builds (`SoundBloom.exe`, `SoundBloom-Setup.exe`) are **unsigned against Authenticode** and will display Microsoft Defender SmartScreen prompts on external Windows PCs.
   - Purchase/obtain a trusted Authenticode `.pfx` certificate (or USB HSM token) from a Microsoft Trusted Root CA, set `$env:SOUNDBLOOM_CERT_PFX` and `$env:SOUNDBLOOM_CERT_PASSWORD` (or `$env:SOUNDBLOOM_CERT_SHA1`), and run [sign_windows.ps1](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/scripts/sign_windows.ps1).

---

## 3. Global Music Streaming Providers & Developer APIs

- **Built-In / Zero-Key Authorized Providers (Work Out of the Box):**
  - `AudiusCatalogProvider` (`discoveryprovider.audius.co`)
  - `RadioBrowserProvider` (`de1.api.radio-browser.info`)
  - `InternetArchiveCatalogProvider` (`archive.org`)
  - `LrclibLyricsClient` (`lrclib.net`)
  - `OpenSubsonicProvider` (connects to user's self-hosted Navidrome / Airsonic / Subsonic instance)
- **Optional Developer Key (`JamendoCatalogProvider`):**
  - Register an app at `https://devportal.jamendo.com` to obtain `JAMENDO_CLIENT_ID` and pass `--dart-define=JAMENDO_CLIENT_ID=<your_id>` when building.
- **Commercial Partner Catalogs (Spotify, Apple Music, Tidal, Qobuz):**
  - Require formal commercial licensing/partner agreements, registered OAuth redirect URIs (`OAuthPkcePair` already prepared in `packages/app_core`), and active listener subscriptions.

---

## 4. Physical Hardware Required for Remaining Physical-Only Tests
1. **Android Physical Phone (Android 13–15+):** Verify physical Bluetooth A2DP/BLE headset AVRCP button presses & disconnect pause, physical 3.5mm / USB-C external DAC hot-plug & unplug `AUDIO_BECOMING_NOISY` pause, real cellular incoming-call audio focus interruption, and multi-hour physical Doze battery drain.
2. **Apple Hardware (Future iOS Release):** macOS with Xcode and an Apple Developer Program membership (`\$99/year`) + physical iPhone to compile and test `platforms/ios_audio_session/SoundBloomAudioSessionHandler.swift`.
