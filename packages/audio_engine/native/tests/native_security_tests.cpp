#include "soundbloom_audio.h"

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <limits>
#include <string>
#include <vector>

namespace fs = std::filesystem;

namespace {

bool check(bool cond, const char* msg) {
  if (!cond) {
    std::fprintf(stderr, "SECURITY TEST FAILED: %s\n", msg);
    return false;
  }
  return true;
}

fs::path write_temp_bytes(const std::string& name, const std::vector<uint8_t>& bytes) {
  const fs::path p = fs::temp_directory_path() / ("sb_sec_" + name);
  std::ofstream ofs(p, std::ios::binary | std::ios::trunc);
  if (!bytes.empty()) {
    ofs.write(reinterpret_cast<const char*>(bytes.data()), static_cast<std::streamsize>(bytes.size()));
  }
  return p;
}

}  // namespace

int main() {
  int failures = 0;

  // 1. Null-handle resilience across C ABI boundary
  failures += !check(sb_enumerate_devices(nullptr, nullptr, -10) == 0, "null enumerate");
  failures += !check(sb_probe_device_capabilities(nullptr, nullptr, nullptr) == -1, "null probe");
  failures += !check(sb_open_file(nullptr, nullptr) == -1, "null open");
  failures += !check(sb_seek_ms(nullptr, 100) == -1, "null seek");
  failures += !check(sb_read_pcm_tap(nullptr, nullptr, -5) == 0, "null read tap");

  SbEngineHandle eng = sb_engine_create();
  if (!check(eng != nullptr, "sb_engine_create")) return 1;

  // 2. Reject SSRF / UNC shares / remote schemes in native local decoder
  failures += !check(sb_open_file(eng, "http://169.254.169.254/latest/meta-data") == -1,
                     "reject metadata http SSRF");
  failures += !check(sb_open_file(eng, "https://127.0.0.1:8080/evil.flac") == -1,
                     "reject localhost https SSRF");
  failures += !check(sb_open_file(eng, "smb://192.168.1.10/share/track.wav") == -1,
                     "reject smb URL");
  failures += !check(sb_open_file(eng, "\\\\127.0.0.1\\C$\\Windows\\win.ini") == -1,
                     "reject UNC path");
  failures += !check(sb_open_file(eng, std::string(5000, 'A').c_str()) == -1,
                     "reject oversized path");

  // 3. Fuzz malformed / truncated / zero-channel audio headers
  const std::vector<uint8_t> empty_bytes{};
  const auto p_empty = write_temp_bytes("empty.flac", empty_bytes);
  failures += !check(sb_open_file(eng, p_empty.string().c_str()) == -1, "reject 0-byte FLAC");
  fs::remove(p_empty);

  // Truncated WAV header declaring 0 channels & bogus chunk size (0xFFFFFFFF)
  const std::vector<uint8_t> malformed_wav = {
      'R', 'I', 'F', 'F', 0xFF, 0xFF, 0xFF, 0xFF, 'W', 'A', 'V', 'E',
      'f', 'm', 't', ' ', 16, 0, 0, 0, 1, 0,
      0, 0,                    // 0 channels!
      0x44, 0xAC, 0, 0,        // 44100 Hz
      0, 0, 0, 0, 0, 0, 16, 0, // block align 0
      'd', 'a', 't', 'a', 0xFF, 0xFF, 0xFF, 0x7F, 0, 1, 2, 3};
  const auto p_wav = write_temp_bytes("bad_chan.wav", malformed_wav);
  failures += !check(sb_open_file(eng, p_wav.string().c_str()) == -1, "reject 0-channel malformed WAV");
  fs::remove(p_wav);

  // Garbage MP3 / FLAC payloads (controlled fuzz mutations)
  for (int seed = 0; seed < 16; ++seed) {
    std::vector<uint8_t> fuzz(128);
    uint32_t x = static_cast<uint32_t>(seed * 2654435761u + 17u);
    for (size_t i = 0; i < fuzz.size(); ++i) {
      x ^= x << 13;
      x ^= x >> 17;
      x ^= x << 5;
      fuzz[i] = static_cast<uint8_t>(x & 0xFF);
    }
    const auto p_fuzz_flac = write_temp_bytes("fuzz.flac", fuzz);
    sb_open_file(eng, p_fuzz_flac.string().c_str());
    fs::remove(p_fuzz_flac);

    const auto p_fuzz_mp3 = write_temp_bytes("fuzz.mp3", fuzz);
    sb_open_file(eng, p_fuzz_mp3.string().c_str());
    fs::remove(p_fuzz_mp3);
  }

  // 4. NaN / Inf / out-of-bounds DSP & volume injection safety
  SbDspSettings dsp{};
  dsp.bypass = 0;
  dsp.preamp_db = std::numeric_limits<double>::quiet_NaN();
  dsp.balance = std::numeric_limits<double>::infinity();
  dsp.crossfeed_enabled = 1;
  dsp.limiter_enabled = 1;
  dsp.band_count = 9999; // Out of array bounds if unchecked!
  for (int i = 0; i < 32; ++i) {
    dsp.bands[i].frequency_hz = (i % 2 == 0) ? -1000.0 : std::numeric_limits<double>::quiet_NaN();
    dsp.bands[i].gain_db = std::numeric_limits<double>::infinity();
    dsp.bands[i].q = 0.0;
    dsp.bands[i].filter_type = -99;
    dsp.bands[i].enabled = 1;
  }
  sb_set_dsp_settings(eng, &dsp);
  sb_set_volume(eng, std::numeric_limits<double>::quiet_NaN());

  // 5. Integer overflow seek & boundary read tap
  failures += !check(sb_seek_ms(eng, std::numeric_limits<uint64_t>::max()) == -1,
                     "reject overflow seek on inactive decoder");
  std::vector<float> tap(32768, 0.0f);
  const int32_t read_tap = sb_read_pcm_tap(eng, tap.data(), 100000);
  failures += !check(read_tap >= 0 && read_tap <= 16384, "clamped PCM tap read");
  for (float s : tap) {
    failures += !check(std::isfinite(s), "tap contains finite values");
  }

  SbEngineTelemetry tel{};
  sb_get_telemetry(eng, &tel);
  SbSignalPathReport rep{};
  sb_get_signal_path(eng, &rep);

  sb_engine_destroy(eng);

  if (failures == 0) {
    std::printf("All native C++ security & fuzz tests passed.\n");
    return 0;
  }
  return 1;
}
