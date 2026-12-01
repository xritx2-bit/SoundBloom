# SoundBloom — Final Feature Report

**Version:** `0.1.0`  
**Platforms Covered:** Windows 11 x64 (`apps/desktop`) & Android (`apps/mobile`, `minSdk 26`+)  
**Date:** 2026-12-02

---

## 1. Consumer Experience, Themes & Interface
- **Four Complete Application Themes** ([design_system](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/design_system), [sb_theme.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/theme_studio/lib/src/sb_theme.dart)): **Soft Light** (default `#F7F6F2`), **Liquid Glass** (frosted translucent surfaces with `BackdropFilter`), **Midnight Minimal** (`#121212`), and **AMOLED** (`#000000`), plus **Match System Theme (Light / Dark)**, **Low-Power Opaque Fallback**, **Reduced Motion**, **High Contrast Mode**, refresh caps (`30`–`144 FPS`), and text scaling. All Aurora lighting has been removed.
- **Approved Branding & Iconography:** Official three-petal Lotus/Glass SoundBloom mark (`SoundBloomBrandMark`) and crisp geometric `TechnicalIcon` stroke icons across desktop and Android.
- **Desktop Consumer Shell** ([desktop_shell.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/desktop/lib/src/desktop_shell.dart), [right_inspector_panel.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/desktop/lib/src/right_inspector_panel.dart)): Clean Home (`Recently Played`, `Made For You`, `Trending Music`, `Recently Added`, `Favorite Artists`, `Recommended Albums`, `Your Playlists`), global Search, Library, Playlists, Downloads, History, **Equalizer**, **Theme Studio**, Settings, and clean consumer Now Playing / Lyrics inspector.
- **Mobile Consumer App** ([main.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/mobile/lib/main.dart)): Five-tab bottom navigation (`Library`, `Search`, `Equalizer`, `Themes`, `Settings`), dismissible status banner, floating mini-player bar, Appearance & Visual Effects settings, and persistent SQLite preferences.

## 2. Audio Playback, Equalizer & Hardware Support
- **Simplified Consumer Equalizer** ([audio_studio_view.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_studio/lib/src/audio_studio_view.dart), [presets.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_studio/lib/src/presets.dart)): 12 consumer presets (`Flat`, `Bass Boost`, `Deep Bass`, `Treble Boost`, `Vocal`, `Pop`, `Rock`, `Hip-Hop`, `Electronic`, `Classical`, `Jazz`, `Custom`), automatic `Custom` preset switch on slider edits, and collapsed `Advanced equalizer` section (parametric mode & AutoEQ import).
- **Windows Native C++20 WASAPI Engine** (`soundbloom_audio.dll`): Decodes FLAC, MP3, WAV, AAC/ALAC via `dr_flac`/`dr_mp3`/`dr_wav` and Windows Media Foundation, runs 64-bit internal DSP, lock-free PCM tap for music-reactive effects, WASAPI Shared/Exclusive routing, and hardware-verified bit-perfect output up to `192 kHz+`.
- **Android Media3 Playback** ([SoundBloomMediaService.kt](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/apps/mobile/android/app/src/main/kotlin/app/soundbloom/soundbloom_mobile/SoundBloomMediaService.kt)): Foreground `MediaSessionService` + `ExoPlayer` playback, Android `Equalizer` + `LoudnessEnhancer`, `AUDIO_BECOMING_NOISY` disconnect pause, lock-screen controls, and SAF native file picker support.

## 3. Global & Local Music Discovery
- **Zero-Key Authorized Streaming Providers** ([providers.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/music_providers/lib/src/providers.dart)): `AudiusCatalogProvider`, `RadioBrowserProvider`, `InternetArchiveCatalogProvider`, `OpenSubsonicProvider`, and optional `JamendoCatalogProvider` (`JAMENDO_CLIENT_ID`), with SSRF validation and offline download caching (`Downloads`).
- **Automatic Library Indexing:** Windows scans `Music` / `Downloads` folders and watches with `Directory.watch` (`excludeDevTestMedia`); Android scans device audio via `MediaStore`.

## 4. Now Playing Layouts, Visual Effects & Lyrics
- **Two Selectable Layouts** ([immersive_fullscreen_view.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/immersive_engine/lib/src/immersive_fullscreen_view.dart)): **Immersive Artwork** (default) and **Lyrics Focus**.
- **Five Music-Reactive Effects & Three Artwork Effects** ([visual_effects.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/immersive_engine/lib/src/visual_effects.dart)): `Pulse Ring`, `Liquid Motion` (default), `Waveform`, `Silk Flow`, `Ripple` (+ `Off`), paired with `Floating Artwork`, `Artwork Diffusion` (default), and `Cinematic Depth` (+ `Off`), driven by genuine `AudioAnalysisFrame` data.
- **Five Synchronized Lyric Styles** ([lyrics_presets.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/immersive_engine/lib/src/lyrics_presets.dart)): `Word Flow` (default), `Ink Fill`, `Soft Focus`, `Poetry`, `Cinematic Focus` (+ `Static`).
- **Automatic & Manual Lyrics Management:** Online LRCLIB lookup with `Retry` fallback, embedded audio tag extraction (`ID3v2 USLT`, `Vorbis LYRICS`, `MP4 ©lyr`), sidecar `.lrc`/`.ttml`/`.txt` loading, and full local management (`Add Lyrics`, `Find Lyrics Online`, `Edit Lyrics`, `Replace Lyrics`, `Adjust Timing`, `Remove Lyrics`) persisted by track ID in SQLite (`schema v3`).

## 5. Theme Studio, `.sbtheme` v2 & Online Workshop
- **Complete Theme Studio** ([theme_studio_view.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/theme_studio/lib/src/theme_studio_view.dart)): Non-destructive draft preview, Undo/Redo, Basic + collapsed Advanced controls (only showing parameters applicable to the chosen effect/style), 5-tab `Sample Preview`, `.sbtheme` schema v2 import/export (with v1/Aurora safe migration), Workshop browse/search/filter/sort, favorites, creator follows, ratings, and moderation reporting (`100%` free with zero paywalls).
