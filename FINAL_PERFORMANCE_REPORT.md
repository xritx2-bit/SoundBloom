# SoundBloom — Final Performance Report

**Date:** 2026-12-02  
**Toolchain:** Flutter `3.50.1` (`stable`), Dart `3.14.0`, MSVC `19.44.35230.0`, Windows SDK `10.0.26100.0`, Gradle AGP Release, Android Emulator `Medium_Phone_API_37.0`

---

## 1. Large Library Indexing & Discovery Benchmark (`10,000` Tracks)
Measured in `packages/discovery_engine/test/large_library_benchmark_test.dart` (`dart test -j 1` after final edits):

| Benchmark Operation | Measured Timing | Status |
| :--- | :--- | :--- |
| Batch SQLite track upsert (`10,000` tracks) | `138 ms` | **Passed** |
| Indexed SQLite query (`sqliteSearch`) | `8 ms` | **Passed** |
| In-memory typo-tolerant fuzzy search (`fuzzyMatch`) | `187 ms` | **Passed** |

---

## 2. Audio Engine & UI Responsiveness
- **Windows Native WASAPI Path:** Lock-free audio rendering thread isolated from Flutter UI frame scheduling; bit-perfect playback verified up to `192 kHz / 32-bit` on `Headphones (Audiocular Arc)` USB DAC (`packages/audio_engine`: `5/5` pass).
- **Background GPU Resource Suspension:** `BackgroundSessionCoordinator` detaches heavy `BackdropFilter` glass passes and `SoundBloomVisualEffectCanvas` frame loops immediately when SoundBloom is minimized or hidden to the Windows tray, while audio playback continues uninterrupted (`apps/desktop`: `3/3` pass); mobile Theme Studio live sample canvas mounts only while active on tab `Themes`.
- **Refresh Rate & Accessibility Controls:** User-configurable UI frame caps (`30`, `60`, `120`, `144 FPS`), Reduced Motion, Low-Power Opaque fallback, High Contrast, and `0.85x–1.35x` text scaling.

---

## 3. Release Artifact Footprints & Android Memory Telemetry

| Artifact / Platform Metric | Measured Size / Footprint |
| :--- | :--- |
| `apps/desktop/build/windows/x64/runner/Release/SoundBloom.exe` | `189,952` bytes (`~186 KB`) |
| `apps/desktop/build/windows/x64/runner/Release/soundbloom_audio.dll` | `253,440` bytes (`~248 KB`) |
| `dist/SoundBloom-Portable.zip` | `13,425,872` bytes (`~12.8 MB`) |
| `dist/SoundBloom-Setup.exe` | `11,371,806` bytes (`~10.8 MB`) |
| `dist/android/SoundBloom.apk` (`flutter build apk --release`) | `61,188,884` bytes (`58.4 MB`, `104.6s`) |
| `dist/android/SoundBloom.aab` (`flutter build appbundle --release`) | `59,124,457` bytes (`56.4 MB`, `14.9s`) |
| Android Runtime Memory (`Medium_Phone_API_37.0`, `dumpsys meminfo`) | `TOTAL PSS: 110,557 KB`, `TOTAL RSS: 246,796 KB`, `0 KB` swap (measured during active screen-lock playback session) |

---

## 4. Open Profiling Scope
- Sustained multi-hour CPU/power draw traces at `144 FPS` visual effects + `192 kHz` WASAPI Exclusive and physical mobile thermal/Doze telemetry on real handset hardware were not separately profiled beyond functional, benchmark, and Android emulator memory captures.
