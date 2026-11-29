# SoundBloom Security Architecture & Policy

**Last Updated:** 2026-11-30  
**Security Posture:** Hardened Windows 11 Desktop & Sync/Workshop Backend (Local & CI Security Gates Verified; External Cloud Infra & Production Code-Signing Pending Provisioning)  
**Guarantee Scope:** SoundBloom implements defense-in-depth per OWASP ASVS, OWASP API Security Top 10, and OWASP MASVS. No software system is unhackable; residual and deployment-dependent controls are tracked explicitly in [RELEASE_SECURITY_CHECKLIST.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/RELEASE_SECURITY_CHECKLIST.md).

---

## 1. Local-First Privacy & Credential Storage
- SoundBloom runs offline without accounts, cloud telemetry, or generative AI services.
- Music indexes, playlists, history, and preferences reside locally in SQLite (`%LOCALAPPDATA%\SoundBloom\soundbloom.db`) using parameterized queries (`LIKE ... ESCAPE '\'`).
- Local OAuth/provider secrets use [SoundBloomSecretStore](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/local_storage/lib/src/secure_store.dart) backed by Windows DPAPI (`CryptProtectData` / `CryptUnprotectData` via `crypt32.dll`, `CRYPTPROTECT_UI_FORBIDDEN`) so plaintext credentials are never persisted to SQLite.
- On future Android (Phase 14) and iOS builds, secrets must route through Android Keystore (`EncryptedSharedPreferences`/Keystore AEAD) and Apple Keychain Services.

## 2. Native Engine & Windows Binary Security
- Both [soundbloom_audio.dll](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_engine/native/CMakeLists.txt) and [soundbloom_desktop.exe](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/desktop/windows/CMakeLists.txt) are compiled with MSVC `/GS`, `/sdl`, `/guard:cf`, `/DYNAMICBASE`, `/HIGHENTROPYVA`, `/NXCOMPAT`, `/GUARD:CF`, and `/DEPENDENTLOADFLAG:0x800` (verified via `dumpbin /headers`).
- [main.cpp](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/desktop/windows/runner/main.cpp) invokes `SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_APPLICATION_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32)` and [native_bindings.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_engine/lib/src/native_bindings.dart) avoids bare relative CWD DLL loading.
- Native decoders ([decoder.cpp](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_engine/native/src/decoder.cpp)), DSP ([dsp_pipeline.cpp](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_engine/native/src/dsp_pipeline.cpp)), and WASAPI state ([wasapi_engine.cpp](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_engine/native/src/wasapi_engine.cpp)) reject remote/UNC SSRF paths, validate sample-rate (`8–768 kHz`) and channel (`1–8`) geometry, bound read allocations, guard integer overflows on seek, and sanitize `NaN`/`Inf` floats.

## 3. Network, Music Providers & Workshop Themes
- Outbound requests use [SoundBloomUrlSecurity](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/app_core/lib/src/security.dart) and `SoundBloomHttpHelper` with DNS-resolution SSRF filtering (blocking loopback, RFC1918 private ranges, `169.254.0.0/16` metadata, IPv6 ULA/link-local, and embedded `user:pass@`), per-hop redirect validation, 8s connect / 12s request timeouts, and bounded response sizing.
- Declarative `.sbtheme` packages and Community Workshop archives enforce strict key allowlists, HTML/script rejection, ZIP central-directory bomb/symlink/traversal checks, SVG active-tag stripping, font magic checks, and image dimension limits ([THEME_SECURITY.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/THEME_SECURITY.md)).

## 4. Vulnerability Reporting & Secrets Policy
- `.env` and key materials are git-ignored; `scripts/security_scan.ps1` runs pattern hygiene checks across the repo.
- Security issue response and rotation workflows are defined in [INCIDENT_RESPONSE.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/INCIDENT_RESPONSE.md).
