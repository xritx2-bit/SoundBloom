# SoundBloom Test Report

**Last Run:** 2026-11-30  
**Flutter / Dart:** Flutter `3.50.1` (`stable`), Dart `3.14.0`

## Verified Automated Suites

| Package / App | Command | Result | Scope |
|---|---|---|---|
| `packages/app_core` | `dart test` | **Passed (2/2)** | `AudioFormat` Hi-Res detection, `SignalPath` formatting |
| `packages/design_system` | `flutter test` | **Passed (3/3)** | `LiquidGlassSurface` blur & opaque fallback, `AnimatedPlayPauseIcon` morph, `SoundBloomBrandMark` |
| `packages/local_storage` | `dart test` | **Passed (1/1)** | SQLite schema migration v1 via `winsqlite3.dll`, tracks, playlists, session, device preferences |
| `packages/playback_clock` | `dart test` | **Passed (2/2)** | Latency-compensated hardware clock & gapless transitions |
| `packages/playback_state` | `dart test` | **Passed (1/1)** | Queue management, play next, SQLite session restore |
| `packages/music_library` | `dart test` | **Passed (1/1)** | Background Isolate scanning & binary metadata parsing across real synthetic FLAC/WAV/MP3/ALAC files in `test-media/` |
| `packages/dsp_engine` | `dart test` | **Passed (2/2)** | 64-bit biquad time-domain gain & frequency response, AutoEQ `.txt` parser, bypass mode |
| `packages/audio_output` | `dart test` | **Passed (1/1)** | `BitPerfectVerifier` strict Shared/Exclusive/DSP gating |
| `packages/audio_engine` | `dart test` | **Passed (2/2)** | `dart:ffi` C-ABI struct layouts, honest unbuilt-DLL handling |
| `apps/desktop` | `flutter test` | **Passed (1/1)** | Desktop shell navigation, live `test-media/` scan in Library, Settings low-power/WASAPI toggles, `Ctrl+Q`/`Ctrl+L`/`F11`/`Escape` |
| Static Analysis | `dart analyze` | **0 errors, 0 warnings** | Across all 9 packages and `apps/desktop` |

## Pending / Blocked Hardware & Native Build Verification
- **Native Compilation (`soundbloom_audio.dll` + `flutter build windows`):** Blocked on Visual Studio 2022 Build Tools UAC installation.
- **Hardware Audio Playback Verification:** Real WASAPI Shared/Exclusive playback, USB DAC device switching, disconnect recovery, and bit-perfect verification are **not yet hardware-verified** and will be tested immediately after native Windows compilation succeeds.
