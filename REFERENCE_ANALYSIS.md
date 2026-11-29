# SoundBloom Reference Analysis

**Date:** 2026-11-30  
**Analyzed Files:**
- [references/logo.png](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/references/logo.png)
- [references/interface.mp4](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/references/interface.mp4) (`720x1280`, `30 fps`, `5.76s`)
- [references/lyrics.mp4](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/references/lyrics.mp4) (`720x1280`, `30 fps`, `17.99s`)

---

## 1. Approved Brand Logo (`references/logo.png`)

### Visual & Material Anatomy
- **Geometry:** Three-petal symmetric bloom composed of a tall, pointed vertical center petal flanked by two lower, outward-sweeping side petals that overlap cleanly at the base.
- **Material & Shading:** Translucent Liquid Glass petals with crisp specular bevel highlights along the upper-left rims and inner overlapping edges, creating a bright ice-blue/white refractive core at the base convergence.
- **Color Palette:**
  - **Left Petal:** Ice-blue / cyan (`#38BDF8` → `#0EA5E9`) transitioning into deep sapphire-cobalt (`#1E3A8A`).
  - **Center Petal:** Deep midnight indigo (`#1E1B4B`) with soft violet-periwinkle upper-right rim (`#818CF8` / `#A78BFA`).
  - **Right Petal:** Lavender-violet (`#A855F7` / `#C084FC`) transitioning into deep royal purple (`#3B0764`).
- **Design Constraints Derived:**
  - Must remain recognizable at small taskbar/tray sizes (`16x16`, `24x24`, `32x32`) by preserving the three-petal silhouette and inner overlap arcs.
  - Provide a clean vector/SVG monochrome variant (outline + overlapping petal arcs) alongside full-color transparent PNGs, Windows `.ico`, Android adaptive icons (foreground + deep-navy/translucent backdrop), and splash assets.
  - No excessive outer neon bloom; reflections stay crisp along glass edges.

---

## 2. Interface Reference (`references/interface.mp4`)

### Layout & Spatial Hierarchy
- **Atmospheric Backdrop:** Full-window deep ocean-blue/teal blurred gradient canvas behind floating translucent panels.
- **Detached Frosted Left Sidebar:** Floating vertical glass container (`~180–220 px` wide, `~20 px` corner radius, subtle `1 px` translucent border) separated from the main canvas by outer padding rather than hard edge-to-edge dividers.
  - Organized into clear uppercase muted section headers (e.g., `LIBRARY`, `DISCOVER`, `PLAYLISTS`, `SYSTEM`).
  - Active navigation item uses a luminous frosted pill highlight with crisp white text and icon; secondary items use muted translucent white (`~70%` opacity).
- **Top Floating Utility Bar:** Pill-shaped translucent search input (with keyboard shortcut badge such as `Ctrl+F`), theme/palette quick-toggle button, and compact user/status controls.
- **Main Content Glass Surfaces:**
  - Large rounded glass cards (`rounded-2xl`, `~18–24 px` corner radius) with soft ambient drop shadows and subtle top-edge specular highlight.
  - Responsive multi-column card grids (e.g., 4-column media/album cards with rounded artwork thumbnails, crisp metadata, and compact pill action buttons).
  - Hover micro-interaction visible in the reference code (`whileHover={{ y: -5 }}`): gentle upward lift (`~4–5 px`, `150 ms` ease-out) with slight glass highlight increase.

### Icons & Typography
- **Iconography:** Thin-stroke geometric icons (`1.5–1.75 px` uniform stroke width, rounded caps/joins, Lucide-style clarity) paired with compact circular icon containers.
- **Typography:** Clean modern sans-serif with strong weight contrast (`SemiBold`/`Bold` titles, `Regular` metadata, tabular figures for durations, sample rates, and stats).

---

## 3. Lyrics & Fullscreen Ambient Reference (`references/lyrics.mp4`)

### Immersive Fullscreen Composition
- **Full-Bleed Artwork Canvas:** Album artwork fills the screen with smooth warm/mood-matched color grading and soft vignette so foreground lyrics retain high contrast.
- **Aurora Edge & Corner Ambient Lighting:**
  - Continuous luminous border/corner glow (`00:00–00:17`) sampled directly from the active track's album artwork palette (warm amber/gold in the reference clip).
  - Frame-edge lighting stays smooth and atmospheric without harsh strobing.
- **Second-Monitor Mode (`00:13–00:17`):**
  - Visible in the reference recording: a secondary display mirrors/extends the synchronized lyrics view with matching ambient border lighting while the primary monitor shows full artwork + controls + lyrics.
- **Floating Bottom Control Pill & Contextual Glass Menu (`00:01–00:02`):**
  - Compact horizontal translucent pill bar anchored at bottom center with transport controls (Prev, Play/Pause, Next), mode toggles (Shuffle, Repeat, Lyrics, Queue, Settings), and overflow menu (`...`).
  - Clicking settings/overflow opens a frosted dark-glass contextual popover (`00:02`) with crisp white items, section dividers, and active checkmarks for switching lyric presets, display layouts, and audio/visual options without interrupting playback.

### Animated Lyrics Behavior
- **Word-Level Timing & Kinetic Emphasis (`00:03–00:17`):**
  - Active words scale up smoothly with heavier font weight and crisp `#FFFFFF` luminance while upcoming/trailing words remain dimmer and slightly smaller or softly blurred.
  - Multi-line vertical flow keeps the active phrase centered/anchored cleanly as lines advance smoothly (`Fluid` & `Kinetic` inspiration).
  - Deterministic timestamp-driven progression ensures seeking or replaying preserves exact word emphasis.

---

## 4. Design Tokens Mapped to SoundBloom

| Token Category | Reference Observation | SoundBloom Target |
|---|---|---|
| Corner Radius | `rounded-2xl` cards, pill controls | `18–26 px` panels; `999 px` pills |
| Glass Blur | Soft atmospheric background diffusion | `20–36 px` blur (GPU shader / BackdropFilter, with opaque fallback) |
| Glass Tint & Border | Dark-frosted nav (`8–18%` tint) + `1 px` rim | `rgba(255,255,255, 0.08–0.16)` dark mode + `1 px` top/outer specular rim |
| Hover Lift | `y: -5` smooth lift | `150 ms` ease-out `-4 px` lift + subtle border brighten |
| Technical Icons | `1.5–1.75 px` geometric stroke | Custom SVG Technical icon set (`1.5 px` stroke, animated morphs) |
| Ambient Lighting | Artwork-matched smooth edge/corner glow | GPU Aurora fragment shader with corner + full-edge modes |
