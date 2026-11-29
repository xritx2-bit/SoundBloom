# SoundBloom Architectural & Ecosystem Research Report

**Date:** 2026-11-30  
**Scope:** REA compatibility evaluation, authorized global music catalog providers, lyrics providers, and native Windows/cross-platform audiophile audio engine architecture.

---

## 1. Reference Repository Inspection: REA (`github.com/aaahu/rea` / `morluto/rea`)

### Repository Verification
- **URL Check:** The exact URL `https://github.com/aaahu/rea` does not resolve to an active public repository; the canonical open-source **REA (Reverse Engineer Anything)** project is hosted at `https://github.com/morluto/rea` (`rea-agents` on npm).
- **Purpose:** REA is a local Model Context Protocol (MCP) server and CLI toolkit designed for authorized reverse-engineering workflows (inspecting binaries, Electron/JS apps, .NET assemblies, and APKs via tools such as Ghidra, IDA, or JADX and building queryable evidence graphs).

### Antigravity Compatibility & Security Evaluation
- **Compatibility:** Compatible in principle as an external MCP server (`npx rea-agents@<pinned-version> mcp`) configured in workspace MCP settings if authorized binary interoperability inspection is ever needed.
- **Security & Compliance Boundaries:**
  1. **Host-Privilege Risk:** REA executes with full host-user permissions without container isolation.
  2. **Supply-Chain Risk:** Requires trusting npm/external decompiler binaries; any future use must pin exact versions and run only on authorized targets.
  3. **Legal/Policy Compliance:** SoundBloom requires **no** binary reverse engineering of third-party streaming apps. All SoundBloom modules will be built with original code and official/authorized APIs, never bypassing DRM, private endpoints, or subscriptions.
- **Decision:** **Do not install or depend on REA in the SoundBloom runtime or build pipeline.** Documented as an optional, strictly audited research-only MCP tool if authorized interoperability inspection is ever explicitly required.

---

## 2. Authorized Global Music Catalog Provider Research

SoundBloom aims to deliver a unified global catalog (English, Hindi, Punjabi, Korean, Japanese, independent artists, official releases, charts, and internet radio) without bypassing DRM or licensing terms. Below is an honest assessment of official provider options:

| Provider | Catalog Coverage | Full-Track Playback via Official API | Max Official Audio Quality | Auth / Subscription Requirements | Licensing & Restrictions |
|---|---|---|---|---|---|
| **Local Files & Personal Media** | User-owned library (all languages/formats) | **Yes** (Full native PCM access) | **Lossless / Hi-Res up to 32-bit/192+ kHz** | None (Offline-first) | User owns files; full EQ, bit-perfect, and FFT analysis supported. |
| **OpenSubsonic / Navidrome / Jellyfin** | User's self-hosted global libraries | **Yes** (Direct `rest/stream` & native FLAC) | **Lossless / Hi-Res FLAC** (original file) | Server URL + user credentials | Open protocols (MIT/GPL server ecosystems); full raw PCM, EQ, and bit-perfect support. |
| **Jamendo API** | 600k+ independent global tracks | **Yes** (Official REST stream URLs) | Standard MP3 / OGG / FLAC (where allowed) | Free API `client_id` (non-commercial up to ~35k req/mo) | Creative Commons / Jamendo Licensing; commercial apps require paid commercial license. |
| **Audius API** | Independent & electronic global creators | **Yes** (`/v1/tracks/{id}/stream` when enabled) | MP3 320 kbps (transcoded stream) | Free open REST API (`app_name`) | Open protocol; respects creator `is_streamable` flags; no DRM bypass. |
| **Radio Browser API** | 40,000+ global live stations (Hindi, Punjabi, English, K-Pop, J-Pop, classical, jazz) | **Yes** (Direct HTTP/HTTPS live streams) | Varies by station (AAC/MP3 up to **FLAC radio**) | None (Open CC0 directory) | Directory is CC0; individual stations manage broadcast licensing. |
| **SoundCloud API** | Massive indie, Bollywood/Punjabi remixes, K-Pop/J-Pop indie | **Yes** (where uploader sets `streamable=true`) | AAC 128–256 kbps (lossy streaming) | OAuth 2.0 App Registration | Respect creator flags & ToS; commercial monetization requires partner deal. |
| **MusicBrainz + Cover Art Archive** | Authoritative global metadata (all languages) | **No** (Metadata & ISRC matching only) | N/A | Free (User-Agent rate limit 1 req/s) | CC0 metadata; ideal for cross-provider deduplication and tagging. |
| **Spotify Web API + SDK** | ~100M+ global tracks | **Web Playback SDK only** (Encrypted EME) | Lossy AAC/Ogg (No official Hi-Res API) | **User must have Spotify Premium** | **No raw PCM access**; no EQ/FFT on encrypted stream; strictly non-commercial without approval. |
| **Apple Music API + MusicKit** | ~100M+ global tracks | **MusicKit client SDK only** (macOS/iOS/Web) | ALAC up to 24-bit/192 kHz (platform-gated) | **$99/yr Apple Dev** + **User Apple Music sub** | No Windows native MusicKit SDK; DRM-protected; no raw PCM extraction. |
| **TIDAL Open API / SDK** | 110M+ global tracks | **Official Player SDK only** (Web/iOS/Android) | FLAC 16/44.1 to **24-bit/192 kHz** | User TIDAL HiFi/Max sub + App review | Non-commercial in Dev Mode; production/commercial & Windows desktop require TIDAL partnership. |
| **Qobuz API** | Hi-Res global catalog | **Partner-only private API** | FLAC up to **24-bit/192 kHz** | Commercial hardware/DAP partnership (`api@qobuz.com`) | Explicitly rejects open-source / unvetted public clients. |
| **Deezer API** | ~120M+ global tracks | 30s preview public; full requires OAuth + paid sub via official SDK | FLAC (HiFi sub) | User Deezer Premium/HiFi + commercial agreement | Strict copyright; no raw stream extraction. |
| **KKBOX Open API** | Strong C-Pop, J-Pop, K-Pop, Asian catalog | 30s preview via API; full via official widget / user OAuth | Standard / HiFi (widget/SDK-gated) | Free Developer Account (OAuth 2.0) | Asian market coverage; commercial clearance required for custom playback. |
| **JioSaavn / Amazon Music / Bandcamp** | Regional Indian (Hindi/Punjabi) & global | **No public full-track API** (Amazon is partner-only; JioSaavn prohibits third-party APIs; Bandcamp has no official streaming API) | N/A | Partner-only or unavailable | **Excluded** to remain 100% compliant with official APIs & ToS. |

### Key Conclusions for SoundBloom's Multi-Provider Strategy
1. **Immediate Zero-Gatekeeper Functional Providers (Phase 4–11):**
   - **Local Music Library** (FLAC, ALAC, WAV, AIFF, MP3, AAC/M4A, OGG, Opus — full raw PCM, bit-perfect, EQ, FFT).
   - **Personal Media Servers via OpenSubsonic / Navidrome / Jellyfin** (full lossless FLAC streaming, synced lyrics, cover art, full raw PCM/EQ/bit-perfect).
   - **Authorized Open Catalogs & Global Radio:** **Radio Browser** (global multi-language live streams including lossless FLAC radio), **Jamendo** (CC independent catalog), **Audius** (open catalog), and **MusicBrainz** (metadata enrichment & deduplication).
2. **Commercial Partner / User-Authenticated Integrations (Phase 11+ with Capability Flags):**
   - **TIDAL** (Web/Mobile official SDK or partner agreement for Windows) and **KKBOX / Spotify / Apple Music** where platform SDKs exist — always exposing honest **Provider Capability Flags** (`supportsLossless`, `supportsRawPcm`, `supportsEq`, `supportsOfflineDownload`, `requiresUserSubscription`) so SoundBloom never fakes EQ, FFT, or lossless indicators on DRM-protected streams.
3. **Lyrics Sources:**
   - **Local Embedded Tags & Sidecar Files** (`.lrc`, Enhanced `.lrc`, `.ttml`).
   - **OpenSubsonic `getLyricsBySongId`** (from user's own server).
   - **LRCLIB (`lrclib.net`)** (key-less open-source synced lyrics API) as an optional metadata lookup, respecting copyright and never scraping proprietary services like Musixmatch without a commercial license.

---

## 3. Native Windows Audio Engine Evaluation

### Candidate Comparison

| Criterion | **C++20 Native Engine (Direct WASAPI + CMake + Dart FFI)** | **Rust Engine (`Symphonia` + `Rubato` + `wasapi` + Dart FFI)** | **Wrapper Libraries (`miniaudio` / `PortAudio` alone)** |
|---|---|---|---|
| **Toolchain Alignment** | Uses **MSVC C++20 + CMake + Windows SDK** already required by Flutter Windows | Requires extra Rust/Cargo toolchain (~1.5 GB) | Uses MSVC C++ |
| **WASAPI Exclusive & Bit-Perfect** | **Direct COM control** (`IAudioClient`, `AUDCLNT_SHAREMODE_EXCLUSIVE`, `IsFormatSupported`, `IMMNotificationClient` hot-plug) | Direct COM via `windows-rs`/`wasapi` | Abstracts away exact format negotiation; harder to guarantee strict bit-perfect |
| **Lossless & Lossy Decoding** | `dr_flac`/`libFLAC` (BSD), `dr_wav`/`dr_mp3` (Public Domain), `libvorbis` (BSD), `opusfile` (BSD), `FFmpeg` LGPL shared libs (ALAC/AAC/AIFF) | Pure-Rust `Symphonia` (MPL-2.0) — handles FLAC, ALAC, WAV, AIFF, MP3, AAC, OGG | Built-in limited decoders; lacks ALAC/Opus |
| **Resampling & 64-bit DSP** | `libsamplerate` (BSD-2-Clause) + custom 64-bit IEEE-754 biquad cascade + `KissFFT` (BSD-3-Clause) | `Rubato` (MIT) + custom 64-bit biquad + `rustfft` | Needs external DSP & FFT |
| **Cross-Platform (Android Phase 14)** | Same C++20 DSP/decoder/clock core compiles via Android NDK + Oboe/AAudio | Same Rust core compiles via `cargo-ndk` + `oboe-rs` | Portable |

### Final Decision: **Modular C++20 Native Audio Engine (`soundbloom_audio`)**
1. **Zero Extra Toolchain Overhead:** Compiles directly with the approved **MSVC C++20 + CMake + Windows SDK** stack (critical given 61.8 GB free disk space).
2. **Uncompromised WASAPI Exclusive Control:** Direct Windows SDK COM (`IAudioClient` / `IAudioRenderClient` / `IMMDeviceEnumerator` / `IMMNotificationClient`) enables true event-driven exclusive playback, exact hardware sample-rate/bit-depth negotiation, USB DAC disconnect recovery, and verifiable bit-perfect bypass.
3. **Clean Licensing & Shared Core:** Permissive BSD/MIT/Public-Domain decoders (`libFLAC`, `dr_wav`, `dr_mp3`, `libvorbis`, `opusfile`) + optional LGPL dynamic `libavcodec`/`libavformat` (for ALAC/AAC/AIFF), `libsamplerate` (BSD-2-Clause), `KissFFT` (BSD-3-Clause), and a custom 64-bit floating-point parametric EQ engine — all portable to Android via Android NDK + Oboe in Phase 14.

---

## 4. Phase 1 Actionable Recommendations
1. **Install Approved Toolchains (With Admin Approval):** Install Visual Studio 2022 Build Tools (C++ workload, MSVC, CMake, Windows 11 SDK) and Flutter SDK, then verify `flutter doctor -v`.
2. **Design System First:** Build `packages/design_system` directly from [REFERENCE_ANALYSIS.md](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/REFERENCE_ANALYSIS.md) tokens (Liquid Glass panels, opaque low-power fallback, Technical SVG icons, and brand assets generated from [references/logo.png](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/references/logo.png)).
3. **Decoupled Native Engine:** Implement `soundbloom_audio.dll` in C++20 behind a clean C-ABI boundary consumed by Dart `dart:ffi`, keeping the playback clock strictly bound to hardware audio frames rather than UI timers.
