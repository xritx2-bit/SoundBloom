# SoundBloom Test Report

**Last Run:** 2026-11-30  
**Flutter / Dart:** Flutter `3.50.1` (`stable`), Dart `3.14.0`

## Verified Test Suites

| Package / App | Command | Result | Scope |
|---|---|---|---|
| `packages/app_core` | `dart test` | **Passed (2/2)** | `AudioFormat` Hi-Res detection, `SignalPath` chain formatting |
| `packages/design_system` | `flutter test` | **Passed (3/3)** | `LiquidGlassSurface` blur & low-power opaque fallback, `AnimatedPlayPauseIcon` morph/semantics, `SoundBloomBrandMark` |
| `apps/desktop` | `flutter test` | **Passed (1/1)** | Desktop shell navigation, Settings low-power opaque toggle, `Ctrl+Q`/`Ctrl+L` inspector switching, `F11`/`Escape` fullscreen transitions |
| Static Analysis | `dart analyze` | **0 errors, 0 warnings** | Across `app_core`, `design_system`, `desktop` |

## Pending / Blocked Verification
- **Windows Desktop Native Compilation (`flutter build windows`):** Blocked until Visual Studio 2022 Build Tools (MSVC C++, CMake, Windows 11 SDK) is installed via interactive UAC prompt.
