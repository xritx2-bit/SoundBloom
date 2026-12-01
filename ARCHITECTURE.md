# SoundBloom Architecture Proposal

## 1. Core Architectural Principle
**Decoupled Audio & UI:** The audio playback pipeline runs in a dedicated native C++20 engine (`soundbloom_audio`) on a high-priority MMCSS (`Pro Audio`) OS thread, independent of the Flutter UI rendering thread. Navigating screens, toggling fullscreen, switching themes, changing lyric presets, or running GPU shaders must never interrupt or restart playback.

## 2. Finalized Native Audio Decision (Phase 1)
- **Language & Build:** C++20 compiled with CMake & MSVC on Windows (and Android NDK + Oboe in Phase 14), exposed to Flutter/Dart via a clean C-ABI (`dart:ffi`).
- **Windows Output:** Direct Windows SDK WASAPI COM (`IMMDeviceEnumerator`, `IMMNotificationClient`, `IAudioClient`, `IAudioRenderClient`) supporting both Shared Mode and Event-Driven Exclusive Mode (`AUDCLNT_SHAREMODE_EXCLUSIVE`).
- **Decoders:** Permissive native decoders (`libFLAC`, `dr_wav`, `dr_mp3`, `libvorbis`, `opusfile`) + LGPL dynamic `FFmpeg` (`libavcodec`/`libavformat`) for ALAC, AAC/M4A, and AIFF.
- **DSP & Analysis:** Custom 64-bit IEEE-754 double-precision biquad cascade (10-band GEQ, Parametric EQ, Crossfeed, Preamp, L/R Balance, Limiter) bypassed completely in Bit-Perfect mode; `libsamplerate` (sinc) used only when hardware lacks native sample-rate support; `KissFFT` running on a read-only PCM tap for non-destructive audio analysis.

## 3. Module Separation
- `packages/app_core`: Shared domain models (`Track`, `Album`, `Artist`, `Playlist`, `AudioFormat`, `SignalPath`, `ProviderCapabilities`), error types, and privacy-safe logging.
- `packages/audio_engine`: C++20 native library + Dart FFI bindings, ring-buffer pipeline, gapless pre-buffering, and sample-accurate playback clock.
- `packages/audio_output`: Platform output adapters (Windows WASAPI Shared/Exclusive, future Android Oboe/Media3).
- `packages/dsp_engine`: 64-bit float DSP pipeline with true bypass for verified Bit-Perfect mode and clipping-safe headroom.
- `packages/playback_clock`: Single authoritative clock driven by hardware audio frames consumed, compensating for output buffer latency.
- `packages/playback_state`: Queue management, shuffle/repeat state, history, and SQLite session persistence.
- `packages/music_providers`: Unified multi-provider abstraction with capability flags (`supportsLossless`, `supportsRawPcm`, `supportsEq`, `supportsOfflineDownload`, `supportsLyrics`) supporting Local Files, OpenSubsonic/Navidrome/Jellyfin, Radio Browser, Jamendo, Audius, MusicBrainz metadata, and future licensed commercial SDKs.
- `packages/music_library`: Asynchronous background folder scanner, tag reader, embedded artwork extractor, and duplicate detector.
- `packages/discovery_engine`: Non-AI search (fuzzy/typo-tolerant), cross-provider deduplication, mixes (Daily Mix, On Repeat, Rediscover), and metadata-based recommendations.
- `packages/design_system`: Reusable theme components (**Soft Light** default, **Liquid Glass**, **Midnight Minimal**, **AMOLED**, adaptive contrast & opaque fallback), Technical SVG icons (`1.5 px` geometric stroke), typography, and motion tokens.
- `packages/immersive_engine`: Synchronized lyrics parser (LRC, Enhanced LRC, TTML, 512 KB XXE-hardened), 5 deterministic typography presets (`Word Flow`, `Ink Fill`, `Soft Focus`, `Poetry`, `Cinematic Focus`, plus `Static`), 5 music-reactive effects (`Pulse Ring`, `Liquid Motion`, `Waveform`, `Silk Flow`, `Ripple`), 3 artwork effects (`Floating Artwork`, `Artwork Diffusion`, `Cinematic Depth`), two Now Playing layouts (`Immersive Artwork`, `Lyrics Focus`), and real-time FFT/onset audio analysis (zero Aurora lighting).
- `packages/theme_studio` & `packages/audio_studio`: Dedicated studio UIs for versioned `.sbtheme` v2 customization/Workshop publishing and consumer 10-band Equalizer (12 presets + collapsed Advanced mode).
- `packages/local_storage`: SQLite schema, migrations, and offline cache.
- `backend/`: Optional FastAPI + PostgreSQL service for account/playlist/theme sync (Phase 11).

## 4. Signal Path Transparency Contract
Every track playback session constructs a live `SignalPath` object from actual hardware/decoder state (never fabricated):
1. **Source:** Codec, bitrate, sample rate, bit depth, channels, lossless/lossy flag.
2. **Decoder:** Output PCM format (e.g., `24-bit / 96 kHz PCM`).
3. **DSP State:** `Bypassed (Bit-Perfect)` or active stage list (`Preamp -4.0 dB -> Parametric EQ -> Limiter`).
4. **Resampler:** `Bypassed (Native Rate)` or `libsamplerate Sinc (X -> Y Hz)`.
5. **Output:** Device name, WASAPI Shared/Exclusive, negotiated hardware format, and Bit-Perfect verification badge (`Verified`, `Requested / Unverified`, `Standard`, `DSP Processed`, `Resampled`).

## 5. Cross-Platform Background Playback & Power Optimization Architecture
Uninterrupted background playback separates the OS audio/media session lifecycle (`BackgroundSessionCoordinator` + `PlatformBackgroundAdapter` in `packages/playback_state`) from GPU-driven Flutter visuals:
1. **Windows 11 Desktop (`apps/desktop/windows/runner/background_bridge.cpp`):**
   - **System Tray (`Shell_NotifyIconW`):** Uses SoundBloom's approved `IDI_APP_ICON` icon in the notification area with track tooltip, click-to-restore, and tray context menu (**Show SoundBloom**, **Play / Pause**, **Next Track**, **Previous Track**, **Exit SoundBloom**).
   - **Minimize & Optional Close-to-Tray:** Configurable `minimizeToTray` and `closeToTray` preferences persisted in SQLite `app_settings`; hiding/minimizing keeps `soundbloom_audio.dll` (`Pro Audio` MMCSS WASAPI thread) running uninterrupted.
   - **Windows System Media Transport Controls (SMTC) & Global Media Keys:** Integrates `ISystemMediaTransportControlsInterop`, `IMusicDisplayProperties2`, album thumbnail streaming (`RandomAccessStreamReference`), timeline seeking, and OS media transport buttons (`Play`, `Pause`, `Next`, `Previous`, `Stop`, `Seek`) plus `WM_APPCOMMAND`.
   - **Clean Shutdown:** `WM_CLOSE` (when `closeToTray == false`) or tray Exit triggers queue/position checkpointing, pauses/closes WASAPI resources (`sb_engine_destroy`), deletes the tray icon, and releases SMTC tokens cleanly.
2. **Android Phase 14 (Mandatory Foreground `MediaSessionService`):**
   - Reference Kotlin/Manifest architecture in [SoundBloomMediaService.kt](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/platforms/android_media3/SoundBloomMediaService.kt) and [AndroidManifest_background_snippet.xml](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/platforms/android_media3/AndroidManifest_background_snippet.xml): `foregroundServiceType="mediaPlayback"`, lockscreen/notification artwork & seeking, Bluetooth/wired/USB DAC `ACTION_AUDIO_BECOMING_NOISY` configurable pause, `AudioFocus` call interruption handling, network drop recovery, and preserved queue/position across screen-off and app switches (respecting Android OS force-stop rules).
3. **iOS Future Phase (`AVAudioSession`):**
   - Reference contract in [SoundBloomAudioSessionHandler.swift](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/platforms/ios_avaudiosession/SoundBloomAudioSessionHandler.swift): `.playback` `AVAudioSession` with `.longFormAudio` routing, `MPNowPlayingInfoCenter`, and `MPRemoteCommandCenter`.
4. **Audio Quality & Render Suspension:**
   - Minimized, hidden-to-tray, or display-off states (`WM_POWERBROADCAST` `GUID_CONSOLE_DISPLAY_STATE` / `AppLifecycleState`) immediately suspend `BackdropFilter` glass shaders, music-reactive effect canvases, FFT audio tap analysis, and lyric animations while keeping the WASAPI engine, active DSP chain or bit-perfect Exclusive path, and `AuthoritativePlaybackClock` running without resampling or downsampling. Restoring visibility resumes visual rendering and exact lyric sync immediately.

