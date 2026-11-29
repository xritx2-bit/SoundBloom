#pragma once

#include <stdint.h>

#ifdef _WIN32
  #ifdef SOUNDBLOOM_AUDIO_EXPORTS
    #define SB_API __declspec(dllexport)
  #else
    #define SB_API __declspec(dllimport)
  #endif
#else
  #define SB_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

typedef struct SbEngine* SbEngineHandle;

typedef enum SbOutputMode {
  SB_OUTPUT_SHARED = 0,
  SB_OUTPUT_EXCLUSIVE = 1,
} SbOutputMode;

typedef enum SbTransportState {
  SB_STATE_STOPPED = 0,
  SB_STATE_PLAYING = 1,
  SB_STATE_PAUSED = 2,
  SB_STATE_BUFFERING = 3,
  SB_STATE_ERROR = 4,
} SbTransportState;

typedef enum SbDeviceTransport {
  SB_TRANSPORT_BUILTIN = 0,
  SB_TRANSPORT_USB_DAC = 1,
  SB_TRANSPORT_BLUETOOTH = 2,
  SB_TRANSPORT_HDMI = 3,
  SB_TRANSPORT_OTHER = 4,
} SbDeviceTransport;

typedef struct SbDeviceInfo {
  char id[256];
  char name[256];
  int32_t transport_type;
  int32_t is_default;
  int32_t supports_exclusive;
} SbDeviceInfo;

typedef struct SbDspBand {
  double frequency_hz;
  double gain_db;
  double q;
  int32_t filter_type; // 0 = peak, 1 = low-shelf, 2 = high-shelf
  int32_t enabled;
} SbDspBand;

typedef struct SbDspSettings {
  int32_t bypass;
  double preamp_db;
  double balance;
  int32_t crossfeed_enabled;
  int32_t limiter_enabled;
  int32_t band_count;
  SbDspBand bands[32];
} SbDspSettings;

typedef struct SbSignalPathReport {
  char source_codec[32];
  int32_t source_sample_rate_hz;
  int32_t source_bit_depth;
  int32_t source_channels;
  int32_t source_is_lossless;
  char output_device_name[256];
  int32_t active_mode; // SbOutputMode
  int32_t output_sample_rate_hz;
  int32_t output_bit_depth;
  int32_t dsp_bypassed;
  int32_t resampling_active;
  int32_t hardware_confirmed_exclusive;
  int32_t bit_perfect_verified;
} SbSignalPathReport;

typedef struct SbEngineTelemetry {
  int32_t state; // SbTransportState
  uint64_t frames_consumed;
  int32_t sample_rate_hz;
  uint64_t duration_ms;
  double output_latency_ms;
  float peak_left;
  float peak_right;
  char last_error[256];
} SbEngineTelemetry;

typedef struct SbDeviceCapabilities {
  char id[256];
  char name[256];
  int32_t transport_type;
  int32_t exclusive_supported;
  int32_t shared_mix_sample_rate_hz;
  int32_t shared_mix_bit_depth;
  int32_t supported_rates_hz[8];
  int32_t supported_rate_count;
  int32_t supported_bit_depths[4];
  int32_t supported_bit_depth_count;
} SbDeviceCapabilities;

SB_API SbEngineHandle sb_engine_create(void);
SB_API void sb_engine_destroy(SbEngineHandle engine);

SB_API int32_t sb_enumerate_devices(SbEngineHandle engine, SbDeviceInfo* out_devices, int32_t max_count);
SB_API int32_t sb_probe_device_capabilities(SbEngineHandle engine, const char* device_id, SbDeviceCapabilities* out_caps);
SB_API int32_t sb_set_output_device(SbEngineHandle engine, const char* device_id);
SB_API int32_t sb_set_output_mode(SbEngineHandle engine, int32_t mode, int32_t bit_perfect_requested);
SB_API void sb_set_dsp_settings(SbEngineHandle engine, const SbDspSettings* settings);
SB_API void sb_set_volume(SbEngineHandle engine, double volume);

SB_API int32_t sb_open_file(SbEngineHandle engine, const char* utf8_path);
SB_API int32_t sb_queue_next_file(SbEngineHandle engine, const char* utf8_path);
SB_API int32_t sb_play(SbEngineHandle engine);
SB_API int32_t sb_pause(SbEngineHandle engine);
SB_API int32_t sb_stop(SbEngineHandle engine);
SB_API int32_t sb_seek_ms(SbEngineHandle engine, uint64_t position_ms);

SB_API void sb_get_telemetry(SbEngineHandle engine, SbEngineTelemetry* out_telemetry);
SB_API void sb_get_signal_path(SbEngineHandle engine, SbSignalPathReport* out_report);
SB_API int32_t sb_read_pcm_tap(SbEngineHandle engine, float* out_interleaved_stereo, int32_t max_frames);

#ifdef __cplusplus
}
#endif
