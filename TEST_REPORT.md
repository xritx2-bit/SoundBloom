# SoundBloom — Test & Verification Report

**Date:** 2026-11-30  
**Scope:** Windows background playback (`SoundBloomBackgroundBridge`, SMTC, tray/minimize/close-to-tray, GPU render suspension, audio quality preservation), live USB DAC hardware verification (`Headphones (Audiocular Arc)`), Dart/Flutter unit & widget suites, static analysis, Windows Release compilation, and portable archive packaging.

---

## 1. Automated Verification Summary (Latest Run)

| Suite / Check | Target | Measured Result | Classification |
| :--- | :--- | :--- | :--- |
| Native C++20 Runner + SMTC + Tray + `soundbloom_audio.dll` Build | `apps/desktop` (`flutter build windows --release`) | `Built build\windows\x64\runner\Release\soundbloom_desktop.exe` (`49.8s`, `/W4 /WX` clean) | Compiled |
| Audio Engine, USB DAC & Background Continuity Suite | `packages/audio_engine` (`dart test`) | `00:03 +5: All tests passed!` (includes `background_playback_audio_test.dart`, `usb_dac_hardware_test.dart`, `wasapi_integration_test.dart`, `audio_engine_test.dart`) | Hardware-Verified & Tested |
| Background Playback State & Queue Persistence Suite | `packages/playback_state` (`dart test`) | `00:00 +2: All tests passed!` (includes `BackgroundSessionCoordinator` visual suspension, SQLite config persistence, seek checkpointing) | Tested |
| Immersive Engine Suite | `packages/immersive_engine` (`flutter test`) | `00:01 +3: All tests passed!` | Tested |
| Desktop Shell, Accessibility & Background Suspension Suite | `apps/desktop` (`flutter test`) | `00:11 +3: All tests passed!` (real `test-media` scan, Low-Power opaque fallback, immediate `BackdropFilter` + `AuroraAmbientOverlay` suspension & restore on tray hide/show, remote media commands & DSP preservation) | Tested |
| Static Analysis | `dart analyze` across all 15 targets | Exit code `0`, 0 errors, 0 warnings (`25 info` Flutter framework deprecation hints) | Tested |
| Portable Package & Live Windows Launch | `scripts/package_windows.ps1` + exe smoke launch | `dist\SoundBloom-0.1.0-win64-portable.zip` (`SHA-256: 4378F6B17EA39816A03556DE6D37EF0FDD0DEF8014149FD1A7D1784D5188D8B1`), `ReleaseLaunch AliveAfter3s=True HasHwnd=True` | Compiled & Tested |

---

## 2. Background Playback Verification Matrix (Honest Scope Breakdown)

| Scenario | Windows 11 Desktop Status | Android (Phase 14) / iOS (Future) Status |
| :--- | :--- | :--- |
| **Audio continuation when minimized / hidden to tray** | **Verified in code + `background_playback_audio_test.dart`:** Native WASAPI thread & `AuthoritativePlaybackClock` advance smoothly (`posDuringBg > posBefore`) while `isVisualRenderingSuspended == true`; no resampling/downsampling occurred. | Deferred to Phase 14 (`SoundBloomMediaService.kt` prepared). |
| **Audio quality, Exclusive/Bit-Perfect & DSP preservation in background** | **Verified on `Headphones (Audiocular Arc)`:** `44.1 kHz` FLAC (`Verified Bit-Perfect`) and queue advance to `96 kHz` FLAC (`96000 Hz`, `Verified Bit-Perfect`), plus Parametric EQ (`Shared` mode `dspBypassed=false`), stayed identical across foreground/background transitions. | Deferred to Phase 14. |
| **Visual GPU suspension & immediate restore** | **Verified in `desktop_shell_test.dart`:** `hideToTray()` removes `BackdropFilter` and `AuroraAmbientOverlay` on frame 0 (`themeAnimationDuration: Duration.zero`); `showMainWindow()` restores both immediately. | Contract wired in `BackgroundSessionCoordinator`. |
| **Queue & playback position persistence** | **Verified in `playback_state_test.dart` & `background_playback_audio_test.dart`:** Pause, track transitions, seek, and 5s background checkpoints save queue + position to SQLite `playback_session`. | Deferred to Phase 14. |
| **Windows System Tray, Minimize/Close-to-Tray, SMTC & Media Keys** | **Compiled & initialized (`background_bridge.cpp` + `WindowsBackgroundAdapter`):** Win32 `Shell_NotifyIconW`, tray context menu, `WM_CLOSE` close-to-tray, `WM_SIZE` minimize-to-tray, WinRT `ISystemMediaTransportControls` + `IMusicDisplayProperties2`, and `WM_APPCOMMAND` compiled cleanly under MSVC `/W4 /WX` and launched live. Interactive clicking of tray popup menu items and physical keyboard media-key clicks were not driven via GUI automation. | N/A (`SoundBloomMediaService.kt` / `SoundBloomAudioSessionHandler.swift` prepared). |
| **USB DAC / Bluetooth disconnect recovery** | Programmatic endpoint switch `Audiocular Arc -> Speaker (Realtek(R) Audio) -> Audiocular Arc` passed in `usb_dac_hardware_test.dart`; physical cable unplug, incoming phone call audio focus, and Android Doze battery-saver modes require interactive device testing (Phase 14 for Android). | `ACTION_AUDIO_BECOMING_NOISY` & `AudioFocus` implemented in Phase 14 Kotlin blueprint. |
