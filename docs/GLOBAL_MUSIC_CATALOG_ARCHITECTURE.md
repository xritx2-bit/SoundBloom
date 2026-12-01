# SoundBloom — Global Music Catalog & Licensing Architecture

**Updated:** 2026-12-02  
This document explains what worldwide music sources currently work inside SoundBloom out of the box and the authorized commercial integration paths required for major-label catalogs.

---

## 1. Authorized Open & Zero-Key Global Providers (Currently Integrated)

All discovery flows through `DiscoveryEngine` ([search_and_discovery.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/discovery_engine/lib/src/search_and_discovery.dart)) with per-provider `8s` timeouts, outage isolation, and strict SSRF URL checks ([providers.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/music_providers/lib/src/providers.dart)):

| Provider | Catalog Coverage | Auth / API Key | Playback & Offline Rights |
| :--- | :--- | :--- | :--- |
| **`AudiusCatalogProvider`** | Worldwide & regional independent artists | None required | Full-track HTTPS streaming & trending |
| **`RadioBrowserProvider`** | Global live broadcast radio across languages (`Hindi`, `Punjabi`, `Tamil`, `Telugu`, `Spanish`, `Arabic`, `Japanese`, `Korean`, `French`, etc.) | None required | Live radio streaming (`downloads` disabled for infinite streams) |
| **`InternetArchiveCatalogProvider`** | Public-domain & Creative Commons `FLAC` / `MP3` recordings | None required | Full-track streaming & archival discovery |
| **`JamendoCatalogProvider`** | Creative Commons commercial/free tracks globally | Optional `--dart-define=JAMENDO_CLIENT_ID=...` | Full-track HTTPS streaming |
| **`OpenSubsonicProvider`** | Listener's own Navidrome / Subsonic lossless library | User server credentials (stored via DPAPI on Windows) | Raw `FLAC` / `ALAC` / `WAV` / `MP3` streaming + offline caching |
| **`LocalLibraryScanner`** | On-device music (`Music`, `Downloads`, Android `MediaStore`) | OS media permission only | Lossless/bit-perfect local playback |

---

## 2. Integrating Mainstream Commercial Catalogs Legally

Mainstream copyrighted label catalogs (e.g., Universal, Sony, Warner, T-Series, Zee Music) cannot legally be accessed through unofficial scrapers or stream extractors. SoundBloom provides three clean, compliant integration paths depending on business model:

1. **Subscriber-Linked Partner SDKs (OAuth + PKCE Ready via `OAuthPkcePair`):**
   - **Spotify / Apple Music (MusicKit) / Tidal / Qobuz:** Requires developer app registration, partner approval, and active listener subscriptions. Playback executes through the partner SDK (typically DRM-protected rather than raw third-party PCM).
2. **Official YouTube Embedded Playback:**
   - **YouTube Data API v3 + Official YouTube IFrame Player API:** Requires visible embedded playback per YouTube Terms of Service (audio-only background extraction or unofficial downloading is prohibited).
3. **Standalone Commercial B2B Catalog Licensing:**
   - **B2B Music Aggregators & Direct Label / PRO Deals (e.g., 7digital, Feed.fm, Merlin, IPRS/PPL, major labels):** Provides native licensed catalog streaming APIs for independent standalone apps, subject to commercial entity onboarding, per-stream royalty reporting, and minimum guarantee contracts.
