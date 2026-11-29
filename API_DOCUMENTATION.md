# SoundBloom API Documentation

## 1. Native C-ABI (`soundbloom_audio.h`)
- `sb_engine_create()` / `sb_engine_destroy(handle)`
- `sb_enumerate_devices(handle, out_devices, max_count)` — Enumerates active Windows WASAPI render endpoints (`builtIn`, `usbDac`, `bluetooth`, `hdmi`) and checks exclusive format support.
- `sb_set_output_device(handle, device_id)` / `sb_set_output_mode(handle, mode, bit_perfect_requested)`
- `sb_set_dsp_settings(handle, settings)` — Configures 64-bit IEEE-754 biquads (up to 32 bands), preamp, balance, crossfeed, limiter, and true bypass.
- `sb_open_file(handle, utf8_path)` / `sb_queue_next_file(handle, utf8_path)` / `sb_play` / `sb_pause` / `sb_stop` / `sb_seek_ms` / `sb_set_volume`
- `sb_get_telemetry(handle, out_telemetry)` / `sb_get_signal_path(handle, out_report)` / `sb_read_pcm_tap(handle, out_stereo, max_frames)`

## 2. Optional Sync & Workshop Backend (`backend/main.py`)
- `GET /health` — Service liveness check
- `POST /api/v1/auth/register` — Register account (`email`, `display_name`, `password`)
- `POST /api/v1/auth/login` — Authenticate and issue bearer token
- `GET /api/v1/workshop/themes` — List community `.sbtheme` packages
- `POST /api/v1/workshop/themes` — Publish validated `.sbtheme` (`schemaVersion == 1`) with bearer authentication
