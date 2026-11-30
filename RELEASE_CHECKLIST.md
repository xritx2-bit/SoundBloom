# SoundBloom — Final Production Release Checklist

**Version:** `0.1.0`  
**Evaluated:** 2026-11-30

---

## Pre-Release Verification Status

| Category | Check Item | Status | Evidence / Owner Action |
| :--- | :--- | :--- | :--- |
| **Core Tests** | All 17 Flutter/Dart packages & apps pass | **Done (`42/42`)** | Verified via `flutter test -j 1` across `apps/*` and `packages/*` |
| **Static Analysis** | Zero compiler/analyzer errors & warnings | **Done (`0` err / `0` warn)** | `flutter analyze --no-pub` clean across all 17 targets |
| **Hardware Audio** | Native C++20 WASAPI + USB DAC Bit-Perfect test | **Done (`5/5`)** | `Headphones (Audiocular Arc)` verified `44.1`–`192 kHz` |
| **Benchmark** | 10,000-track indexing & search latency | **Done** | `insert=108ms`, `sqliteSearch=4ms`, `fuzzyMatch=169ms` |
| **Native Security** | C++ ASan / fuzz suite + `/guard:cf`/ASLR/DEP | **Done** | `soundbloom_audio_security_tests.exe` passed |
| **Backend Security** | Auth, MFA, BOLA, reviews, sync, CORS, linter | **Done (`5/5 OK`)** | `python backend/test_backend.py` & `ruff check backend/` |
| **Supply Chain** | Secret scan & CycloneDX SBOM generated | **Done** | `0` secrets across `200` files; `docs/SBOM.cdx.json` (`28` components) |
| **Windows Build** | `SoundBloom.exe`, `Portable.zip`, `Setup.exe`, install/launch/uninstall | **Done** | Silent install, outside-workspace launch, running-process uninstall clean |
| **Update Manifests** | Ed25519 manifests generated for Windows & Android | **Done** | `dist/SoundBloom-windows-update.json` & `dist/android/SoundBloom-android-update.json` |
| **Android Build** | Signed `SoundBloom.apk` & `SoundBloom.aab` (`RSA 4096`) | **Done** | Verified with `apksigner verify`; keystore stored outside Git |
| **Android Emulator** | Clean install, MediaStore discovery, lock-screen playback, screenshots | **Done** | `PLAYING(3)` (`0 -> 4293 ms`), notif `id=1001`, `0` logcat errors |
| **Windows Authenticode** | Sign `SoundBloom.exe` & `SoundBloom-Setup.exe` with EV/OV cert | **Pending (User Cert)** | Run `scripts/sign_windows.ps1` with trusted `.pfx`/HSM cert |
| **Cloud Infra** | Deploy Supabase PostgreSQL/Storage, Docker/Caddy, Cloudflare WAF | **Pending (User Ops)** | Follow [DEPLOYMENT_GUIDE.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/DEPLOYMENT_GUIDE.md) |
| **Physical Mobile QA** | Verify physical Bluetooth, USB-C DAC, cellular call focus, Doze battery | **Pending (Hardware)** | Test signed `SoundBloom.apk` on a physical Android phone |
