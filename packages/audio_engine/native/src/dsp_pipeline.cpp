#include "dsp_pipeline.hpp"

#include <algorithm>
#include <cmath>

namespace soundbloom {
namespace {

constexpr double kPi = 3.14159265358979323846;

double sanitize_finite(double value, double fallback) {
  return std::isfinite(value) ? value : fallback;
}

BiquadState build_biquad(const SbDspBand& band, uint32_t sample_rate_hz) {
  BiquadState st{};
  const double freq = sanitize_finite(band.frequency_hz, 0.0);
  const double gain = sanitize_finite(band.gain_db, 0.0);
  const double raw_q = sanitize_finite(band.q, 1.0);
  if (!band.enabled || std::abs(gain) < 1e-6 || sample_rate_hz == 0 ||
      freq <= 0.0 || freq >= sample_rate_hz * 0.495 ||
      band.filter_type < 0 || band.filter_type > 2) {
    return st;
  }

  const double clamped_gain = std::clamp(gain, -36.0, 24.0);
  const double a = std::pow(10.0, clamped_gain / 40.0);
  const double w = 2.0 * kPi * freq / static_cast<double>(sample_rate_hz);
  const double sin_w = std::sin(w);
  const double cos_w = std::cos(w);
  const double q = std::clamp(raw_q, 0.1, 24.0);
  const double alpha = sin_w / (2.0 * q);

  double b0 = 1.0, b1 = 0.0, b2 = 0.0, a0 = 1.0, a1 = 0.0, a2 = 0.0;
  if (band.filter_type == 0) {
    b0 = 1.0 + alpha * a;
    b1 = -2.0 * cos_w;
    b2 = 1.0 - alpha * a;
    a0 = 1.0 + alpha / a;
    a1 = -2.0 * cos_w;
    a2 = 1.0 - alpha / a;
  } else {
    const double inner = (a + 1.0 / a) * (1.0 / q - 1.0) + 2.0;
    const double shelf_alpha = inner > 0.0 ? (sin_w / 2.0) * std::sqrt(inner) : alpha;
    const double term = 2.0 * std::sqrt(a) * shelf_alpha;
    if (band.filter_type == 1) {
      b0 = a * ((a + 1.0) - (a - 1.0) * cos_w + term);
      b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cos_w);
      b2 = a * ((a + 1.0) - (a - 1.0) * cos_w - term);
      a0 = (a + 1.0) + (a - 1.0) * cos_w + term;
      a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cos_w);
      a2 = (a + 1.0) + (a - 1.0) * cos_w - term;
    } else {
      b0 = a * ((a + 1.0) + (a - 1.0) * cos_w + term);
      b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cos_w);
      b2 = a * ((a + 1.0) + (a - 1.0) * cos_w - term);
      a0 = (a + 1.0) - (a - 1.0) * cos_w + term;
      a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cos_w);
      a2 = (a + 1.0) - (a - 1.0) * cos_w - term;
    }
  }

  if (!std::isfinite(a0) || std::abs(a0) < 1e-12) {
    return BiquadState{};
  }
  st.b0 = b0 / a0;
  st.b1 = b1 / a0;
  st.b2 = b2 / a0;
  st.a1 = a1 / a0;
  st.a2 = a2 / a0;
  return st;
}

inline double soft_limit(double x) {
  if (!std::isfinite(x)) return 0.0;
  constexpr double kThreshold = 0.94406; // -0.5 dBFS
  const double ax = std::abs(x);
  if (ax <= kThreshold) return x;
  const double excess = (ax - kThreshold) / (1.0 - kThreshold);
  const double limited = kThreshold + (1.0 - kThreshold) * std::tanh(excess);
  return x < 0.0 ? -limited : limited;
}

}  // namespace

void DspPipeline::configure(const SbDspSettings& settings, uint32_t sample_rate_hz) {
  settings_ = settings;
  sample_rate_hz_ = (sample_rate_hz >= 8000 && sample_rate_hz <= 768000) ? sample_rate_hz : 48000;
  const double preamp = std::clamp(sanitize_finite(settings_.preamp_db, 0.0), -24.0, 12.0);
  preamp_linear_ = std::pow(10.0, preamp / 20.0);
  const double bal = std::clamp(sanitize_finite(settings_.balance, 0.0), -1.0, 1.0);
  left_gain_ = bal > 0.0 ? (1.0 - bal) : 1.0;
  right_gain_ = bal < 0.0 ? (1.0 + bal) : 1.0;
  active_band_count_ = std::clamp(settings_.band_count, 0, 32);
  for (int i = 0; i < active_band_count_; ++i) {
    biquads_[i] = build_biquad(settings_.bands[i], sample_rate_hz_);
  }
}

void DspPipeline::process_stereo_f64(double* interleaved_stereo, uint64_t frames) {
  if (!interleaved_stereo || frames == 0 || settings_.bypass) return;

  const double crossfeed_alpha =
      sample_rate_hz_ > 0 ? std::exp(-2.0 * kPi * 700.0 / sample_rate_hz_) : 0.9;

  for (uint64_t f = 0; f < frames; ++f) {
    double l = interleaved_stereo[f * 2] * preamp_linear_;
    double r = interleaved_stereo[f * 2 + 1] * preamp_linear_;

    for (int i = 0; i < active_band_count_; ++i) {
      BiquadState& b = biquads_[i];
      const double yl = b.b0 * l + b.lz1;
      b.lz1 = b.b1 * l - b.a1 * yl + b.lz2;
      b.lz2 = b.b2 * l - b.a2 * yl;
      l = yl;

      const double yr = b.b0 * r + b.rz1;
      b.rz1 = b.b1 * r - b.a1 * yr + b.rz2;
      b.rz2 = b.b2 * r - b.a2 * yr;
      r = yr;
    }

    if (settings_.crossfeed_enabled) {
      crossfeed_lp_l_ = crossfeed_alpha * crossfeed_lp_l_ + (1.0 - crossfeed_alpha) * l;
      crossfeed_lp_r_ = crossfeed_alpha * crossfeed_lp_r_ + (1.0 - crossfeed_alpha) * r;
      const double nl = 0.82 * l + 0.22 * crossfeed_lp_r_;
      const double nr = 0.82 * r + 0.22 * crossfeed_lp_l_;
      l = nl;
      r = nr;
    }

    l *= left_gain_;
    r *= right_gain_;

    if (settings_.limiter_enabled) {
      l = soft_limit(l);
      r = soft_limit(r);
    }

    interleaved_stereo[f * 2] = l;
    interleaved_stereo[f * 2 + 1] = r;
  }
}

}  // namespace soundbloom
