#pragma once

#include "soundbloom_audio.h"
#include <array>
#include <cstdint>

namespace soundbloom {

struct BiquadState {
  double b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0;
  double lz1 = 0.0, lz2 = 0.0;
  double rz1 = 0.0, rz2 = 0.0;
};

class DspPipeline {
 public:
  void configure(const SbDspSettings& settings, uint32_t sample_rate_hz);
  void process_stereo_f64(double* interleaved_stereo, uint64_t frames);
  bool is_bypassed() const { return settings_.bypass != 0; }

 private:
  SbDspSettings settings_{};
  uint32_t sample_rate_hz_ = 48000;
  double preamp_linear_ = 1.0;
  double left_gain_ = 1.0;
  double right_gain_ = 1.0;
  std::array<BiquadState, 32> biquads_{};
  int active_band_count_ = 0;
  double crossfeed_lp_l_ = 0.0;
  double crossfeed_lp_r_ = 0.0;
};

}  // namespace soundbloom
