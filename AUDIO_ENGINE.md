# Audio Engine Feasibility Assessment

## 1. Target Pipeline
`Source File / Stream -> Decoder (Native PCM) -> [Tap for Read-Only Audio Analysis] -> DSP Engine (Bypassed in Bit-Perfect) -> Resampler (Only if device lacks native rate) -> Output Engine (WASAPI Shared/Exclusive or Android Audio)`

## 2. Windows 11 Feasibility (WASAPI)
- **WASAPI Shared Mode:** Universal support, mixes with Windows audio, resamples to system mixer rate (typically 48 kHz). Reliable fallback.
- **WASAPI Exclusive Mode:** Direct hardware access (`AUDCLNT_SHAREMODE_EXCLUSIVE`), bypasses Windows Audio Engine mixer, supports native sample-rate switching (44.1, 48, 88.2, 96, 176.4, 192 kHz) and 16/24/32-bit PCM for compatible USB DACs.
- **Event-Driven Buffering:** Using `AUDCLNT_STREAMFLAGS_EVENTCALLBACK` with double/ring buffers minimizes latency and prevents UI-induced dropouts.
- **Bit-Perfect Verification:** Only reported as *Verified Bit-Perfect* when:
  1. Source is lossless (FLAC/ALAC/WAV/AIFF) or uncompressed PCM.
  2. All DSP (EQ, preamp, balance, crossfeed, ReplayGain, crossfade, digital volume) is bypassed.
  3. Output is WASAPI Exclusive at the exact source sample rate and bit depth (or zero-padded container matching bit depth).
  4. Confirmed via `IAudioClient::IsFormatSupported` and loopback/test-signal validation.

## 3. Native Language Choice: C++20 vs Rust
- **C++20:** Integrates directly with Flutter Windows C++ runner and Windows SDK (`audioclient.h`, `mmdeviceapi.h`) with zero extra toolchain beyond MSVC.
- **Rust:** Memory-safe audio/DSP threads, `wasapi-rs` + `symphonia` + `rubato`, exposed to Dart via C-ABI FFI (`flutter_rust_bridge` or `dart:ffi`).
- **Recommendation:** Either C++20 (simplest Windows/Android NDK build integration) or Rust (strongest thread-safety for real-time audio). Decision will be finalized once the user approves toolchain installation.

## 4. Android Feasibility (Phase 14)
- Universal bit-perfect output on Android is **not** guaranteed due to OS mixer resampling and OEM HALs.
- Android 14+ `AudioMixerAttributes` and USB Audio Class (UAC2) direct routing will be evaluated and clearly reported per device without false claims.
