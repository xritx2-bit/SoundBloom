# Environment Audit & Reference Availability Report

**Date:** 2026-11-30  
**Workspace:** `c:\Users\xritx\OneDrive\Desktop\SoundBloom`

## 1. Hardware & OS (Observed)
- **OS:** Microsoft Windows NT 10.0.26300.0 (Windows 11, AMD64)
- **CPU Logical Cores:** 12 (Target spec: Intel Core i5-13420H)
- **GPU:** NVIDIA GeForce RTX 4050 Laptop GPU, 6141 MiB VRAM, Driver `621.24`
- **Storage (C:):** 475.5 GB total, 61.8 GB free
- **Note:** CIM/WMI queries (`Get-CimInstance`) were restricted in the execution environment, so exact RAM size and display refresh rate were not directly queried via WMI (target spec: 16 GB RAM, 144 Hz display).

## 2. Installed Development Tools

| Tool | Status | Version / Path |
|---|---|---|
| Git | Installed | `git version 2.44.0.windows.1` |
| Python | Installed | `Python 3.12.10` (`pip 26.3`) |
| Node.js | Installed | `v24.19.0` (`npm.cmd 11.17.0`; `npm.ps1` blocked by ExecutionPolicy) |
| Java (JDK) | Installed | `OpenJDK 17.0.20.1` |
| FFmpeg | Installed | `ffmpeg 9.0.1-essentials_build` |
| VS Code | Installed | `code.cmd` |
| Winget | Installed | `winget.exe` |
| **Flutter SDK** | **Missing** | Required for UI & cross-platform app |
| **Dart SDK** | **Missing** | Bundled with Flutter SDK |
| **Visual Studio / MSVC / Windows SDK** | **Missing** | Required for Flutter Windows desktop & native WASAPI C++ |
| **CMake / Ninja** | **Missing** | Required for Windows native builds |
| **Rust / Cargo** | **Missing** | Optional (if using Rust for native audio engine) |
| **Android SDK / `adb`** | **Missing** | Required for Phase 14 (Android) |
| **JADX** | **Missing** | Optional for Phase 1 authorized APK analysis |

## 3. Reference Availability Report
Upon inspecting `c:\Users\xritx\OneDrive\Desktop\SoundBloom`, the workspace was **completely empty**. The following supplied references are currently **missing** and must be provided by the user before Phase 1/2 asset work:
1. **Approved Logo:** Three-petal Liquid Glass bloom logo.
2. **Interface Reference Video:** Visual reference for Liquid Glass UI & navigation.
3. **Lyrics Animation Reference Video:** Visual reference for synchronized lyric styles.

## 4. Technical Risks & Limitations
- **Free Disk Space (61.8 GB):** Installing Visual Studio C++ Build Tools + Windows SDK (~8–12 GB), Flutter SDK (~3 GB), Android SDK + Emulator (~15–20 GB), and build caches will consume ~30–35 GB. Careful disk management is required.
- **OneDrive Path:** The workspace is under `OneDrive\Desktop\SoundBloom`. OneDrive file syncing can cause file-locking issues (`EPERM`/CMake/Gradle locks) during heavy native builds. Consider excluding `build/` or moving the repo if sync locks occur.
- **Bit-Perfect & Refresh Rate Assumptions:** Not all user devices support 144 Hz rendering or exclusive WASAPI bit-perfect output; fallback paths (opaque low-power UI, 60 Hz/30 Hz modes, WASAPI Shared fallback) are mandatory.
