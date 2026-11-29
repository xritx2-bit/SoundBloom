#include "soundbloom_audio.h"
#include "wasapi_engine.hpp"

struct SbEngine {
  soundbloom::WasapiEngine impl;
};

extern "C" {

SbEngineHandle sb_engine_create(void) {
  return new SbEngine();
}

void sb_engine_destroy(SbEngineHandle engine) {
  delete engine;
}

int32_t sb_enumerate_devices(SbEngineHandle engine, SbDeviceInfo* out_devices, int32_t max_count) {
  return engine ? engine->impl.enumerate_devices(out_devices, max_count) : 0;
}

int32_t sb_probe_device_capabilities(SbEngineHandle engine, const char* device_id, SbDeviceCapabilities* out_caps) {
  return engine ? engine->impl.probe_device_capabilities(device_id, out_caps) : -1;
}

int32_t sb_set_output_device(SbEngineHandle engine, const char* device_id) {
  return engine ? engine->impl.set_output_device(device_id) : -1;
}

int32_t sb_set_output_mode(SbEngineHandle engine, int32_t mode, int32_t bit_perfect_requested) {
  return engine ? engine->impl.set_output_mode(mode, bit_perfect_requested) : -1;
}

void sb_set_dsp_settings(SbEngineHandle engine, const SbDspSettings* settings) {
  if (engine && settings) engine->impl.set_dsp_settings(*settings);
}

void sb_set_volume(SbEngineHandle engine, double volume) {
  if (engine) engine->impl.set_volume(volume);
}

int32_t sb_open_file(SbEngineHandle engine, const char* utf8_path) {
  return engine ? engine->impl.open_file(utf8_path) : -1;
}

int32_t sb_queue_next_file(SbEngineHandle engine, const char* utf8_path) {
  return engine ? engine->impl.queue_next_file(utf8_path) : -1;
}

int32_t sb_play(SbEngineHandle engine) {
  return engine ? engine->impl.play() : -1;
}

int32_t sb_pause(SbEngineHandle engine) {
  return engine ? engine->impl.pause() : -1;
}

int32_t sb_stop(SbEngineHandle engine) {
  return engine ? engine->impl.stop() : -1;
}

int32_t sb_seek_ms(SbEngineHandle engine, uint64_t position_ms) {
  return engine ? engine->impl.seek_ms(position_ms) : -1;
}

void sb_get_telemetry(SbEngineHandle engine, SbEngineTelemetry* out_telemetry) {
  if (engine) engine->impl.get_telemetry(out_telemetry);
}

void sb_get_signal_path(SbEngineHandle engine, SbSignalPathReport* out_report) {
  if (engine) engine->impl.get_signal_path(out_report);
}

int32_t sb_read_pcm_tap(SbEngineHandle engine, float* out_interleaved_stereo, int32_t max_frames) {
  return engine ? engine->impl.read_pcm_tap(out_interleaved_stereo, max_frames) : 0;
}

}  // extern "C"
