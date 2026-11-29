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
- `packages/design_system`: Reusable Liquid Glass components (adaptive blur/tint with opaque fallback), Technical SVG icons (`1.5 px` geometric stroke), typography, and motion tokens derived from [REFERENCE_ANALYSIS.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/REFERENCE_ANALYSIS.md).
- `packages/immersive_engine`: Synchronized lyrics parser (LRC, Enhanced LRC, TTML), 5 deterministic typography presets (`Kinetic`, `Cinematic`, `Fluid`, `Experimental`, `Monochrome`), Aurora GPU fragment shaders (corner + full-edge + second-monitor mode), real-time FFT/onset audio analysis, and visualizers.
- `packages/theme_studio` & `packages/audio_studio`: Dedicated studio UIs for versioned JSON theme import/export and AutoEQ/IEM profile management.
- `packages/local_storage`: SQLite schema, migrations, and offline cache.
- `backend/`: Optional FastAPI + PostgreSQL service for account/playlist/theme sync (Phase 11).

## 4. Signal Path Transparency Contract
Every track playback session constructs a live `SignalPath` object from actual hardware/decoder state (never fabricated):
1. **Source:** Codec, bitrate, sample rate, bit depth, channels, lossless/lossy flag.
2. **Decoder:** Output PCM format (e.g., `24-bit / 96 kHz PCM`).
3. **DSP State:** `Bypassed (Bit-Perfect)` or active stage list (`Preamp -4.0 dB -> Parametric EQ -> Limiter`).
4. **Resampler:** `Bypassed (Native Rate)` or `libsamplerate Sinc (X -> Y Hz)`.
5. **Output:** Device name, WASAPI Shared/Exclusive, negotiated hardware format, and Bit-Perfect verification badge (`Verified`, `Requested / Unverified`, `Standard`, `DSP Processed`, `Resampled`).
