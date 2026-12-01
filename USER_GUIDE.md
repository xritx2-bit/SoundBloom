# SoundBloom User Guide

Welcome to **SoundBloom** — *Music in its purest form.*

---

## 1. Installing SoundBloom
- **Windows 11:** Run `SoundBloom-Setup.exe` (creates Start Menu & Desktop shortcuts and cleanly exits any running copy during upgrades/uninstallation), or extract `SoundBloom-Portable.zip` into its own folder and double-click `SoundBloom.exe`.
  - *(Note: If installing an internal pre-certificate build, click **More info -> Run anyway** if SmartScreen prompts.)*
- **Android (`Android 8.0+`):** Install `SoundBloom.apk` and allow **Music & audio** and **Notifications** permissions when prompted so SoundBloom can scan your phone's music and show lock-screen controls.

---

## 2. Discovering & Playing Music
- **Home & Discover:** Browse `Recently Played`, `Made For You` mixes, `Trending Music` (`Global`, `Hindi`, `Punjabi`, `Tamil`, `Lo-Fi`), `Recently Added`, `Favorite Artists`, and `Recommended Albums`.
- **Automatic Local Library:**
  - On Windows, SoundBloom automatically indexes your **Music** and **Downloads** folders (`FLAC`, `ALAC`, `WAV`, `AIFF`, `MP3`, `AAC`, `OGG`, `Opus`) and watches for new files; you can add more folders under **Library**.
  - On Android, tap **Scan MediaStore** in **Library** anytime to refresh newly added songs.
- **Global Streaming & Offline Downloads:** Open **Search** to stream full tracks from authorized global providers (`Audius`, `Internet Archive`, `Radio Browser`, `Jamendo` if enabled, or your `OpenSubsonic` server). Click the download action on remote tracks to save them offline under **Downloads**.

---

## 3. Equalizer & Audio Output
- Open **Equalizer** to toggle EQ processing, choose from 12 consumer presets (**Flat**, **Bass Boost**, **Deep Bass**, **Treble Boost**, **Vocal**, **Pop**, **Rock**, **Hip-Hop**, **Electronic**, **Classical**, **Jazz**, **Custom**), adjust the 10-band sliders (which automatically switch to **Custom**), or expand **Advanced equalizer** for parametric/AutoEQ tuning and balance/headroom adjustments.
- On Windows, visit **Settings -> Audio Output** to choose speakers/headphones or expand **Advanced audio output** for optional WASAPI Exclusive / Bit-Perfect routing.

---

## 4. Now Playing, Visual Effects, Lyrics & Theme Studio
- Press **F11** (Windows) or tap the Effects button (Android) to open fullscreen **Now Playing**.
- Switch independently between **Immersive Artwork** and **Lyrics Focus** layouts, 5 music-reactive effects (**Pulse Ring**, **Liquid Motion**, **Waveform**, **Silk Flow**, **Ripple**, or **Off**), 3 artwork effects (**Floating Artwork**, **Artwork Diffusion**, **Cinematic Depth**, or **Off**), and 5 synchronized lyrics styles (**Word Flow**, **Ink Fill**, **Soft Focus**, **Poetry**, **Cinematic Focus**, plus **Static**).
- **Automatic & Manual Lyrics:** Online tracks fetch synced lyrics automatically (`LRCLIB`) with a **Retry** option when unavailable; local files load SQLite manual lyrics, sidecar `.lrc`/`.ttml`/`.txt`, and embedded tags, and offer **Add Lyrics**, **Find Lyrics Online**, and a 3-dot menu (**Edit Lyrics**, **Replace Lyrics**, **Adjust Timing**, **Remove Lyrics**).
- **Theme Studio & Workshop:** Choose between **Soft Light** (default), **Liquid Glass**, **Midnight Minimal**, and **AMOLED**, enable **Match System Theme**, customize colors/effects/typography with **Undo/Redo** and the 5-tab **Sample Preview**, import/export `.sbtheme` files, and browse or publish community themes in the **Workshop**.

---

## 5. Desktop Keyboard Shortcuts
- `Space`: Play / Pause (outside text fields)
- `Up` / `Down`: Volume up / down
- `Ctrl+F`: Focus Search
- `Ctrl+Q`: Toggle Queue panel
- `Ctrl+L`: Toggle Synchronized Lyrics panel
- `F11` / `Escape`: Toggle Immersive Fullscreen
