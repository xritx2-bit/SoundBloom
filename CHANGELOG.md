# Changelog

## [0.1.0] — 2026-11-30
### Added
- **Phase 0–1:** Environment audit, reference analysis (`logo.png`, `interface.mp4`, `lyrics.mp4`), REA evaluation, global music provider research, C++20 WASAPI architecture proposal.
- **Phase 2–3:** Brand assets (`soundbloom.ico`, PNGs, adaptive layers, splashes), 31 Technical SVG icons, `design_system` (`LiquidGlassSurface` + opaque fallback), and Windows desktop shell (`apps/desktop`).
- **Phase 4–5:** `local_storage` (SQLite via `winsqlite3.dll`), `music_library` (Isolate folder scanner + binary parsers), `playback_clock`, `playback_state`, `dsp_engine` (64-bit biquads + AutoEQ), `audio_output`, and native C++20 `soundbloom_audio.dll` (WASAPI Shared/Exclusive, USB DAC detection, disconnect fallback, bit-perfect verification).
- **Phase 6–11:** `audio_studio` (10-band GEQ, Parametric EQ, frequency response chart, AutoEQ import), `immersive_engine` (LRC/Enhanced LRC/TTML lyrics, 5 presets, Radix-2 FFT analyzer, Aurora lighting, 9 visualizers, fullscreen mode), `theme_studio` (live customization & `.sbtheme` packages), `music_providers` (Local, OpenSubsonic, Radio Browser, Audius), `discovery_engine` (fuzzy search, deduplication, mixes), and optional FastAPI `backend/` with Community Workshop endpoints.
