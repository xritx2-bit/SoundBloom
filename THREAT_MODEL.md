# SoundBloom Comprehensive Threat Model

**Methodology:** STRIDE + OWASP ASVS v4, OWASP API Security Top 10 (2023), and OWASP MASVS  
**Last Updated:** 2026-11-30

---

## 1. System Assets & Trust Boundaries

| Boundary ID | Boundary Crossing | Sensitive Assets | Trust Assumption |
| :--- | :--- | :--- | :--- |
| **TB-1** | Disk Media / Playlists -> C++ Native Engine (`dart:ffi`) | Heap memory, PCM buffers, WASAPI hardware handle | **Untrusted input:** Audio headers/sizes may be fuzzed or malformed. |
| **TB-2** | Flutter Shell <-> Win32 Runner (`MethodChannel soundbloom/background`) | Window handle, artwork file paths, exit hooks | **Validated IPC:** Artwork paths checked locally; strings length-capped; no UNC paths. |
| **TB-3** | Music Providers <-> Internet Directory APIs (Radio Browser, Audius, OpenSubsonic) | Host SSRF surface, provider tokens/salts | **Untrusted remote responses:** Redirects/URLs validated against private/metadata IPs. |
| **TB-4** | Community Workshop / Local Import -> Theme Engine (`packages/theme_studio`) | UI state, metadata text, bundle extraction path | **Potentially malicious:** Themes treated as untrusted inputs; strictly declarative JSON/safe assets. |
| **TB-5** | Client / Public Internet <-> FastAPI Backend -> PostgreSQL / SQLite | Argon2id hashes, HMAC access secrets, refresh sessions, playlists | **Untrusted requests:** Authenticated via HMAC + DB session state; object ownership checked server-side. |
| **TB-6** | Release Host <-> Desktop Auto-Updater | Executable & archive integrity | **Fail-closed:** Unsigned, HTTP, downgraded, or mismatched SHA-256 artifacts must be rejected. |

---

## 2. Component Threat Analysis & Mitigations

| Component | Key Threats (STRIDE) | Implemented / Designed Mitigations | Residual / Deployment Gap |
| :--- | :--- | :--- | :--- |
| **Windows Desktop Runner** | CWD DLL hijacking (`T1574.001`), missing exploit mitigations, elevation abuse | `SetDefaultDllDirectories`, `/GS`, `/sdl`, `/guard:cf`, `/DYNAMICBASE`, `/NXCOMPAT`, `/HIGHENTROPYVA`, `/DEPENDENTLOADFLAG:0x800`, standard user privileges | Needs offline Authenticode certificate for Windows SmartScreen trust |
| **Native C++ Audio Engine (`soundbloom_audio.dll`)** | Heap/buffer overflow on corrupt FLAC/WAV/MP3/AAC headers, integer overflow seek, `NaN` DSP DoS, Media Foundation `MFCreateSourceReaderFromURL` SSRF/SMB leak | Geometry validation (`1-8 ch`, `8k-768k Hz`), read frame caps (`65536`), overflow-safe seek math, `std::isfinite` guards, rejection of UNC/HTTP/SMB schemes, MSVC ASan + fuzz test harness | Continuous corpus fuzzing (libFuzzer/WinAFL) recommended post-CI |
| **Local Storage & Secrets** | Cleartext provider/backend token theft from `%LOCALAPPDATA%`, SQLite wildcard DoS | `SoundBloomSecretStore` via Windows DPAPI (`CryptProtectData`), parameterized queries with `ESCAPE '\'`, personal data purge/delete APIs | Full-disk encryption depends on host BitLocker; Phase 14 mobile Keystore/Keychain pending SDK |
| **Community Workshop & `.sbtheme`** | Zip-slip traversal, ZIP bombs, symlink escape, `.dll`/`.exe`/`.glsl` code execution, SVG `<script>`/SSRF, stored XSS | JSON key allowlist + forbidden-key rejection, `64 KB` cap, ZIP CD inspection (`maxRatio <= 20`, symlink `0xA000` block, extension allowlist), SVG/Font/PNG header validators, creator quota & auto-quarantine at 3 reports | Production CDN object-store virus scanning + human moderation dashboard pending hosting |
| **Music Streaming Providers** | SSRF to `169.254.169.254` / `127.0.0.1` via malicious radio `url_resolved` or redirects, Open redirect, slowloris response OOM | `SoundBloomUrlSecurity` IP/DNS rebinding guard, manual redirect hop checks (`<= 3`), `8s` connect/`12s` read timeout, `2 MB` cap, `OAuthPkcePair` (`S256`) | TLS certificate pinning for commercial partner SDKs when onboarded |
| **Backend API (`backend/main.py`) & DB** | Credential stuffing, refresh theft/replay, account enumeration, BOLA/IDOR on playlists/themes, privilege escalation, SQLi | Argon2id (`PyNaCl`), 15-min HMAC access tokens + JTI revocation, refresh family reuse revocation, TOTP MFA, anti-enumeration 200 responses, DB role & RLS migration (`001_security_rls.sql`), IP/account lockouts | Edge WAF/Cloudflare DDoS, HTTPS ingress, and automated off-site encrypted Postgres backups require cloud deployment |
| **Android & iOS (Future Phase 14+)** | Exported `MediaSessionService` hijacking, cleartext traffic, insecure backups, weak keystore | Least-privilege manifest snippet, `android:exported` scoped cleanly to Media3 service binder, mandatory Keystore/Keychain design | Implementation/testing deferred until Android SDK & Xcode macOS build hosts are active |
