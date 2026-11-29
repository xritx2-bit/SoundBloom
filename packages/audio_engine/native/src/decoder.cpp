#include "decoder.hpp"

#define DR_FLAC_IMPLEMENTATION
#include "dr_flac.h"

#define DR_WAV_IMPLEMENTATION
#include "dr_wav.h"

#define DR_MP3_IMPLEMENTATION
#include "dr_mp3.h"

#include <windows.h>
#include <mfapi.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <wrl/client.h>

#include <algorithm>
#include <cctype>
#include <cstring>
#include <vector>

namespace soundbloom {
namespace {

std::wstring utf8_to_wide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  std::wstring wide(static_cast<size_t>(len > 0 ? len - 1 : 0), L'\0');
  if (len > 1) {
    MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, wide.data(), len);
  }
  return wide;
}

std::string lower_extension(const std::string& path) {
  auto dot = path.find_last_of('.');
  if (dot == std::string::npos) return {};
  std::string ext = path.substr(dot);
  for (char& c : ext) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
  return ext;
}

void downmix_to_stereo_f64(const float* src, double* dst, uint64_t frames, uint16_t channels) {
  for (uint64_t i = 0; i < frames; ++i) {
    if (channels == 1) {
      const double s = static_cast<double>(src[i]);
      dst[i * 2] = s;
      dst[i * 2 + 1] = s;
    } else {
      dst[i * 2] = static_cast<double>(src[i * channels]);
      dst[i * 2 + 1] = static_cast<double>(src[i * channels + 1]);
    }
  }
}

class FlacDecoder final : public AudioDecoder {
 public:
  explicit FlacDecoder(drflac* handle) : handle_(handle) {
    info_.codec = "FLAC";
    info_.sample_rate_hz = handle_->sampleRate;
    info_.bit_depth = handle_->bitsPerSample;
    info_.channels = handle_->channels;
    info_.is_lossless = true;
    info_.total_frames = handle_->totalPCMFrameCount;
    info_.duration_ms = info_.sample_rate_hz > 0
                            ? (info_.total_frames * 1000ULL) / info_.sample_rate_hz
                            : 0;
  }

  ~FlacDecoder() override {
    if (handle_) drflac_close(handle_);
  }

  const DecodedAudioInfo& info() const override { return info_; }

  uint64_t read_frames_f64(double* out_stereo, uint64_t frame_count) override {
    if (!handle_ || frame_count == 0) return 0;
    scratch_i32_.resize(static_cast<size_t>(frame_count * handle_->channels));
    const uint64_t read = drflac_read_pcm_frames_s32(handle_, frame_count, scratch_i32_.data());
    constexpr double inv_i32 = 1.0 / 2147483648.0;
    for (uint64_t i = 0; i < read; ++i) {
      if (handle_->channels == 1) {
        const double s = static_cast<double>(scratch_i32_[i]) * inv_i32;
        out_stereo[i * 2] = s;
        out_stereo[i * 2 + 1] = s;
      } else {
        out_stereo[i * 2] = static_cast<double>(scratch_i32_[i * handle_->channels]) * inv_i32;
        out_stereo[i * 2 + 1] = static_cast<double>(scratch_i32_[i * handle_->channels + 1]) * inv_i32;
      }
    }
    return read;
  }

  bool seek_frame(uint64_t frame_index) override {
    return handle_ && drflac_seek_to_pcm_frame(handle_, frame_index) == DRFLAC_TRUE;
  }

 private:
  drflac* handle_;
  DecodedAudioInfo info_;
  std::vector<int32_t> scratch_i32_;
};

class WavDecoder final : public AudioDecoder {
 public:
  explicit WavDecoder(drwav wav) : wav_(wav) {
    info_.codec = "WAV";
    info_.sample_rate_hz = wav_.sampleRate;
    info_.bit_depth = wav_.bitsPerSample;
    info_.channels = wav_.channels;
    info_.is_lossless = true;
    info_.total_frames = wav_.totalPCMFrameCount;
    info_.duration_ms = info_.sample_rate_hz > 0
                            ? (info_.total_frames * 1000ULL) / info_.sample_rate_hz
                            : 0;
  }

  ~WavDecoder() override { drwav_uninit(&wav_); }

  const DecodedAudioInfo& info() const override { return info_; }

  uint64_t read_frames_f64(double* out_stereo, uint64_t frame_count) override {
    scratch_i32_.resize(static_cast<size_t>(frame_count * wav_.channels));
    const uint64_t read = drwav_read_pcm_frames_s32(&wav_, frame_count, scratch_i32_.data());
    constexpr double inv_i32 = 1.0 / 2147483648.0;
    for (uint64_t i = 0; i < read; ++i) {
      if (wav_.channels == 1) {
        const double s = static_cast<double>(scratch_i32_[i]) * inv_i32;
        out_stereo[i * 2] = s;
        out_stereo[i * 2 + 1] = s;
      } else {
        out_stereo[i * 2] = static_cast<double>(scratch_i32_[i * wav_.channels]) * inv_i32;
        out_stereo[i * 2 + 1] = static_cast<double>(scratch_i32_[i * wav_.channels + 1]) * inv_i32;
      }
    }
    return read;
  }

  bool seek_frame(uint64_t frame_index) override {
    return drwav_seek_to_pcm_frame(&wav_, frame_index) == DRWAV_TRUE;
  }

 private:
  drwav wav_;
  DecodedAudioInfo info_;
  std::vector<int32_t> scratch_i32_;
};

class Mp3Decoder final : public AudioDecoder {
 public:
  explicit Mp3Decoder(drmp3 mp3) : mp3_(mp3) {
    info_.codec = "MP3";
    info_.sample_rate_hz = mp3_.sampleRate;
    info_.bit_depth = 0;
    info_.channels = static_cast<uint16_t>(mp3_.channels);
    info_.is_lossless = false;
    info_.total_frames = drmp3_get_pcm_frame_count(&mp3_);
    info_.duration_ms = info_.sample_rate_hz > 0
                            ? (info_.total_frames * 1000ULL) / info_.sample_rate_hz
                            : 0;
  }

  ~Mp3Decoder() override { drmp3_uninit(&mp3_); }

  const DecodedAudioInfo& info() const override { return info_; }

  uint64_t read_frames_f64(double* out_stereo, uint64_t frame_count) override {
    scratch_f32_.resize(static_cast<size_t>(frame_count * mp3_.channels));
    const uint64_t read = drmp3_read_pcm_frames_f32(&mp3_, frame_count, scratch_f32_.data());
    downmix_to_stereo_f64(scratch_f32_.data(), out_stereo, read, static_cast<uint16_t>(mp3_.channels));
    return read;
  }

  bool seek_frame(uint64_t frame_index) override {
    return drmp3_seek_to_pcm_frame(&mp3_, frame_index) == DRMP3_TRUE;
  }

 private:
  drmp3 mp3_;
  DecodedAudioInfo info_;
  std::vector<float> scratch_f32_;
};

class MediaFoundationDecoder final : public AudioDecoder {
 public:
  static std::unique_ptr<MediaFoundationDecoder> open(const std::wstring& path,
                                                      const std::string& ext,
                                                      std::string& out_error) {
    HRESULT hr = MFStartup(MF_VERSION);
    if (FAILED(hr)) {
      out_error = "Media Foundation startup failed";
      return nullptr;
    }

    Microsoft::WRL::ComPtr<IMFSourceReader> reader;
    hr = MFCreateSourceReaderFromURL(path.c_str(), nullptr, &reader);
    if (FAILED(hr) || !reader) {
      MFShutdown();
      out_error = "Unable to open audio stream via Media Foundation";
      return nullptr;
    }

    constexpr DWORD kFirstAudioStream = static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM);
    constexpr DWORD kMediaSource = static_cast<DWORD>(MF_SOURCE_READER_MEDIASOURCE);

    Microsoft::WRL::ComPtr<IMFMediaType> native_type;
    reader->GetNativeMediaType(kFirstAudioStream, 0, &native_type);

    GUID subtype = GUID_NULL;
    UINT32 native_sr = 44100;
    UINT32 native_ch = 2;
    UINT32 native_bits = 16;
    if (native_type) {
      native_type->GetGUID(MF_MT_SUBTYPE, &subtype);
      native_type->GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, &native_sr);
      native_type->GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, &native_ch);
      native_type->GetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, &native_bits);
    }

    Microsoft::WRL::ComPtr<IMFMediaType> pcm_type;
    MFCreateMediaType(&pcm_type);
    pcm_type->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Audio);
    pcm_type->SetGUID(MF_MT_SUBTYPE, MFAudioFormat_Float);
    pcm_type->SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, native_sr);
    pcm_type->SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, native_ch);
    pcm_type->SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 32);

    hr = reader->SetCurrentMediaType(kFirstAudioStream, nullptr, pcm_type.Get());
    if (FAILED(hr)) {
      MFShutdown();
      out_error = "Media Foundation failed to configure PCM float output";
      return nullptr;
    }

    PROPVARIANT var;
    PropVariantInit(&var);
    uint64_t duration_ms = 0;
    if (SUCCEEDED(reader->GetPresentationAttribute(kMediaSource, MF_PD_DURATION, &var))) {
      duration_ms = static_cast<uint64_t>(var.uhVal.QuadPart / 10000ULL);
    }
    PropVariantClear(&var);

    DecodedAudioInfo info;
    info.is_lossless = (subtype == MFAudioFormat_ALAC || subtype == MFAudioFormat_FLAC ||
                        subtype == MFAudioFormat_PCM || ext == ".aiff" || ext == ".aif");
    if (subtype == MFAudioFormat_ALAC) info.codec = "ALAC";
    else if (subtype == MFAudioFormat_AAC) info.codec = "AAC";
    else if (subtype == MFAudioFormat_Opus) info.codec = "OPUS";
    else info.codec = ext.empty() ? "PCM" : ext.substr(1);
    info.sample_rate_hz = native_sr;
    info.bit_depth = info.is_lossless ? static_cast<uint16_t>(native_bits ? native_bits : 16) : 0;
    info.channels = static_cast<uint16_t>(native_ch);
    info.duration_ms = duration_ms;
    info.total_frames = (duration_ms * native_sr) / 1000ULL;

    return std::unique_ptr<MediaFoundationDecoder>(new MediaFoundationDecoder(reader, info));
  }

  ~MediaFoundationDecoder() override {
    reader_.Reset();
    MFShutdown();
  }

  const DecodedAudioInfo& info() const override { return info_; }

  uint64_t read_frames_f64(double* out_stereo, uint64_t frame_count) override {
    uint64_t filled = 0;
    while (filled < frame_count) {
      if (buffer_offset_ < buffer_f32_.size()) {
        const size_t avail_frames = (buffer_f32_.size() - buffer_offset_) / info_.channels;
        const size_t take = static_cast<size_t>(std::min<uint64_t>(avail_frames, frame_count - filled));
        downmix_to_stereo_f64(
            buffer_f32_.data() + buffer_offset_,
            out_stereo + filled * 2,
            take,
            info_.channels);
        buffer_offset_ += take * info_.channels;
        filled += take;
        continue;
      }

      buffer_f32_.clear();
      buffer_offset_ = 0;
      DWORD flags = 0;
      Microsoft::WRL::ComPtr<IMFSample> sample;
      HRESULT hr = reader_->ReadSample(
          static_cast<DWORD>(MF_SOURCE_READER_FIRST_AUDIO_STREAM), 0, nullptr, &flags, nullptr, &sample);
      if (FAILED(hr) || (flags & MF_SOURCE_READERF_ENDOFSTREAM) || !sample) {
        break;
      }

      Microsoft::WRL::ComPtr<IMFMediaBuffer> buf;
      sample->ConvertToContiguousBuffer(&buf);
      if (!buf) break;
      BYTE* ptr = nullptr;
      DWORD len = 0;
      if (SUCCEEDED(buf->Lock(&ptr, nullptr, &len)) && len > 0) {
        const size_t float_count = len / sizeof(float);
        buffer_f32_.resize(float_count);
        std::memcpy(buffer_f32_.data(), ptr, float_count * sizeof(float));
        buf->Unlock();
      }
    }
    return filled;
  }

  bool seek_frame(uint64_t frame_index) override {
    buffer_f32_.clear();
    buffer_offset_ = 0;
    if (info_.sample_rate_hz == 0) return false;
    PROPVARIANT var;
    PropVariantInit(&var);
    var.vt = VT_I8;
    var.hVal.QuadPart = static_cast<LONGLONG>((frame_index * 10000000ULL) / info_.sample_rate_hz);
    HRESULT hr = reader_->SetCurrentPosition(GUID_NULL, var);
    PropVariantClear(&var);
    return SUCCEEDED(hr);
  }

 private:
  MediaFoundationDecoder(Microsoft::WRL::ComPtr<IMFSourceReader> reader, DecodedAudioInfo info)
      : reader_(std::move(reader)), info_(std::move(info)) {}

  Microsoft::WRL::ComPtr<IMFSourceReader> reader_;
  DecodedAudioInfo info_;
  std::vector<float> buffer_f32_;
  size_t buffer_offset_ = 0;
};

}  // namespace

std::unique_ptr<AudioDecoder> open_audio_decoder(const std::string& utf8_path, std::string& out_error) {
  const std::wstring wpath = utf8_to_wide(utf8_path);
  const std::string ext = lower_extension(utf8_path);

  if (ext == ".flac") {
    if (drflac* f = drflac_open_file_w(wpath.c_str(), nullptr)) {
      return std::make_unique<FlacDecoder>(f);
    }
  } else if (ext == ".wav") {
    drwav w{};
    if (drwav_init_file_w(&w, wpath.c_str(), nullptr)) {
      return std::make_unique<WavDecoder>(w);
    }
  } else if (ext == ".mp3") {
    drmp3 m{};
    if (drmp3_init_file_w(&m, wpath.c_str(), nullptr)) {
      return std::make_unique<Mp3Decoder>(m);
    }
  }

  return MediaFoundationDecoder::open(wpath, ext, out_error);
}

}  // namespace soundbloom
