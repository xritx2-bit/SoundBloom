# Implementation Plan & Roadmap

## Phase 0: Environment Audit & Initial Setup (Current)
- Inspect workspace, hardware, and installed tools.
- Document missing toolchains and missing reference assets.
- Initialize Git repository, directory structure, and foundational docs.

## Phase 1: Reference Analysis & Authorized Architectural Research
- Inspect `https://github.com/aaahu/rea` documentation and architecture.
- Inspect supplied logo and reference videos (once provided).
- Produce `REFERENCE_ANALYSIS.md` and `RESEARCH_REPORT.md` (including global music catalog provider research).

## Phase 2: Brand Assets, Liquid Glass Design System & Technical Icons
- Generate Windows ICO, Android adaptive icons, splash screens, transparent PNGs, and monochrome variants from approved logo.
- Build Flutter `design_system` package (Liquid Glass containers, GPU shaders, low-power opaque fallback, Technical SVG icons).

## Phase 3: Desktop Application Shell & Navigation
- Implement responsive Windows 11 desktop layout (collapsible left nav, main content, optional right panel, persistent bottom player, keyboard shortcuts, system tray).

## Phase 4: Native Audio Engine & Local Music Library
- Implement native decoding (FLAC, ALAC, WAV, AIFF, MP3, AAC, OGG, Opus), SQLite library indexing, background folder scanning, and authoritative playback clock.

## Phase 5: WASAPI, Lossless Playback, USB DAC & Bit-Perfect Validation
- Implement WASAPI Shared & Exclusive modes, hot-plug device switching, disconnect recovery, signal-path reporting, and bit-perfect verification.

## Phase 6: Parametric EQ, IEM Profiles & Audio Studio
- Implement 64-bit float DSP (10-band GEQ, Parametric EQ, crossfeed, preamp, clipping protection, AutoEQ import) and Audio Studio UI.

## Phase 7: Lyrics Synchronization & 5 Typography Presets
- Implement LRC/Enhanced LRC/TTML parser, Unicode/RTL shaping, and Kinetic, Cinematic, Fluid, Experimental, and Monochrome presets.

## Phase 8: Immersive Fullscreen, Aurora Lighting & Visualizers
- Implement borderless fullscreen mode, Aurora GPU fragment shaders, real-time FFT/beat analysis, and selectable visualizers.

## Phase 9: Theme Studio & Customization
- Implement live-preview Theme Studio with validated versioned JSON import/export.

## Phase 10–15: Discovery, Optional Backend, Optimization, Packaging, Android & iOS
- Conventional search/discovery, optional FastAPI/PostgreSQL sync, performance/accessibility audit, Windows installer, Android adaptation, and future iOS support.
