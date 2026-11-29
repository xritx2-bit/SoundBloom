# Hardware Verification Report — USB DAC & Windows Audio Endpoints

**Date:** 2026-11-30  
**OS:** Windows 11 (`10.0.26300.9974`, AMD64)  
**Audio Engine:** `soundbloom_audio.dll` (C++20 / MSVC `19.44.35230.0` / WASAPI COM)  
**Test Harness:** [usb_dac_hardware_test.dart](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_engine/test/usb_dac_hardware_test.dart)

---

## 1. Detected Windows Audio Endpoints

| Device Name | Detected Transport | Default | WASAPI Exclusive Supported | Shared Mixer Format | Exclusive Sample Rates (Hz) | Exclusive Bit Depths |
|---|---|---|---|---|---|---|
| **Headphones (Audiocular Arc)** | `usbDac` | No | **Yes** | `48000 Hz / 32-bit` | `44100, 48000, 88200, 96000, 176400, 192000, 352800, 384000` | `16, 32` |
| **Speaker (Realtek(R) Audio)** | `builtIn` | No | **Yes** | `48000 Hz / 32-bit` | `44100, 48000, 88200, 96000, 176400, 192000` | `16, 24` |
| **Headphones (SpinBot Ranger HX300)** | `bluetooth` | Yes | Yes (44.1k only) | `44100 Hz / 32-bit` | `44100` | `16` |

---

## 2. USB DAC (`Headphones (Audiocular Arc)`) Playback & Switching Matrix

| Mode | Source File | Source Format | Negotiated Output | Resampling | DSP | Reported Signal Path Status |
|---|---|---|---|---|---|---|
| WASAPI Shared | `test_44k_16bit.flac` | FLAC 16-bit / 44.1 kHz | `48000 Hz / 32-bit` | WASAPI Mixer | Bypassed | **Resampled Playback** |
| WASAPI Shared | `test_48k_24bit.wav` | WAV 24-bit / 48 kHz | `48000 Hz / 32-bit` | Native Rate | Bypassed | **Standard Playback** |
| WASAPI Shared | `test_96k_24bit.flac` | FLAC 24-bit / 96 kHz | `48000 Hz / 32-bit` | WASAPI Mixer | Bypassed | **Resampled Playback** |
| WASAPI Shared | `test_192k_24bit.flac` | FLAC 24-bit / 192 kHz | `48000 Hz / 32-bit` | WASAPI Mixer | Bypassed | **Resampled Playback** |
| **WASAPI Exclusive** | `test_44k_16bit.flac` | FLAC 16-bit / 44.1 kHz | `44100 Hz / 16-bit` | **Native Rate** | **Bypassed** | **Verified Bit-Perfect** |
| **WASAPI Exclusive** | `test_48k_24bit.wav` | WAV 24-bit / 48 kHz | `48000 Hz / 32-bit` | **Native Rate** | **Bypassed** | **Verified Bit-Perfect** |
| **WASAPI Exclusive** | `test_96k_24bit.flac` | FLAC 24-bit / 96 kHz | `96000 Hz / 32-bit` | **Native Rate** | **Bypassed** | **Verified Bit-Perfect** |
| **WASAPI Exclusive** | `test_192k_24bit.flac` | FLAC 24-bit / 192 kHz | `192000 Hz / 32-bit` | **Native Rate** | **Bypassed** | **Verified Bit-Perfect** |

---

## 3. Observed Hardware Limitations & Verification Scope
1. **24-bit vs 32-bit Container on `Audiocular Arc`:** `IAudioClient::IsFormatSupported` on `Headphones (Audiocular Arc)` accepts `16-bit` and `32-bit` integer PCM containers in Exclusive Mode (and rejects `24-bit` `wBitsPerSample` directly). SoundBloom negotiates `32-bit` zero-padded integer PCM containers for 24-bit lossless sources (`24-bit` samples left-shifted cleanly to `32-bit` without quantization loss or DSP modification).
2. **WASAPI Shared Mixer Lock:** Windows Shared Mode locks `Audiocular Arc` to `48000 Hz / 32-bit` and `SpinBot Ranger HX300` to `44100 Hz / 32-bit`. Sample rates differing from the mixer rate are transparently labeled `Resampled Playback`.
3. **Bit-Perfect Evidence Scope:** `Verified Bit-Perfect` in SoundBloom reflects software-verified conditions (`lossless source + WASAPI Exclusive IAudioClient::Initialize succeeded at exact source rate + container >= source bit depth + DSP bypassed + digital volume 1.0`). External electrical/optical S/PDIF loopback bit-comparison was not performed.
4. **Device Switch & Disconnect Recovery:** Programmatic endpoint switching (`Audiocular Arc -> Speaker (Realtek(R) Audio) -> Audiocular Arc`) recovered playback cleanly without crash or audio lock. `IMMNotificationClient::OnDeviceRemoved` fallback is implemented in [wasapi_engine.cpp](file:///c:/Users/xritx/OneDrive/Desktop/SoundBloom/packages/audio_engine/native/src/wasapi_engine.cpp); physical USB cable unplugging mid-stream was not triggered by the automated script.
