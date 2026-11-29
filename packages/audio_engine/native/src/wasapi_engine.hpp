#pragma once

#include "decoder.hpp"
#include "dsp_pipeline.hpp"
#include "soundbloom_audio.h"

#include <atomic>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace soundbloom {

class WasapiEngine {
 public:
  WasapiEngine();
  ~WasapiEngine();

  int32_t enumerate_devices(SbDeviceInfo* out_devices, int32_t max_count);
  int32_t probe_device_capabilities(const char* device_id, SbDeviceCapabilities* out_caps);
  int32_t set_output_device(const char* device_id);
  int32_t set_output_mode(int32_t mode, int32_t bit_perfect_requested);
  void set_dsp_settings(const SbDspSettings& settings);
  void set_volume(double volume);

  int32_t open_file(const char* utf8_path);
  int32_t queue_next_file(const char* utf8_path);
  int32_t play();
  int32_t pause();
  int32_t stop();
  int32_t seek_ms(uint64_t position_ms);

  void get_telemetry(SbEngineTelemetry* out_telemetry);
  void get_signal_path(SbSignalPathReport* out_report);
  int32_t read_pcm_tap(float* out_interleaved_stereo, int32_t max_frames);

  void on_device_disconnected(const std::wstring& device_id);

 private:
  void render_thread_main();
  void stop_render_thread();
  void push_pcm_tap(const double* stereo, uint64_t frames);

  std::mutex state_mutex_;
  std::unique_ptr<AudioDecoder> active_decoder_;
  std::unique_ptr<AudioDecoder> next_decoder_;
  DspPipeline dsp_;
  SbDspSettings dsp_settings_{};

  std::string selected_device_id_;
  std::string active_device_name_ = "Default Windows Audio Device";
  std::atomic<int32_t> requested_mode_{SB_OUTPUT_SHARED};
  std::atomic<int32_t> active_mode_{SB_OUTPUT_SHARED};
  std::atomic<bool> bit_perfect_requested_{false};
  std::atomic<bool> hardware_confirmed_exclusive_{false};
  std::atomic<bool> resampling_active_{false};
  std::atomic<int32_t> output_sample_rate_hz_{48000};
  std::atomic<int32_t> output_bit_depth_{32};

  std::atomic<int32_t> transport_state_{SB_STATE_STOPPED};
  std::atomic<double> volume_{0.75};
  std::atomic<uint64_t> frames_consumed_{0};
  std::atomic<double> output_latency_ms_{0.0};
  std::atomic<float> peak_left_{0.0f};
  std::atomic<float> peak_right_{0.0f};
  std::atomic<bool> device_dirty_{false};
  std::atomic<bool> thread_running_{false};
  std::string last_error_;

  std::thread render_thread_;

  static constexpr size_t kTapCapacityFrames = 4096;
  std::vector<float> tap_ring_;
  std::atomic<size_t> tap_write_pos_{0};
};

}  // namespace soundbloom
