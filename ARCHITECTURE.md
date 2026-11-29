# SoundBloom Architecture Proposal

## 1. Core Architectural Principle
**Decoupled Audio & UI:** The audio playback pipeline runs in a dedicated native thread/isolate independent of the Flutter UI rendering thread. Navigating screens, toggling fullscreen, switching themes, changing lyric presets, or running GPU shaders must never interrupt or restart playback.

## 2. Module Separation
- `packages/app_core`: Shared domain models (Track, Album, Artist, Playlist, AudioFormat, SignalPath), error types, and logging.
- `packages/audio_engine`: Native FFI-backed audio decoder, ring-buffer pipeline, gapless pre-buffering, and sample-accurate playback clock.
- `packages/audio_output`: Platform output adapters (Windows WASAPI Shared/Exclusive, Android Media3/Oboe/AAudio).
- `packages/dsp_engine`: 64-bit float DSP pipeline (Preamp, 10-band Graphic EQ, Parametric EQ with Peak/Low-Shelf/High-Shelf, Crossfeed, ReplayGain, L/R Balance, Hard/Soft Limiter) with true bypass for Bit-Perfect mode.
- `packages/playback_clock`: Single authoritative clock driven by hardware audio buffer frames consumed, compensating for output latency.
- `packages/playback_state`: Queue management, shuffle/repeat state, history, and session persistence.
- `packages/music_providers`: Unified provider interface with capability flags (search, lossless, raw PCM access, lyrics, offline).
- `packages/music_library`: Asynchronous background folder scanner, tag reader, embedded artwork extractor, and duplicate detector.
- `packages/discovery_engine`: Non-AI search (fuzzy/typo-tolerant), mixes (Daily Mix, On Repeat, Rediscover), and metadata-based recommendations.
- `packages/design_system`: Reusable Liquid Glass components (adaptive blur/tint with opaque fallback), Technical SVG icons, typography, and motion tokens.
- `packages/immersive_engine`: Synchronized lyrics parser (LRC, Enhanced LRC, TTML), 5 typography presets (Kinetic, Cinematic, Fluid, Experimental, Monochrome), Aurora GPU fragment shaders, real-time FFT/onset audio analysis (read-only tap on PCM), and visualizers.
- `packages/theme_studio` & `packages/audio_studio`: Dedicated studio UIs for theme JSON import/export and AutoEQ/IEM profile management.
- `packages/local_storage`: SQLite schema, migrations, and offline cache.
- `backend/`: Optional FastAPI + PostgreSQL service for account/playlist/theme sync (Phase 11).
