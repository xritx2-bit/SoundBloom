# SoundBloom Design System Specification

## 1. Visual Philosophy
SoundBloom delivers a calm, music-first consumer interface built around four integrated themes (**Soft Light** default, **Liquid Glass**, **Midnight Minimal**, and **AMOLED**) and the official SoundBloom lotus/bloom mark ([logo.png](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/references/logo.png)). Aurora ambient edge lighting has been completely removed in favor of restrained surfaces and focal artwork-matched depth.

## 2. Four Built-In Themes & Accessibility
- **Soft Light (Default):** Warm paper canvas (`#F7F6F2`), secondary surface (`#EFEDE7`), crisp white cards (`#FFFFFF`), charcoal ink (`#202124`), muted secondary text (`#5F615C`), sage green accent (`#789A88`), `18 px` rounded corners.
- **Liquid Glass:** Translucent frosted panels (`20 px` blur radius, `14%` surface tint, hairline specular border) over deep atmospheric blues (`#0B111E` / `#111B2E`).
- **Midnight Minimal:** Clean matte charcoal (`#121212` primary, `#181818` secondary, `#222222` cards) with restrained blue accent (`#7CA7D9`).
- **AMOLED:** True `#000000` black canvas paired with `#141417` subtle dark-gray surfaces (`0 px` shadow elevation for crisp OLED power efficiency).
- **Accessible & System Integration:** Automatic contrast verification (`ensureAccessibleContrast`), **Match System Theme (Light / Dark)**, **Low-Power Opaque Fallback**, **Reduced Motion**, **High Contrast Mode**, and font scaling (`0.85x–1.35x`).

## 3. Now Playing Effects & Typography
- **Layouts:** **Immersive Artwork** (centered artwork + track metadata + synchronized visual effect canvas) and **Lyrics Focus** (synchronized typography stage + compact header/controls).
- **Music-Reactive Effects (`AudioAnalysisFrame` PCM/FFT driven):** **Pulse Ring**, **Liquid Motion** (default), **Waveform**, **Silk Flow**, **Ripple**, plus **Off**.
- **Album Artwork Effects:** **Floating Artwork**, **Artwork Diffusion** (default, localized radial artwork palette extraction via `ArtworkColorExtractor`), **Cinematic Depth**, plus **Off**.
- **Synchronized Lyrics Animation Styles:** **Word Flow** (default), **Ink Fill**, **Soft Focus**, **Poetry**, **Cinematic Focus**, plus **Static**.

## 4. Technical Iconography
- Geometric, uniform `1.5 px` stroke width (`packages/design_system/assets/icons/`), rounded caps and joins, zero decorative clutter.
- Animated Play/Pause morph, Shuffle, Repeat (`off` / `queue` / `track`), Heart/Like, Effects, Equalizer, and crisp hardware audio badges.
