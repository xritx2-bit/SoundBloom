# SoundBloom Dependency & Supply-Chain Security Audit

**Last Updated:** 2026-11-30  
**Generated SBOM:** [SBOM.cdx.json](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/docs/SBOM.cdx.json) (`CycloneDX 1.5`, `25` tracked components via [generate_sbom.ps1](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/scripts/generate_sbom.ps1))  
**Secret Hygiene Scan:** `scripts/security_scan.ps1` -> `0` secret pattern hits across `151` files.

---

## 1. Dependency Inventory & Review

| Layer | Component / Package | License / Source | Security Status & Notes |
| :--- | :--- | :--- | :--- |
| **Native C++ Decoders** | `dr_flac`, `dr_wav`, `dr_mp3` (`packages/audio_engine/native/third_party/`) | Unlicense / MIT-0 | Permissive vendored single headers; hardened wrapper checks channel count `1–8`, sample rate `8–768 kHz`, bounded allocation, and passes ASan fuzz tests. |
| **Windows OS Audio / UI** | Windows WASAPI, Media Foundation, `Crypt32.dll` DPAPI, WinRT SMTC, `Shell_NotifyIconW` | Windows SDK `10.0.26100.0` | System-provided DLLs loaded safely under `SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_APPLICATION_DIR \| LOAD_LIBRARY_SEARCH_SYSTEM32)` and `/DEPENDENTLOADFLAG:0x800`. |
| **Flutter & Dart Packages** | `flutter`, `sqlite3`, `ffi`, `crypto`, `path`, `http` (lockfiles committed) | BSD / MIT | Offline dependency resolution verified; no dynamic JS/WebView/eval packages; Material deprecated import hints are info-only framework transitions (`dart analyze` 0 errors, 0 warnings). |
| **Backend Python** | `fastapi==0.163.1`, `uvicorn==0.54.0`, `pydantic==2.14.3`, `PyNaCl==1.5.0` (Argon2id/libsodium), `httpx==0.28.1` | MIT / BSD / Apache-2.0 | Minimum floors pinned in `backend/requirements.txt`; `PyNaCl` added to provide audited `libsodium` Argon2id hashing; `ruff check backend` passes with 0 issues. |
| **CI & Build Pipeline** | `.github/workflows/security.yml`, `scripts/package_windows.ps1` | Repository owned | Runs secret scan, CycloneDX SBOM generation, `ruff`, backend security tests, C++ native security tests, Dart/Flutter test suites, and `dart analyze` before release gates. |

## 2. Supply-Chain Gaps Requiring Connected CI
- Online OSV / `pip-audit` / `govulncheck`-style CVE feed queries and `flutter pub audit` require internet access in CI runners (disabled in local offline sandbox). Enable `pip-audit` and `osv-scanner` inside the GitHub Actions workflow before tagging public releases.
- Native `FFmpeg` / `libsamplerate` remain omitted cleanly in favor of Windows Media Foundation + vendored `dr_libs` to avoid LGPL/GPL dynamic distribution traps and minimize native attack surface.
