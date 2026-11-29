#include "wasapi_engine.hpp"

#include <windows.h>
#include <initguid.h>
#include <audioclient.h>
#include <avrt.h>
#include <propsys.h>
#include <functiondiscoverykeys_devpkey.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>

namespace soundbloom {
namespace {

std::string wide_to_utf8(const wchar_t* wstr) {
  if (!wstr) return {};
  int len = WideCharToMultiByte(CP_UTF8, 0, wstr, -1, nullptr, 0, nullptr, nullptr);
  std::string out(static_cast<size_t>(len > 0 ? len - 1 : 0), '\0');
  if (len > 1) {
    WideCharToMultiByte(CP_UTF8, 0, wstr, -1, out.data(), len, nullptr, nullptr);
  }
  return out;
}

std::wstring utf8_to_wide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  std::wstring wide(static_cast<size_t>(len > 0 ? len - 1 : 0), L'\0');
  if (len > 1) {
    MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, wide.data(), len);
  }
  return wide;
}

void copy_cstr(char* dst, size_t cap, const std::string& src) {
  if (cap == 0) return;
  const size_t n = std::min(cap - 1, src.size());
  std::memcpy(dst, src.data(), n);
  dst[n] = '\0';
}

int32_t detect_transport(IMMDevice* device) {
  Microsoft::WRL::ComPtr<IPropertyStore> props;
  if (FAILED(device->OpenPropertyStore(STGM_READ, &props)) || !props) {
    return SB_TRANSPORT_OTHER;
  }
  auto check_key = [&](const PROPERTYKEY& key, std::wstring& out) {
    PROPVARIANT var;
    PropVariantInit(&var);
    if (SUCCEEDED(props->GetValue(key, &var)) && var.vt == VT_LPWSTR && var.pwszVal) {
      out = var.pwszVal;
    }
    PropVariantClear(&var);
  };

  std::wstring enumerator_name;
  std::wstring friendly_name;
  std::wstring dev_desc;
  check_key(PKEY_Device_EnumeratorName, enumerator_name);
  check_key(PKEY_Device_FriendlyName, friendly_name);
  check_key(PKEY_Device_DeviceDesc, dev_desc);

  auto contains_ci = [](const std::wstring& haystack, const wchar_t* needle) {
    std::wstring lower = haystack;
    for (auto& ch : lower) ch = static_cast<wchar_t>(towlower(ch));
    return lower.find(needle) != std::wstring::npos;
  };

  if (contains_ci(enumerator_name, L"usb") ||
      contains_ci(friendly_name, L"usb") ||
      contains_ci(friendly_name, L"dac") ||
      contains_ci(dev_desc, L"usb")) {
    return SB_TRANSPORT_USB_DAC;
  }
  if (contains_ci(enumerator_name, L"bthenum") ||
      contains_ci(enumerator_name, L"bth") ||
      contains_ci(friendly_name, L"bluetooth")) {
    return SB_TRANSPORT_BLUETOOTH;
  }
  if (contains_ci(enumerator_name, L"hdaudio") ||
      contains_ci(friendly_name, L"realtek") ||
      contains_ci(friendly_name, L"speaker")) {
    return SB_TRANSPORT_BUILTIN;
  }
  return SB_TRANSPORT_OTHER;
}

std::string get_device_friendly_name(IMMDevice* device) {
  Microsoft::WRL::ComPtr<IPropertyStore> props;
  if (FAILED(device->OpenPropertyStore(STGM_READ, &props)) || !props) {
    return "Windows Audio Endpoint";
  }
  PROPVARIANT var;
  PropVariantInit(&var);
  std::string name = "Windows Audio Endpoint";
  if (SUCCEEDED(props->GetValue(PKEY_Device_FriendlyName, &var)) && var.vt == VT_LPWSTR && var.pwszVal) {
    name = wide_to_utf8(var.pwszVal);
  }
  PropVariantClear(&var);
  return name;
}

WAVEFORMATEXTENSIBLE make_pcm_format(uint32_t sample_rate, uint16_t channels, uint16_t bits, bool is_float) {
  WAVEFORMATEXTENSIBLE fmt{};
  fmt.Format.wFormatTag = WAVE_FORMAT_EXTENSIBLE;
  fmt.Format.nChannels = channels;
  fmt.Format.nSamplesPerSec = sample_rate;
  const uint16_t container_bytes = (bits == 24 || bits == 32) ? 4 : 2;
  fmt.Format.wBitsPerSample = container_bytes * 8;
  fmt.Format.nBlockAlign = channels * container_bytes;
  fmt.Format.nAvgBytesPerSec = sample_rate * fmt.Format.nBlockAlign;
  fmt.Format.cbSize = sizeof(WAVEFORMATEXTENSIBLE) - sizeof(WAVEFORMATEX);
  fmt.Samples.wValidBitsPerSample = is_float ? 32 : (bits == 24 ? 24 : fmt.Format.wBitsPerSample);
  fmt.dwChannelMask = (channels == 1) ? SPEAKER_FRONT_CENTER : (SPEAKER_FRONT_LEFT | SPEAKER_FRONT_RIGHT);
  fmt.SubFormat = is_float ? KSDATAFORMAT_SUBTYPE_IEEE_FLOAT : KSDATAFORMAT_SUBTYPE_PCM;
  return fmt;
}

class DeviceNotificationClient final : public IMMNotificationClient {
 public:
  explicit DeviceNotificationClient(WasapiEngine* owner) : owner_(owner) {}

  ULONG STDMETHODCALLTYPE AddRef() override { return ++ref_count_; }
  ULONG STDMETHODCALLTYPE Release() override {
    ULONG c = --ref_count_;
    if (c == 0) delete this;
    return c;
  }
  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void** ppv) override {
    if (riid == __uuidof(IUnknown) || riid == __uuidof(IMMNotificationClient)) {
      *ppv = static_cast<IMMNotificationClient*>(this);
      AddRef();
      return S_OK;
    }
    *ppv = nullptr;
    return E_NOINTERFACE;
  }

  HRESULT STDMETHODCALLTYPE OnDeviceStateChanged(LPCWSTR pwstrDeviceId, DWORD dwNewState) override {
    if (dwNewState != DEVICE_STATE_ACTIVE && pwstrDeviceId) {
      owner_->on_device_disconnected(pwstrDeviceId);
    }
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE OnDeviceRemoved(LPCWSTR pwstrDeviceId) override {
    if (pwstrDeviceId) owner_->on_device_disconnected(pwstrDeviceId);
    return S_OK;
  }
  HRESULT STDMETHODCALLTYPE OnDeviceAdded(LPCWSTR) override { return S_OK; }
  HRESULT STDMETHODCALLTYPE OnDefaultDeviceChanged(EDataFlow, ERole, LPCWSTR) override { return S_OK; }
  HRESULT STDMETHODCALLTYPE OnPropertyValueChanged(LPCWSTR, const PROPERTYKEY) override { return S_OK; }

 private:
  WasapiEngine* owner_;
  std::atomic<ULONG> ref_count_{1};
};

}  // namespace

WasapiEngine::WasapiEngine() : tap_ring_(kTapCapacityFrames * 2, 0.0f) {
  CoInitializeEx(nullptr, COINIT_MULTITHREADED);
}

WasapiEngine::~WasapiEngine() {
  stop_render_thread();
  CoUninitialize();
}

void WasapiEngine::on_device_disconnected(const std::wstring& device_id) {
  const std::string utf8 = wide_to_utf8(device_id.c_str());
  std::lock_guard<std::mutex> lock(state_mutex_);
  if (selected_device_id_.empty() || selected_device_id_ == utf8) {
    // Fallback to Windows default device automatically on USB DAC unplug
    selected_device_id_.clear();
    device_dirty_ = true;
  }
}

int32_t WasapiEngine::enumerate_devices(SbDeviceInfo* out_devices, int32_t max_count) {
  if (!out_devices || max_count <= 0) return 0;

  Microsoft::WRL::ComPtr<IMMDeviceEnumerator> enumerator;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&enumerator))) ||
      !enumerator) {
    return 0;
  }

  std::string default_id;
  Microsoft::WRL::ComPtr<IMMDevice> def_dev;
  if (SUCCEEDED(enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia, &def_dev)) && def_dev) {
    LPWSTR wid = nullptr;
    if (SUCCEEDED(def_dev->GetId(&wid)) && wid) {
      default_id = wide_to_utf8(wid);
      CoTaskMemFree(wid);
    }
  }

  Microsoft::WRL::ComPtr<IMMDeviceCollection> col;
  if (FAILED(enumerator->EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE, &col)) || !col) {
    return 0;
  }

  UINT count = 0;
  col->GetCount(&count);
  int32_t written = 0;
  for (UINT i = 0; i < count && written < max_count; ++i) {
    Microsoft::WRL::ComPtr<IMMDevice> dev;
    if (FAILED(col->Item(i, &dev)) || !dev) continue;

    LPWSTR wid = nullptr;
    std::string id;
    if (SUCCEEDED(dev->GetId(&wid)) && wid) {
      id = wide_to_utf8(wid);
      CoTaskMemFree(wid);
    }

    SbDeviceInfo info{};
    copy_cstr(info.id, sizeof(info.id), id);
    copy_cstr(info.name, sizeof(info.name), get_device_friendly_name(dev.Get()));
    info.transport_type = detect_transport(dev.Get());
    info.is_default = (id == default_id) ? 1 : 0;

    Microsoft::WRL::ComPtr<IAudioClient> client;
    if (SUCCEEDED(dev->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, &client)) && client) {
      bool any_excl = false;
      for (uint32_t sr : {44100u, 48000u, 96000u}) {
        for (uint16_t bd : {uint16_t(16), uint16_t(24), uint16_t(32)}) {
          auto test_fmt = make_pcm_format(sr, 2, bd, false);
          if (client->IsFormatSupported(AUDCLNT_SHAREMODE_EXCLUSIVE, &test_fmt.Format, nullptr) == S_OK) {
            any_excl = true;
            break;
          }
        }
        if (any_excl) break;
      }
      info.supports_exclusive = any_excl ? 1 : 0;
    }

    out_devices[written++] = info;
  }
  return written;
}

int32_t WasapiEngine::probe_device_capabilities(const char* device_id, SbDeviceCapabilities* out_caps) {
  if (!out_caps) return -1;
  std::memset(out_caps, 0, sizeof(*out_caps));

  Microsoft::WRL::ComPtr<IMMDeviceEnumerator> enumerator;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&enumerator))) ||
      !enumerator) {
    return -1;
  }

  Microsoft::WRL::ComPtr<IMMDevice> dev;
  if (device_id && device_id[0] != '\0') {
    const std::wstring wid = utf8_to_wide(device_id);
    if (FAILED(enumerator->GetDevice(wid.c_str(), &dev))) {
      return -1;
    }
  } else {
    if (FAILED(enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia, &dev))) {
      return -1;
    }
  }
  if (!dev) return -1;

  LPWSTR wid = nullptr;
  std::string resolved_id;
  if (SUCCEEDED(dev->GetId(&wid)) && wid) {
    resolved_id = wide_to_utf8(wid);
    CoTaskMemFree(wid);
  }
  copy_cstr(out_caps->id, sizeof(out_caps->id), resolved_id);
  copy_cstr(out_caps->name, sizeof(out_caps->name), get_device_friendly_name(dev.Get()));
  out_caps->transport_type = detect_transport(dev.Get());

  Microsoft::WRL::ComPtr<IAudioClient> client;
  if (FAILED(dev->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, &client)) || !client) {
    return -1;
  }

  WAVEFORMATEX* mix_fmt = nullptr;
  if (SUCCEEDED(client->GetMixFormat(&mix_fmt)) && mix_fmt) {
    out_caps->shared_mix_sample_rate_hz = static_cast<int32_t>(mix_fmt->nSamplesPerSec);
    out_caps->shared_mix_bit_depth = static_cast<int32_t>(mix_fmt->wBitsPerSample);
    CoTaskMemFree(mix_fmt);
  }

  constexpr uint32_t kProbeRates[] = {44100, 48000, 88200, 96000, 176400, 192000, 352800, 384000};
  constexpr uint16_t kProbeBits[] = {16, 24, 32};

  bool bit_found[3] = {false, false, false};
  for (uint32_t sr : kProbeRates) {
    bool rate_ok = false;
    for (int bi = 0; bi < 3; ++bi) {
      auto fmt = make_pcm_format(sr, 2, kProbeBits[bi], false);
      if (client->IsFormatSupported(AUDCLNT_SHAREMODE_EXCLUSIVE, &fmt.Format, nullptr) == S_OK) {
        rate_ok = true;
        bit_found[bi] = true;
        out_caps->exclusive_supported = 1;
      }
    }
    if (rate_ok && out_caps->supported_rate_count < 8) {
      out_caps->supported_rates_hz[out_caps->supported_rate_count++] = static_cast<int32_t>(sr);
    }
  }
  for (int bi = 0; bi < 3; ++bi) {
    if (bit_found[bi] && out_caps->supported_bit_depth_count < 4) {
      out_caps->supported_bit_depths[out_caps->supported_bit_depth_count++] = kProbeBits[bi];
    }
  }
  return 0;
}

int32_t WasapiEngine::set_output_device(const char* device_id) {
  std::lock_guard<std::mutex> lock(state_mutex_);
  selected_device_id_ = device_id ? device_id : "";
  device_dirty_ = true;
  return 0;
}

int32_t WasapiEngine::set_output_mode(int32_t mode, int32_t bit_perfect_requested) {
  requested_mode_ = (mode == SB_OUTPUT_EXCLUSIVE) ? SB_OUTPUT_EXCLUSIVE : SB_OUTPUT_SHARED;
  bit_perfect_requested_ = (bit_perfect_requested != 0);
  device_dirty_ = true;
  return 0;
}

void WasapiEngine::set_dsp_settings(const SbDspSettings& settings) {
  std::lock_guard<std::mutex> lock(state_mutex_);
  dsp_settings_ = settings;
  if (active_decoder_) {
    dsp_.configure(dsp_settings_, active_decoder_->info().sample_rate_hz);
  }
}

void WasapiEngine::set_volume(double volume) {
  if (!std::isfinite(volume)) return;
  volume_ = std::clamp(volume, 0.0, 1.0);
}

int32_t WasapiEngine::open_file(const char* utf8_path) {
  if (!utf8_path) return -1;
  std::string err;
  auto dec = open_audio_decoder(utf8_path, err);
  if (!dec) {
    std::lock_guard<std::mutex> lock(state_mutex_);
    last_error_ = err.empty() ? "Failed to decode audio file" : err;
    transport_state_ = SB_STATE_ERROR;
    return -1;
  }

  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    active_decoder_ = std::move(dec);
    next_decoder_.reset();
    frames_consumed_ = 0;
    last_error_.clear();
    dsp_.configure(dsp_settings_, active_decoder_->info().sample_rate_hz);
    device_dirty_ = true;
  }
  return 0;
}

int32_t WasapiEngine::queue_next_file(const char* utf8_path) {
  if (!utf8_path) return -1;
  std::string err;
  auto dec = open_audio_decoder(utf8_path, err);
  if (!dec) return -1;
  std::lock_guard<std::mutex> lock(state_mutex_);
  next_decoder_ = std::move(dec);
  return 0;
}

int32_t WasapiEngine::play() {
  {
    std::lock_guard<std::mutex> lock(state_mutex_);
    if (!active_decoder_) return -1;
  }
  transport_state_ = SB_STATE_PLAYING;
  if (!thread_running_.exchange(true)) {
    render_thread_ = std::thread(&WasapiEngine::render_thread_main, this);
  }
  return 0;
}

int32_t WasapiEngine::pause() {
  transport_state_ = SB_STATE_PAUSED;
  return 0;
}

int32_t WasapiEngine::stop() {
  stop_render_thread();
  std::lock_guard<std::mutex> lock(state_mutex_);
  if (active_decoder_) {
    active_decoder_->seek_frame(0);
  }
  frames_consumed_ = 0;
  transport_state_ = SB_STATE_STOPPED;
  return 0;
}

int32_t WasapiEngine::seek_ms(uint64_t position_ms) {
  std::lock_guard<std::mutex> lock(state_mutex_);
  if (!active_decoder_) return -1;
  const uint32_t sr = active_decoder_->info().sample_rate_hz;
  if (sr == 0) return -1;
  const uint64_t whole_sec = position_ms / 1000ULL;
  const uint64_t rem_ms = position_ms % 1000ULL;
  if (whole_sec > (std::numeric_limits<uint64_t>::max() / sr) - 1) {
    return -1;
  }
  uint64_t target_frame = whole_sec * sr + (rem_ms * sr) / 1000ULL;
  if (active_decoder_->info().total_frames > 0) {
    target_frame = std::min(target_frame, active_decoder_->info().total_frames);
  }
  if (!active_decoder_->seek_frame(target_frame)) return -1;
  frames_consumed_ = target_frame;
  return 0;
}

void WasapiEngine::stop_render_thread() {
  thread_running_ = false;
  if (render_thread_.joinable()) {
    render_thread_.join();
  }
}

void WasapiEngine::push_pcm_tap(const double* stereo, uint64_t frames) {
  size_t w = tap_write_pos_.load(std::memory_order_relaxed);
  float pl = 0.0f;
  float pr = 0.0f;
  for (uint64_t i = 0; i < frames; ++i) {
    const float l = static_cast<float>(stereo[i * 2]);
    const float r = static_cast<float>(stereo[i * 2 + 1]);
    pl = std::max(pl, std::abs(l));
    pr = std::max(pr, std::abs(r));
    const size_t idx = (w % kTapCapacityFrames) * 2;
    tap_ring_[idx] = l;
    tap_ring_[idx + 1] = r;
    ++w;
  }
  tap_write_pos_.store(w, std::memory_order_release);
  peak_left_ = pl;
  peak_right_ = pr;
}

int32_t WasapiEngine::read_pcm_tap(float* out_interleaved_stereo, int32_t max_frames) {
  if (!out_interleaved_stereo || max_frames <= 0) return 0;
  const size_t clamped = static_cast<size_t>(std::min<int32_t>(max_frames, 16384));
  const size_t take = std::min<size_t>(clamped, kTapCapacityFrames);
  const size_t w = tap_write_pos_.load(std::memory_order_acquire);
  const size_t start = (w >= take) ? (w - take) : 0;
  for (size_t i = 0; i < take; ++i) {
    const size_t idx = ((start + i) % kTapCapacityFrames) * 2;
    out_interleaved_stereo[i * 2] = tap_ring_[idx];
    out_interleaved_stereo[i * 2 + 1] = tap_ring_[idx + 1];
  }
  return static_cast<int32_t>(take);
}

void WasapiEngine::get_telemetry(SbEngineTelemetry* out_telemetry) {
  if (!out_telemetry) return;
  std::lock_guard<std::mutex> lock(state_mutex_);
  out_telemetry->state = transport_state_.load();
  out_telemetry->frames_consumed = frames_consumed_.load();
  out_telemetry->sample_rate_hz = active_decoder_ ? static_cast<int32_t>(active_decoder_->info().sample_rate_hz) : 0;
  out_telemetry->duration_ms = active_decoder_ ? active_decoder_->info().duration_ms : 0;
  out_telemetry->output_latency_ms = output_latency_ms_.load();
  out_telemetry->peak_left = peak_left_.load();
  out_telemetry->peak_right = peak_right_.load();
  copy_cstr(out_telemetry->last_error, sizeof(out_telemetry->last_error), last_error_);
}

void WasapiEngine::get_signal_path(SbSignalPathReport* out_report) {
  if (!out_report) return;
  std::lock_guard<std::mutex> lock(state_mutex_);
  std::memset(out_report, 0, sizeof(*out_report));

  bool src_lossless = false;
  uint32_t src_sr = 0;
  uint16_t src_bits = 0;
  if (active_decoder_) {
    const auto& info = active_decoder_->info();
    copy_cstr(out_report->source_codec, sizeof(out_report->source_codec), info.codec);
    src_sr = info.sample_rate_hz;
    src_bits = info.bit_depth;
    src_lossless = info.is_lossless;
    out_report->source_sample_rate_hz = static_cast<int32_t>(src_sr);
    out_report->source_bit_depth = static_cast<int32_t>(src_bits);
    out_report->source_channels = static_cast<int32_t>(info.channels);
    out_report->source_is_lossless = src_lossless ? 1 : 0;
  }

  copy_cstr(out_report->output_device_name, sizeof(out_report->output_device_name), active_device_name_);
  out_report->active_mode = active_mode_.load();
  out_report->output_sample_rate_hz = output_sample_rate_hz_.load();
  out_report->output_bit_depth = output_bit_depth_.load();
  const bool dsp_bypass = dsp_.is_bypassed() || bit_perfect_requested_.load();
  out_report->dsp_bypassed = dsp_bypass ? 1 : 0;
  out_report->resampling_active = resampling_active_.load() ? 1 : 0;
  out_report->hardware_confirmed_exclusive = hardware_confirmed_exclusive_.load() ? 1 : 0;

  const bool verified = src_lossless &&
                        out_report->active_mode == SB_OUTPUT_EXCLUSIVE &&
                        out_report->hardware_confirmed_exclusive == 1 &&
                        dsp_bypass &&
                        out_report->resampling_active == 0 &&
                        bit_perfect_requested_.load() &&
                        out_report->output_sample_rate_hz == static_cast<int32_t>(src_sr) &&
                        (src_bits == 0 || out_report->output_bit_depth >= static_cast<int32_t>(src_bits));
  out_report->bit_perfect_verified = verified ? 1 : 0;
}

void WasapiEngine::render_thread_main() {
  CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  DWORD task_index = 0;
  HANDLE mmcss = AvSetMmThreadCharacteristicsW(L"Pro Audio", &task_index);

  Microsoft::WRL::ComPtr<IMMDeviceEnumerator> enumerator;
  CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&enumerator));
  DeviceNotificationClient* notifier = nullptr;
  if (enumerator) {
    notifier = new DeviceNotificationClient(this);
    enumerator->RegisterEndpointNotificationCallback(notifier);
  }

  while (thread_running_) {
    if (!enumerator) {
      std::this_thread::sleep_for(std::chrono::milliseconds(50));
      continue;
    }

    device_dirty_ = false;
    std::string target_id;
    uint32_t source_sr = 48000;
    uint16_t source_bits = 24;
    {
      std::lock_guard<std::mutex> lock(state_mutex_);
      target_id = selected_device_id_;
      if (active_decoder_) {
        source_sr = active_decoder_->info().sample_rate_hz;
        source_bits = active_decoder_->info().bit_depth ? active_decoder_->info().bit_depth : 24;
      }
    }

    Microsoft::WRL::ComPtr<IMMDevice> device;
    if (!target_id.empty()) {
      const std::wstring wid = utf8_to_wide(target_id);
      if (FAILED(enumerator->GetDevice(wid.c_str(), &device))) {
        device.Reset();
      }
    }
    if (!device) {
      enumerator->GetDefaultAudioEndpoint(eRender, eMultimedia, &device);
    }
    if (!device) {
      std::this_thread::sleep_for(std::chrono::milliseconds(100));
      continue;
    }

    {
      std::lock_guard<std::mutex> lock(state_mutex_);
      active_device_name_ = get_device_friendly_name(device.Get());
    }

    Microsoft::WRL::ComPtr<IAudioClient> client;
    if (FAILED(device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, &client)) || !client) {
      std::this_thread::sleep_for(std::chrono::milliseconds(100));
      continue;
    }

    bool use_exclusive = (requested_mode_.load() == SB_OUTPUT_EXCLUSIVE);
    WAVEFORMATEXTENSIBLE chosen_fmt{};
    bool exclusive_ok = false;
    bool out_is_float = false;

    if (use_exclusive) {
      for (uint16_t try_bits : {source_bits, static_cast<uint16_t>(32), static_cast<uint16_t>(24), static_cast<uint16_t>(16)}) {
        if (try_bits == 0) continue;
        auto candidate = make_pcm_format(source_sr, 2, try_bits, false);
        if (client->IsFormatSupported(AUDCLNT_SHAREMODE_EXCLUSIVE, &candidate.Format, nullptr) == S_OK) {
          chosen_fmt = candidate;
          exclusive_ok = true;
          output_bit_depth_ = try_bits;
          break;
        }
      }
    }

    REFERENCE_TIME buffer_duration = 400000; // 40 ms
    HANDLE event_handle = CreateEventW(nullptr, FALSE, FALSE, nullptr);
    HRESULT init_hr = E_FAIL;

    if (exclusive_ok) {
      REFERENCE_TIME min_period = 0;
      client->GetDevicePeriod(nullptr, &min_period);
      buffer_duration = std::max<REFERENCE_TIME>(min_period, 200000);
      init_hr = client->Initialize(
          AUDCLNT_SHAREMODE_EXCLUSIVE,
          AUDCLNT_STREAMFLAGS_EVENTCALLBACK,
          buffer_duration,
          buffer_duration,
          &chosen_fmt.Format,
          nullptr);
      if (init_hr == AUDCLNT_E_BUFFER_SIZE_NOT_ALIGNED) {
        UINT32 aligned_frames = 0;
        client->GetBufferSize(&aligned_frames);
        buffer_duration = static_cast<REFERENCE_TIME>(
            (10000000.0 * aligned_frames / chosen_fmt.Format.nSamplesPerSec) + 0.5);
        client.Reset();
        device->Activate(__uuidof(IAudioClient), CLSCTX_ALL, nullptr, &client);
        init_hr = client->Initialize(
            AUDCLNT_SHAREMODE_EXCLUSIVE,
            AUDCLNT_STREAMFLAGS_EVENTCALLBACK,
            buffer_duration,
            buffer_duration,
            &chosen_fmt.Format,
            nullptr);
      }
    }

    if (FAILED(init_hr)) {
      // Reliable fallback to WASAPI Shared Mode
      exclusive_ok = false;
      WAVEFORMATEX* mix_fmt = nullptr;
      if (SUCCEEDED(client->GetMixFormat(&mix_fmt)) && mix_fmt) {
        std::memcpy(&chosen_fmt.Format, mix_fmt, std::min<size_t>(sizeof(WAVEFORMATEXTENSIBLE), sizeof(WAVEFORMATEX) + mix_fmt->cbSize));
        CoTaskMemFree(mix_fmt);
        out_is_float = true;
        output_bit_depth_ = 32;
        init_hr = client->Initialize(
            AUDCLNT_SHAREMODE_SHARED,
            AUDCLNT_STREAMFLAGS_EVENTCALLBACK,
            buffer_duration,
            0,
            &chosen_fmt.Format,
            nullptr);
      }
    }

    if (FAILED(init_hr) || FAILED(client->SetEventHandle(event_handle))) {
      if (event_handle) CloseHandle(event_handle);
      std::this_thread::sleep_for(std::chrono::milliseconds(100));
      continue;
    }

    UINT32 buffer_frames = 0;
    client->GetBufferSize(&buffer_frames);
    Microsoft::WRL::ComPtr<IAudioRenderClient> render;
    client->GetService(IID_PPV_ARGS(&render));
    if (!render) {
      CloseHandle(event_handle);
      continue;
    }

    const uint32_t out_sr = chosen_fmt.Format.nSamplesPerSec;
    active_mode_ = exclusive_ok ? SB_OUTPUT_EXCLUSIVE : SB_OUTPUT_SHARED;
    hardware_confirmed_exclusive_ = exclusive_ok;
    output_sample_rate_hz_ = static_cast<int32_t>(out_sr);
    resampling_active_ = (out_sr != source_sr);
    output_latency_ms_ = (out_sr > 0) ? (1000.0 * buffer_frames / out_sr) : 0.0;

    client->Start();
    std::vector<double> decoded_buf;
    std::vector<double> resampled_buf;

    while (thread_running_ && !device_dirty_) {
      DWORD wait_res = WaitForSingleObject(event_handle, 100);
      if (wait_res != WAIT_OBJECT_0 && wait_res != WAIT_TIMEOUT) break;

      UINT32 padding = 0;
      if (!exclusive_ok) {
        if (FAILED(client->GetCurrentPadding(&padding))) {
          device_dirty_ = true;
          break;
        }
      }
      const UINT32 avail = exclusive_ok ? buffer_frames : (buffer_frames - padding);
      if (avail == 0) continue;

      BYTE* out_ptr = nullptr;
      if (FAILED(render->GetBuffer(avail, &out_ptr)) || !out_ptr) {
        device_dirty_ = true;
        break;
      }

      if (transport_state_.load() != SB_STATE_PLAYING) {
        std::memset(out_ptr, 0, avail * chosen_fmt.Format.nBlockAlign);
        render->ReleaseBuffer(avail, AUDCLNT_BUFFERFLAGS_SILENT);
        continue;
      }

      decoded_buf.resize(avail * 2);
      resampled_buf.resize(avail * 2);
      uint64_t frames_read = 0;
      uint32_t cur_sr = out_sr;
      bool bit_perfect_now = false;

      {
        std::lock_guard<std::mutex> lock(state_mutex_);
        if (active_decoder_) {
          cur_sr = active_decoder_->info().sample_rate_hz;
          resampling_active_ = (cur_sr != out_sr);

          const uint64_t need_src = resampling_active_
              ? std::max<uint64_t>(1, static_cast<uint64_t>((static_cast<double>(avail) * cur_sr) / out_sr) + 2)
              : avail;
          decoded_buf.resize(need_src * 2);
          frames_read = active_decoder_->read_frames_f64(decoded_buf.data(), need_src);

          // Gapless handoff when track finishes
          if (frames_read < need_src && next_decoder_) {
            active_decoder_ = std::move(next_decoder_);
            dsp_.configure(dsp_settings_, active_decoder_->info().sample_rate_hz);
            frames_consumed_ = 0;
            const uint64_t rem = need_src - frames_read;
            frames_read += active_decoder_->read_frames_f64(decoded_buf.data() + frames_read * 2, rem);
          }

          if (frames_read == 0) {
            transport_state_ = SB_STATE_STOPPED;
          } else {
            frames_consumed_ += frames_read;
            bit_perfect_now = active_decoder_->info().is_lossless &&
                              exclusive_ok &&
                              bit_perfect_requested_.load() &&
                              dsp_.is_bypassed() &&
                              !resampling_active_;

            if (!bit_perfect_now) {
              dsp_.process_stereo_f64(decoded_buf.data(), frames_read);
            }
          }
        }
      }

      if (frames_read == 0) {
        std::memset(out_ptr, 0, avail * chosen_fmt.Format.nBlockAlign);
        render->ReleaseBuffer(avail, AUDCLNT_BUFFERFLAGS_SILENT);
        continue;
      }

      if (resampling_active_ && frames_read > 1) {
        const double ratio = static_cast<double>(frames_read - 1) / static_cast<double>(avail);
        for (UINT32 i = 0; i < avail; ++i) {
          const double pos = i * ratio;
          const size_t idx0 = static_cast<size_t>(pos);
          const size_t idx1 = std::min(idx0 + 1, static_cast<size_t>(frames_read - 1));
          const double frac = pos - static_cast<double>(idx0);
          resampled_buf[i * 2] = decoded_buf[idx0 * 2] * (1.0 - frac) + decoded_buf[idx1 * 2] * frac;
          resampled_buf[i * 2 + 1] = decoded_buf[idx0 * 2 + 1] * (1.0 - frac) + decoded_buf[idx1 * 2 + 1] * frac;
        }
      } else {
        for (UINT32 i = 0; i < avail; ++i) {
          if (i < frames_read) {
            resampled_buf[i * 2] = decoded_buf[i * 2];
            resampled_buf[i * 2 + 1] = decoded_buf[i * 2 + 1];
          } else {
            resampled_buf[i * 2] = 0.0;
            resampled_buf[i * 2 + 1] = 0.0;
          }
        }
      }

      const double vol = bit_perfect_now ? 1.0 : volume_.load();
      for (UINT32 i = 0; i < avail * 2; ++i) {
        resampled_buf[i] = std::clamp(resampled_buf[i] * vol, -1.0, 1.0);
      }
      push_pcm_tap(resampled_buf.data(), avail);

      if (out_is_float) {
        float* fdst = reinterpret_cast<float*>(out_ptr);
        for (UINT32 i = 0; i < avail * 2; ++i) {
          fdst[i] = static_cast<float>(resampled_buf[i]);
        }
      } else if (chosen_fmt.Format.wBitsPerSample == 16) {
        int16_t* idst = reinterpret_cast<int16_t*>(out_ptr);
        for (UINT32 i = 0; i < avail * 2; ++i) {
          idst[i] = static_cast<int16_t>(std::llround(resampled_buf[i] * 32767.0));
        }
      } else {
        int32_t* idst = reinterpret_cast<int32_t*>(out_ptr);
        for (UINT32 i = 0; i < avail * 2; ++i) {
          idst[i] = static_cast<int32_t>(std::llround(resampled_buf[i] * 2147483647.0));
        }
      }

      render->ReleaseBuffer(avail, 0);
    }

    client->Stop();
    CloseHandle(event_handle);
  }

  if (enumerator && notifier) {
    enumerator->UnregisterEndpointNotificationCallback(notifier);
    notifier->Release();
  }
  if (mmcss) AvRevertMmThreadCharacteristics(mmcss);
  CoUninitialize();
}

}  // namespace soundbloom
