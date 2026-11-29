# Dependency Requirements

## 1. Required System Toolchains (To Be Installed With User Approval)
1. **Flutter SDK (Stable)** — Cross-platform UI framework (includes Dart SDK).
2. **Visual Studio 2022 (or Build Tools) with "Desktop development with C++"**:
   - MSVC compiler (`cl.exe`), Windows 10/11 SDK (`wasapi.h`, `mmdeviceapi.h`, `audioclient.h`), CMake, Ninja.
   - Required by Flutter for Windows desktop compilation and by SoundBloom's native WASAPI/DSP engine.
3. **Rust Toolchain (`rustup`, `rustc`, `cargo`)** *(Recommended if building the native audio/DSP engine in Rust with `cxx`/FFI, or omit if using pure C++20)*.
4. **Android Studio / Android SDK + NDK** *(Deferred until Phase 14, or installed when ready for mobile builds)*.

## 2. Planned Application Dependencies (To Evaluate Before Adding)
- **UI & State (Dart/Flutter):**
  - `flutter_riverpod` (modular, testable state management)
  - `go_router` (declarative desktop/mobile routing)
  - `flutter_svg` / `rive` (Technical icons & Rive animations)
  - `sqlite3` / `drift` (local SQLite storage with migrations)
  - `ffi` (Dart FFI bridge to native audio engine)
- **Native Audio Engine (C++20 or Rust):**
  - Windows WASAPI (`IAudioClient`, `IAudioClient3`, `IMMDeviceEnumerator`)
  - Lossless/Lossy Decoders: `libFLAC`, `dr_wav`, `minimp3` / `Symphonia` (Rust) or `FFmpeg` (`libavcodec`/`libavformat`, checking LGPL vs GPL build flags)
  - Resampling: `libsamplerate` (BSD-2-Clause) or `rubato` (MIT, Rust)
  - FFT / Analysis: `KissFFT` (BSD-3-Clause) or `rustfft` (MIT/Apache-2.0)
  - DSP / Biquad IIR Filters: Custom double-precision (64-bit float) biquad cascade for zero-artifact parametric EQ and clipping-safe preamp.
- **Optional Backend (Phase 11):**
  - Python 3.12 + `FastAPI` + `PostgreSQL` / `SQLite` (already have Python 3.12 installed).
