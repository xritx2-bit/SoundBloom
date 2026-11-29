# SoundBloom — Performance Report

**Date:** 2026-11-30  
**Target Platform:** Windows 11 x64 (`soundbloom_desktop.exe` Release build)  
**Toolchain:** Flutter 3.50.1 (`stable`), Dart 3.14.0, MSVC 19.44.35230.0 (`VS 2022 17.14.45`), Windows SDK `10.0.26100.0`

---

## 1. Large Library & Discovery Benchmark (10,000 Tracks)

Executed via `dart test` in `packages/discovery_engine/test/large_library_benchmark_test.dart`:

| Operation | Measured Result | Status |
| :--- | :--- | :--- |
| Batch insert (`10,000` tracks into SQLite) | `156 ms` | Passed |
| Indexed SQLite search (`sqliteSearch`) | `8 ms` | Passed |
| In-memory fuzzy query (`fuzzyMatch`) | `236 ms` | Passed |

---

## 2. Desktop UI Performance & Refresh Controls (Phase 12)

Implemented in `apps/desktop/lib/src/shell_state.dart`, `apps/desktop/lib/src/desktop_shell.dart`, and `apps/desktop/lib/main.dart`:

- **Configurable Refresh / Performance Modes:** `30 FPS`, `60 FPS`, `120 FPS`, and `144 FPS` selector driving animation pacing and resource budget.
- **Accessibility Scaling & Contrast:** Adjustable text scale (`0.85x–1.35x`) and High Contrast mode integrated into the root desktop theme.

---

## 3. Native Audio Engine & Build Artifacts

- **Native DLL (`soundbloom_audio.dll`):** Built with `cmake --build "packages\audio_engine\native\build" --config Release` (zero warnings, zero errors).
- **Windows Release Executable (`soundbloom_desktop.exe`):** Built via `flutter build windows --release` in `63.6s`.
- **Portable Distribution (`dist/SoundBloom-0.1.0-win64-portable.zip`):** `12,549,254` bytes (`SHA-256: EFB7D6E101E2070485AE6D5E49941CDA32D4BA474AF97B601E29B0F6F4C96DA6`), runtime launch verified (`AliveAfter3s=True`).

---

## 4. Open / Deferred Performance Measurements

- Live memory/CPU profiling under sustained 144 FPS Aurora + 192 kHz WASAPI Exclusive playback on target end-user monitors was not separately captured beyond functional launch and benchmark runs.
- Android profiling (Phase 14) is deferred until the Android SDK toolchain is installed.
