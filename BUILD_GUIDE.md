# SoundBloom Build Guide (Windows 11)

## Prerequisites
- **Flutter SDK 3.50.1+** (`stable`) and **Dart 3.14.0+** in `PATH`
- **Visual Studio 2022 Build Tools** with *Desktop development with C++* (MSVC v143, CMake, Windows 11 SDK)
- Built-in Windows `winsqlite3.dll` (included in Windows 11 `System32`)

## Build Native Audio Engine (`soundbloom_audio.dll`)
```powershell
cmake -S packages/audio_engine/native -B packages/audio_engine/native/build -G "Visual Studio 17 2022" -A x64
cmake --build packages/audio_engine/native/build --config Release
```

## Build Windows Desktop Application
```powershell
cd apps/desktop
flutter pub get
flutter build windows --release
```
Output bundle: `apps/desktop/build/windows/x64/runner/Release/soundbloom_desktop.exe` (with `soundbloom_audio.dll` bundled alongside).

## Run All Tests
- Dart packages (`app_core`, `local_storage`, `playback_clock`, `playback_state`, `music_library`, `dsp_engine`, `audio_output`, `audio_engine`, `music_providers`, `discovery_engine`): `dart test`
- Flutter packages/app (`design_system`, `audio_studio`, `immersive_engine`, `theme_studio`, `apps/desktop`): `flutter test`
