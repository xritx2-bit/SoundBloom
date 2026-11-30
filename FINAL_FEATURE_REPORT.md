# SoundBloom — Final Feature Report

**Version:** `0.1.0`  
**Platforms Covered:** Windows 11 x64 (`apps/desktop`) & Android (`apps/mobile`, `minSdk 26`+)  
**Date:** 2026-11-30

---

## 1. Consumer Experience & Interface
- **Liquid Glass Design System** ([design_system](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/design_system)): Real backdrop glass surfaces with dynamic opacity, blur radius, specular edge highlight, smooth motion tokens, Low-Power Opaque mode, Reduced Motion mode, High Contrast mode, configurable refresh caps (`30`/`60`/`120`/`144 FPS`), and text scaling (`0.85x–1.35x`).
- **Approved Branding & Iconography:** Official three-petal Lotus/Glass SoundBloom mark (`SoundBloomBrandMark`) rendered across app headers, splash/installer assets, and compact UI surfaces; uniform crisp stroke `TechnicalIcon` glyphs across transport and navigation controls.
- **Desktop Consumer Home (`Home`)** ([desktop_shell.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/desktop/lib/src/desktop_shell.dart)): `Recently Played` horizontal artwork strip, `Made For You` algorithmic mixes, `Trending Music` with instant `Global` / `Hindi` / `Punjabi` / `Tamil` / `Lo-Fi` discovery pills, `Recently Added`, clickable `Favorite Artists` dialogs, clickable `Recommended Albums` cards with play-all dialogs, and `Your Playlists`.
- **Clean Consumer Mobile App** ([main.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/mobile/lib/main.dart)): Five-tab bottom navigation (`Library`, `Search`, `Audio Studio`, `Themes`, `Settings`), dismissible status banner, floating translucent mini-player bar, responsive portrait views, and one-tap fullscreen lyrics/Aurora entry.

## 2. Audio Playback Engine & Hardware Support
- **Windows Native C++20 WASAPI Engine** (`soundbloom_audio.dll`): Built-in decoders (`dr_flac`, `dr_mp3`, `dr_wav`, Windows Media Foundation AAC/ALAC), 64-bit floating-point internal signal chain, WASAPI Shared and Exclusive routing, USB DAC endpoint enumeration & automatic rate negotiation up to `384 kHz`, transparent Signal Path telemetry, soft-knee peak limiter, 10-band Parametric/Graphic EQ, BS2B-style crossfeed, and lock-free PCM tap for spectrum/waveform analysis.
- **Android Media3 Playback** ([SoundBloomMediaService.kt](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/mobile/android/app/src/main/kotlin/app/soundbloom/soundbloom_mobile/SoundBloomMediaService.kt)): Native `MediaSessionService` + `ExoPlayer` foreground playback service supporting FLAC, WAV, ALAC/AAC/M4A, MP3, OGG, Opus, AIFF, HTTPS streaming, Android `Equalizer` + `LoudnessEnhancer`, `AUDIO_BECOMING_NOISY` pause, and `AudioFocus` ducking/pause.

## 3. Global & Local Music Discovery
- **Zero-Key Authorized Streaming Providers** ([providers.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/music_providers/lib/src/providers.dart)):
  - `AudiusCatalogProvider` (full-track independent & regional streaming + trending feeds)
  - `RadioBrowserProvider` (global live radio streams across formats/genres)
  - `InternetArchiveCatalogProvider` (open FLAC/MP3 cultural & archival recordings)
  - `OpenSubsonicProvider` (Navidrome / Subsonic personal lossless servers)
  - `JamendoCatalogProvider` (CC-licensed catalog when `JAMENDO_CLIENT_ID` is configured)
- **Offline Caching & Downloads View:** Track download button caches remote streams safely to local app storage via `SoundBloomHttpHelper` and surfaces downloaded tracks in the desktop `Downloads` tab.
- **Automatic Library Indexing:** Windows scans standard `Music` / `Downloads` directories on startup and watches folders with `Directory.watch` (excluding developer `test-media` / synthetic tone assets); Android automatically scans on-device audio via `MediaStore` upon `READ_MEDIA_AUDIO` grant.

## 4. Animated Lyrics, Visualizers & Aurora
- **Five Distinct Synchronized Lyric Styles** ([lyrics_presets.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/immersive_engine/lib/src/lyrics_presets.dart)): `Kinetic`, `Cinematic`, `Fluid`, `Experimental`, and `Monochrome`.
- **Formats & Lookup:** LRC, Enhanced LRC word-by-word timestamps, TTML, full Unicode + RTL/Hindi script support, sidecar `.lrc`/`.ttml` auto-loading on both desktop and Android MediaStore file paths, and automatic fallback lookup via `LrclibLyricsClient`.
- **Immersive Fullscreen & Multi-Display Awareness:** Animated Aurora edge glow sampled from album artwork palette, spectrum & waveform visualizers, auto-hiding controls, responsive mobile portrait stacking, and background visual suspension (`BackdropFilter` + Aurora paused cleanly when minimized/hidden).

## 5. Theme Studio, Community Workshop & Backend Sync
- **Theme Studio & `.sbtheme` Packages** ([theme_studio_view.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/theme_studio/lib/src/theme_studio_view.dart)): Live editing of glass blur, tint opacity, surface radius, Aurora colors, and lyric/visualizer presets, with hardened `.sbtheme` JSON & ZIP package validation.
- **Online Workshop & Cloud Sync** ([main.py](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/backend/main.py)): Account registration, Argon2id password verification, TOTP MFA, rotating JWT refresh tokens, Workshop theme publishing, search, versioning (`v1`, `v2`, ...), star ratings & reviews, creator profiles, content reporting/quarantine, user profile management, and cross-device favorites & theme cloud sync.
