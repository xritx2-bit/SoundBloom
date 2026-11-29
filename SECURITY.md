# SoundBloom Security & Privacy Policy

## 1. Local-First Privacy
- SoundBloom functions offline without requiring an account or cloud telemetry.
- Listening history, playlists, EQ profiles, and library indexes remain in local SQLite (`%LOCALAPPDATA%\SoundBloom\soundbloom.db`).
- Logs never record secrets, bearer tokens, passwords, or private endpoints.

## 2. Theme & Profile Validation
- `.sbtheme` packages use declarative JSON (`schemaVersion == 1`) validated by `SoundBloomThemeConfig.parseSbThemeJson` (and server-side in `backend/main.py`).
- Numeric values are clamped to safe bounds and zero arbitrary code, scripts, or templates are ever evaluated.
- AutoEQ `.txt` imports parse strictly numeric `Preamp` and `Filter` directives.

## 3. Optional Backend Security (`backend/main.py`)
- Passwords hashed with salted `PBKDF2-HMAC-SHA256` (120,000 iterations).
- Bearer tokens signed with `HMAC-SHA256` and verified via constant-time `hmac.compare_digest`.
- Parameterized SQLite queries prevent SQL injection.
- `.env.example` contains placeholders only; `.env` and key files are git-ignored.

## 4. Provider & Licensing Boundaries
- Only official or user-authorized APIs (Local, OpenSubsonic, Radio Browser, Audius) are integrated.
- No DRM circumvention, credential scraping, or unauthorized stream extraction.
