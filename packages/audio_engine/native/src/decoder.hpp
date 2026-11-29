#pragma once

#include <cstdint>
#include <memory>
#include <string>
#include <vector>

namespace soundbloom {

struct DecodedAudioInfo {
  std::string codec;
  uint32_t sample_rate_hz = 0;
  uint16_t bit_depth = 0;
  uint16_t channels = 0;
  bool is_lossless = false;
  uint64_t total_frames = 0;
  uint64_t duration_ms = 0;
};

class AudioDecoder {
 public:
  virtual ~AudioDecoder() = default;
  virtual const DecodedAudioInfo& info() const = 0;
  virtual uint64_t read_frames_f64(double* out_interleaved_stereo, uint64_t frame_count) = 0;
  virtual bool seek_frame(uint64_t frame_index) = 0;
};

std::unique_ptr<AudioDecoder> open_audio_decoder(const std::string& utf8_path, std::string& out_error);

}  // namespace soundbloom
