# SoundBloom — Known Limitations & Scope Boundaries

**Updated:** 2026-11-30  
This document transparently states all remaining technical, hardware, and external limitations observed as of release candidate `0.1.0`.

---

## 1. Windows Release Code Signing (Unsigned Authenticode)
- Current Windows binaries (`apps/desktop/build/windows/x64/runner/Release/SoundBloom.exe`, `dist/SoundBloom-Setup.exe`, and `dist/SoundBloom-Portable.zip`) do **not** include an embedded EV/OV Windows Authenticode digital signature because no trusted commercial code-signing certificate is provisioned on this workstation.
- End users on external Windows PCs may see a Microsoft Defender SmartScreen warning ("Windows protected your PC") until signed via [sign_windows.ps1](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/scripts/sign_windows.ps1).

## 2. Physical Mobile Device Verification Scope
All Android verification on `0.1.0` ran on the `Medium_Phone_API_37.0` emulator (`Android 17`). Emulator verification cannot exercise real RF, analog, or mobile-modem hardware paths. The following checks remain **unverified on physical hardware**:
- Physical Bluetooth A2DP/BLE headset AVRCP transport buttons (`Play`/`Pause`/`Next`/`Prev`) and real Bluetooth disconnect pause.
- Physical wired 3.5 mm / USB-C external DAC hot-plug, native Android USB audio sample-rate routing, and physical cable unplug (`ACTION_AUDIO_BECOMING_NOISY`).
- Real cellular incoming-call audio focus interruption and resume recovery.
- Multi-hour physical device Doze / vendor battery-saver background playback endurance.

## 3. Commercial Streaming Catalogs Requiring Partner Agreements
- Built-in global streaming (`Audius` streaming catalog, `Internet Archive Audio` filtered to items passing `InternetArchiveCatalogProvider.isOpenLicenseDoc` CC/Public Domain/`etree` checks without `access-restricted-item`, `Radio Browser` live broadcast streams where `supportsLiveRadio = true` and `supportsOfflineDownloads = false`), synced lyrics (`LRCLIB`), and `OpenSubsonic` personal servers work without commercial fees or API keys.
- `Audius` tracks omit unverified bitrates (`bitrateKbps == null`) and disable offline downloads (`supportsOfflineDownloads = false`); `Radio Browser` disables on-demand full-track downloads (`supportsFullTrackPlayback = false`).
- `JamendoCatalogProvider` requires a free/commercial developer `JAMENDO_CLIENT_ID` at build time and supports offline downloads for Creative Commons licensed assets.
- **Spotify, Apple Music, Tidal, and Qobuz** are **not** bundled with unlocked catalogs because their terms of service require formal commercial partner agreements, client OAuth keys, and paid user subscriptions.

## 4. iOS Platform Status
- While an iOS audio-session reference bridge exists at [SoundBloomAudioSessionHandler.swift](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/platforms/ios_audio_session/SoundBloomAudioSessionHandler.swift), compiling, signing, and running an `.ipa` requires macOS, Xcode, and an Apple Developer account, which are absent from this Windows workstation.

## 5. Production Backend Infrastructure Not Live Until Deployed
- The FastAPI backend (`backend/main.py`), PostgreSQL migrations (`000`–`003`), Supabase storage adapter, Docker Compose stack, and Caddy config are code-complete and locally tested (`5/5 OK`), but live cloud endpoints (`workshop.soundbloom.app`) do not exist until the operator provisions Supabase + Cloudflare + origin hosting per [DEPLOYMENT_GUIDE.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/DEPLOYMENT_GUIDE.md).
- Distributed multi-worker rate limiting should be backed by Redis if scaling beyond a single API instance.

## 6. Interactive Desktop GUI Tray / Media Key Clicks
- Windows System Tray icon creation, WinRT SMTC transport controls, `WM_APPCOMMAND` handler compilation, background visual suspension (`desktop_shell_test.dart`), and live `SoundBloom.exe` launch/install/uninstall were automated and verified; manual clicking of Win32 tray popup menu items and physical keyboard hardware media keys remain recommended manual QA checks on a target PC.
