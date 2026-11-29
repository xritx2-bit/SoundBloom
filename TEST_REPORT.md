# SoundBloom Test Report

**Last Run:** 2026-11-30  
**Toolchain:** Flutter `3.50.1`, Dart `3.14.0`, MSVC `19.44.35230.0`, Windows SDK `10.0.26100.0`

## Verified Automated & Hardware Suites

| Package / Target | Command | Result | Scope |
|---|---|---|---|
| `packages/audio_engine/native` | `cmake --build ... --config Release` | **Compiled** | Built `soundbloom_audio.dll` (`236,032` bytes) |
| `packages/app_core` | `dart test` | **Passed (2/2)** | `AudioFormat` Hi-Res detection, `SignalPath` chain formatting |
| `packages/design_system` | `flutter test` | **Passed (3/3)** | `LiquidGlassSurface` blur & opaque fallback, `AnimatedPlayPauseIcon`, `SoundBloomBrandMark` |
| `packages/local_storage` | `dart test` | **Passed (1/1)** | SQLite schema v1 (`winsqlite3.dll`), tracks, playlists, session, device preferences |
| `packages/playback_clock` | `dart test` | **Passed (2/2)** | Latency-compensated hardware clock & gapless transitions |
| `packages/playback_state` | `dart test` | **Passed (1/1)** | Queue management, play next, SQLite session restore |
| `packages/music_library` | `dart test` | **Passed (1/1)** | Background Isolate scanning & binary metadata parsing on `test-media/` |
| `packages/dsp_engine` | `dart test` | **Passed (2/2)** | 64-bit biquad sine gain & frequency response, AutoEQ `.txt` parser, bypass |
| `packages/audio_output` | `dart test` | **Passed (1/1)** | `BitPerfectVerifier` gating |
| `packages/audio_engine` | `dart test` | **Passed (3/3)** | FFI structs + **Real WASAPI playback** across `test_44k_16bit.flac`, `test_96k_24bit.flac`, `test_48k_24bit.wav`, `test_320k.mp3`, `test_alac.m4a`, PCM tap, seeking, DSP toggle/bypass, and Exclusive fallback on `Speaker (Realtek(R) Audio)` |
| `packages/audio_studio` | `flutter test` | **Passed (1/1)** | Frequency response chart, Bit-Perfect warning, AutoEQ import |
| `packages/immersive_engine` | `flutter test` | **Passed (3/3)** | Enhanced LRC/TTML/Hindi/RTL parsing, Radix-2 FFT bass energy, all 5 lyric presets |
| `packages/theme_studio` | `flutter test` | **Passed (2/2)** | `.sbtheme` JSON export/validation, live UI state |
| `packages/music_providers` | `dart test` | **Passed (2/2)** | Quality tier negotiation & OpenSubsonic raw FLAC URI signing |
| `packages/discovery_engine` | `dart test` | **Passed (1/1)** | Typo-tolerant fuzzy search, lossless deduplication, Daily Mix/On Repeat/Rediscover |
| `apps/desktop` | `flutter test` | **Passed (1/1)** | End-to-end UI: `test-media/` scan, Audio Studio, Theme Studio, Settings, shortcuts, Fullscreen |
| `apps/desktop` (Native) | `flutter build windows --release` | **Compiled & Launched** | `soundbloom_desktop.exe` + `soundbloom_audio.dll` built in `76.1s` & stayed alive after launch |
| Static Analysis | `dart analyze` | **0 errors, 0 warnings** | Across all 14 packages and `apps/desktop` |

## Pending Hardware / Optional Verification
- **Physical External USB DAC:** Hardware hot-plug disconnect recovery & 192 kHz WASAPI Exclusive output require a physical USB DAC connected during testing.
- **Optional FastAPI Backend (`backend/test_backend.py`):** Pending verification if `fastapi`/`httpx`/`pytest` are installed in a Python venv.
