# SoundBloom Privacy Policy & Data Minimization

**Last Updated:** 2026-11-30

---

## 1. Offline-First & Zero Generative AI Guarantee
- SoundBloom works completely offline for local lossless music playback, DSP/Parametric EQ, synchronized lyrics, and local Theme Studio customization.
- SoundBloom contains **zero generative AI**, no LLM API calls, no AI profiling, and no voice/telemetry harvesting.

## 2. What Data Is Stored & Where
- **Local Workstation (`%LOCALAPPDATA%\SoundBloom\soundbloom.db`):** Library file metadata, watched folder paths, local playlists, listening history (`listening_history`), playback session position/queue (`playback_session`), and per-DAC audio profiles (`device_audio_profiles`).
- **Local Encrypted Credentials (`encrypted_secrets` table):** Provider credentials / optional sync tokens are encrypted via **Windows DPAPI** (`CryptProtectData` tied to your Windows user account) and never written in plaintext to disk.
- **Optional Cloud Sync & Workshop Backend (Opt-In Only):** When signed in, stores email, display name, Argon2id password hash, active session metadata, user-synced playlists, and user-published declarative themes.

## 3. User Privacy Rights & Controls
- **Personal Data Export:** Locally via `SoundBloomDatabase.exportPersonalDataJson()` and remotely via `GET /api/v1/account/export` (explicitly excluding password hashes and encrypted credential blobs).
- **Listening History Controls & Retention:** Clear all history via `clearListeningHistory()` or retain bounded history via `purgeHistoryOlderThan(Duration maxAge)`.
- **Account & Data Deletion:** `DELETE /api/v1/account` deletes the user account, cascades synced playlists/sessions/tokens, and revokes the active JTI; locally `deleteAllUserData()` wipes all user tables.
- **Privacy-Safe Logging:** Passwords, `Bearer` tokens, Subsonic salts/tokens, and email addresses are redacted via `PrivacySafeLogger.redact` and omitted from backend `audit_logs`.
