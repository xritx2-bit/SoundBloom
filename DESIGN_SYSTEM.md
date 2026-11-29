# SoundBloom Design System Specification

## 1. Visual Philosophy
SoundBloom pairs Spotify-grade clarity with an original **Liquid Glass** aesthetic inspired by [references/interface.mp4](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/references/interface.mp4), [references/lyrics.mp4](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/references/lyrics.mp4), and the approved three-petal glass bloom logo ([references/logo.png](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/references/logo.png)).

## 2. Color & Appearance Tokens
- **Brand Ice-Blue:** `#38BDF8`
- **Brand Violet:** `#8B5CF6`
- **Deep Midnight Canvas (Dark):** `#070B14` → `#0B1526` atmospheric gradient
- **Pure Frost Canvas (Light):** `#EEF4FB` → `#E2ECF7` atmospheric gradient
- **Glass Surface (Dark):** `rgba(255, 255, 255, 0.08–0.14)` fill + `rgba(255, 255, 255, 0.16)` top specular rim
- **Glass Surface (Light):** `rgba(255, 255, 255, 0.56–0.72)` fill + `rgba(255, 255, 255, 0.85)` rim
- **Dynamic Artwork Accent:** Smoothly interpolated primary & secondary palette extracted from current track artwork.
- **Low-Power / Opaque Fallback:** Disables `BackdropFilter`/fragment blur and renders solid high-contrast surfaces (`#101726` dark, `#F8FAFC` light) with `1 px` hairline borders.

## 3. Glass Geometry & Motion Tokens
- **Panel Corner Radius:** `20 px` default (configurable `18–28 px` in Theme Studio)
- **Pill Radius:** `999 px` (search bar, chips, active nav pill, floating fullscreen controls)
- **Background Blur:** `24 px` default (configurable `20–40 px`)
- **Motion Durations:**
  - Hover lift (`-4 px` Y translation): `150 ms` ease-out
  - Play/Pause icon morph: `220 ms`
  - Page transition: `300 ms`
  - Glass panel expansion: `400 ms`
  - Artwork crossfade: `600 ms`
  - Immersive fullscreen transition: `700 ms`
  - Aurora ambient cycle: `10 s` (configurable `8–15 s`)
- **Reduced Motion:** Collapses transitions to short `100 ms` opacity crossfades and switches Aurora to static ambient gradient.

## 4. Technical Iconography
- Geometric, uniform `1.5 px` stroke width, rounded stroke caps & joins, zero decorative clutter.
- Animated interactive states for Play/Pause morph, Shuffle, Repeat (`off` / `queue` / `track`), Heart/Like pulse, and crisp DAC / Bit-Perfect status badges.
