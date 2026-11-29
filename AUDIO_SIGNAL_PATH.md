# Audio Signal Path Specification

SoundBloom inspects live decoder, DSP, resampler, and WASAPI endpoint state via `sb_get_signal_path` (`packages/audio_engine/native/src/wasapi_engine.cpp`) and evaluates bit-perfect eligibility via `BitPerfectVerifier` (`packages/audio_output/lib/src/output_device.dart`).

## Verification Criteria
1. **Verified Bit-Perfect (`BitPerfectStatus.verifiedBitPerfect`):**
   - Source is lossless (`FLAC`, `ALAC`, `WAV`, `AIFF`)
   - Output mode is `WASAPI Exclusive` (`AUDCLNT_SHAREMODE_EXCLUSIVE`) confirmed by hardware
   - DSP (`EQ`, `Preamp`, `Balance`, `Crossfeed`, `Limiter`, digital volume) is completely bypassed
   - Output sample rate matches source sample rate (`resamplingActive == false`) and `outputBitDepth >= sourceBitDepth`
2. **Bit-Perfect Requested (Unverified):** Exclusive mode fell back to Shared Mode or hardware could not confirm exact bit-perfect path.
3. **DSP Processed:** Preamp, Parametric/Graphic EQ, Crossfeed, or Limiter active.
4. **Resampled Playback:** Windows Audio Engine mixer rate differs from source sample rate.
5. **Standard Playback:** Lossy source (`MP3`, `AAC`, `OGG`, `OPUS`) without DSP or resampling.
