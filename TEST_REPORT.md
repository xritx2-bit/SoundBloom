# SoundBloom — Test & Verification Report

**Date:** 2026-11-30  
**Scope:** Dart/Flutter unit & widget tests, native C++20 DLL build, live USB DAC hardware verification (`Headphones (Audiocular Arc)`), static analysis, 10k discovery benchmark, Windows Release build, and portable packaging.

---

## 1. Summary Matrix

| Suite / Check | Target | Measured Result | Classification |
| :--- | :--- | :--- | :--- |
| Native C++20 Engine Build | `packages/audio_engine/native/build` (`Release`) | Exited 0 (0 warnings, 0 errors) | Compiled |
| Audio Engine & USB DAC Hardware Suite | `packages/audio_engine` (`dart test`, includes `usb_dac_hardware_test.dart`) | `00:03 +4: All tests passed!` | Hardware-Verified |
| Discovery Engine & 10k Benchmark | `packages/discovery_engine` (`dart test`, includes `large_library_benchmark_test.dart`) | `00:00 +2: All tests passed!` (`insert=156ms, sqliteSearch=8ms, fuzzyMatch=236ms`) | Tested |
| Core Packages (`app_core`, `design_system`, `local_storage`, `playback_clock`, `playback_state`, `music_library`, `dsp_engine`, `audio_output`, `audio_studio`, `immersive_engine`, `theme_studio`, `music_providers`) | Respective package `test` suites | `app_core` `2/2`, `design_system` `3/3`, `local_storage` `1/1`, `playback_clock` `2/2`, `playback_state` `1/1`, `music_library` `1/1`, `dsp_engine` `2/2`, `audio_output` `1/1`, `audio_studio` `1/1`, `immersive_engine` `3/3`, `theme_studio` `2/2`, `music_providers` `2/2` | Tested |
| Desktop App Widget Suite | `apps/desktop` (`flutter test`) | `00:14 +1: All tests passed!` | Tested |
| Static Analysis | `dart analyze` across 15 targets (`app_core`..`desktop`) | Exit code `0`, 0 errors, 0 warnings (`25 info` framework deprecation hints) | Tested |
| Windows Desktop Release Build | `apps/desktop` (`flutter build windows --release`) | `Built build\windows\x64\runner\Release\soundbloom_desktop.exe` (`63.6s`) | Compiled |
| Windows Portable Package & Runtime Launch | `scripts/package_windows.ps1` + exe launch | `dist\SoundBloom-0.1.0-win64-portable.zip` (`12,549,254` bytes, SHA-256 `EFB7D6E101E2070485AE6D5E49941CDA32D4BA474AF97B601E29B0F6F4C96DA6`), `AliveAfter3s=True` | Tested |
| FastAPI Backend Tests | `backend/test_backend.py` | Not executed (`pytest`/`fastapi` not installed in system Python) | Pending |
| Inno Setup Windows Installer | `scripts/soundbloom_installer.iss` | Script prepared; `iscc.exe` not invoked | Pending |
| Physical Mid-Stream USB Unplug Test | `IMMNotificationClient::OnDeviceRemoved` | Code implemented; programmatic endpoint switching verified (`Audiocular Arc -> Realtek -> Audiocular Arc`); physical cable unplug not triggered in automated run | Pending Physical Check |

---

## 2. USB DAC Hardware Verification Highlights (`Headphones (Audiocular Arc)`)

Detailed logs are recorded in [HARDWARE_VERIFICATION_REPORT.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/docs/HARDWARE_VERIFICATION_REPORT.md).

- **Enumerated Endpoints:**
  - `Headphones (Audiocular Arc)` (`usbDac`): Exclusive rates `[44100, 48000, 88200, 96000, 176400, 192000, 352800, 384000]`, Exclusive bits `[16, 32]`, Shared mix `48000Hz/32-bit`.
  - `Speaker (Realtek(R) Audio)` (`builtIn`): Exclusive rates `[44100, 48000, 88200, 96000, 176400, 192000]`, Exclusive bits `[16, 24]`, Shared mix `48000Hz/32-bit`.
  - `Headphones (SpinBot Ranger HX300)` (`bluetooth`): Exclusive rates `[44100]`, Exclusive bits `[16]`, Shared mix `44100Hz/32-bit`.
- **WASAPI Shared Mode (`Headphones (Audiocular Arc)`):**
  - `44100 / 96000 / 192000 Hz` sources -> `out=48000Hz/32bit | Resampled Playback`
  - `48000 Hz` source -> `out=48000Hz/32bit | Standard Playback`
- **WASAPI Exclusive & Automatic Sample-Rate Switching (`Headphones (Audiocular Arc)`):**
  - `44100 Hz` FLAC 16-bit -> `out=44100Hz/16bit | Verified Bit-Perfect`
  - `48000 Hz` WAV 24-bit -> `out=48000Hz/32bit | Verified Bit-Perfect`
  - `96000 Hz` FLAC 24-bit -> `out=96000Hz/32bit | Verified Bit-Perfect`
  - `192000 Hz` FLAC 24-bit -> `out=192000Hz/32bit | Verified Bit-Perfect`
- **Honest Qualification:** The Audiocular Arc rejects direct `24-bit` `wBitsPerSample` descriptors in Exclusive mode and accepts `16-bit` and `32-bit` integer PCM containers. SoundBloom packs 24-bit samples into `32-bit` zero-padded integer PCM (`24 -> 32-bit`), preserving sample-accurate 24-bit precision in software WASAPI Exclusive output; external electrical/optical bit-capture verification was not performed.
