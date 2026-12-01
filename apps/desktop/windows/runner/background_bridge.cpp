#include "background_bridge.h"

#include <commdlg.h>
#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>

#pragma comment(lib, "comdlg32.lib")
#include <roapi.h>
#include <shellapi.h>
#include <SystemMediaTransportControlsInterop.h>
#include <windows.media.h>
#include <windows.storage.h>
#include <windows.storage.streams.h>
#include <winstring.h>
#include <wrl/client.h>
#include <wrl/event.h>
#include <wrl/wrappers/corewrappers.h>

#include <algorithm>
#include <string>

#include "resource.h"

namespace {

constexpr UINT kTrayIconId = 1001;
constexpr UINT kWmTrayCallback = WM_APP + 101;
constexpr UINT kWmSmtcCommand = WM_APP + 102;
constexpr UINT_PTR kCleanExitTimerId = 9001;

constexpr UINT kMenuTrackHeader = 41001;
constexpr UINT kMenuShowWindow = 41002;
constexpr UINT kMenuPlayPause = 41003;
constexpr UINT kMenuNext = 41004;
constexpr UINT kMenuPrevious = 41005;
constexpr UINT kMenuExit = 41006;

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int needed = MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return std::wstring();
  std::wstring wide(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), wide.data(), needed);
  return wide;
}

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return std::string();
  const int needed = WideCharToMultiByte(
      CP_UTF8, 0, wide.c_str(), static_cast<int>(wide.size()), nullptr, 0, nullptr, nullptr);
  if (needed <= 0) return std::string();
  std::string utf8(static_cast<size_t>(needed), '\0');
  WideCharToMultiByte(
      CP_UTF8, 0, wide.c_str(), static_cast<int>(wide.size()), utf8.data(), needed, nullptr, nullptr);
  return utf8;
}

std::string LookupString(const flutter::EncodableMap& map, const char* key) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return std::string();
  if (const auto* s = std::get_if<std::string>(&it->second)) {
    return *s;
  }
  return std::string();
}

bool LookupBool(const flutter::EncodableMap& map, const char* key, bool fallback) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* b = std::get_if<bool>(&it->second)) {
    return *b;
  }
  return fallback;
}

int64_t LookupInt64(const flutter::EncodableMap& map, const char* key, int64_t fallback) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* i32 = std::get_if<int32_t>(&it->second)) {
    return static_cast<int64_t>(*i32);
  }
  if (const auto* i64 = std::get_if<int64_t>(&it->second)) {
    return *i64;
  }
  return fallback;
}

template <size_t N>
HRESULT MakeHString(const wchar_t (&str)[N], Microsoft::WRL::Wrappers::HStringReference* out) {
  *out = Microsoft::WRL::Wrappers::HStringReference(str);
  return S_OK;
}

HRESULT CreateHStringFromWide(const std::wstring& text, HSTRING* out) {
  return WindowsCreateString(
      text.c_str(), static_cast<UINT32>(text.size()), out);
}

}  // namespace

struct SoundBloomSmtcImpl {
  Microsoft::WRL::ComPtr<ABI::Windows::Media::ISystemMediaTransportControls> controls;
  Microsoft::WRL::ComPtr<ABI::Windows::Media::ISystemMediaTransportControls2> controls2;
  Microsoft::WRL::ComPtr<ABI::Windows::Media::ISystemMediaTransportControlsDisplayUpdater> updater;
  EventRegistrationToken button_token{};
  EventRegistrationToken seek_token{};
  bool button_registered = false;
  bool seek_registered = false;
  std::wstring last_artwork_path;
};

SoundBloomBackgroundBridge::SoundBloomBackgroundBridge(HWND hwnd) : hwnd_(hwnd) {
  RoInitialize(RO_INIT_SINGLETHREADED);
  SetupTrayIcon();
  InitSmtc();
  if (hwnd_) {
    power_notify_handle_ = RegisterPowerSettingNotification(
        hwnd_, &GUID_CONSOLE_DISPLAY_STATE, DEVICE_NOTIFY_WINDOW_HANDLE);
  }
}

SoundBloomBackgroundBridge::~SoundBloomBackgroundBridge() {
  Detach();
}

void SoundBloomBackgroundBridge::Detach() {
  if (power_notify_handle_) {
    UnregisterPowerSettingNotification(power_notify_handle_);
    power_notify_handle_ = nullptr;
  }
  if (hwnd_) {
    KillTimer(hwnd_, kCleanExitTimerId);
  }
  ShutdownSmtc();
  RemoveTrayIcon();
  channel_.reset();
  hwnd_ = nullptr;
}

void SoundBloomBackgroundBridge::AttachFlutterController(
    flutter::FlutterViewController* controller) {
  if (!controller || !controller->engine()) return;

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      controller->engine()->messenger(),
      "soundbloom/background",
      &flutter::StandardMethodCodec::GetInstance());

  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
        const std::string& method = call.method_name();
        if (method == "configure") {
          if (const auto* map = std::get_if<flutter::EncodableMap>(call.arguments())) {
            minimize_to_tray_ = LookupBool(*map, "minimizeToTray", minimize_to_tray_);
            close_to_tray_ = LookupBool(*map, "closeToTray", close_to_tray_);
          }
          result->Success();
          return;
        }
        if (method == "publishSession") {
          if (!call.arguments() || call.arguments()->IsNull()) {
            ClearSmtcMetadata();
          } else if (const auto* map = std::get_if<flutter::EncodableMap>(call.arguments())) {
            PublishSmtcMetadata(*map);
          }
          result->Success();
          return;
        }
        if (method == "showWindow") {
          ShowAndFocusWindow();
          result->Success();
          return;
        }
        if (method == "hideToTray") {
          HideToTray();
          result->Success();
          return;
        }
        if (method == "requestQuit") {
          result->Success();
          CompleteCleanExit();
          return;
        }
        if (method == "pickOpenFile") {
          std::string mode = "lyrics";
          if (const auto* map = std::get_if<flutter::EncodableMap>(call.arguments())) {
            const auto found = LookupString(*map, "mode");
            if (!found.empty()) mode = found;
          }
          wchar_t path_buf[MAX_PATH * 2] = {};
          OPENFILENAMEW ofn{};
          ofn.lStructSize = sizeof(ofn);
          ofn.hwndOwner = hwnd_;
          ofn.lpstrFilter = (mode == "theme")
              ? L"SoundBloom Theme (*.sbtheme;*.json)\0*.sbtheme;*.json\0\0"
              : L"Lyrics Files (*.lrc;*.ttml;*.txt)\0*.lrc;*.ttml;*.txt\0\0";
          ofn.lpstrFile = path_buf;
          ofn.nMaxFile = static_cast<DWORD>(std::size(path_buf));
          ofn.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
          if (GetOpenFileNameW(&ofn)) {
            result->Success(flutter::EncodableValue(WideToUtf8(std::wstring(path_buf))));
          } else {
            result->Success();
          }
          return;
        }
        if (method == "pickSaveFile") {
          std::string suggested = "theme.sbtheme";
          if (const auto* map = std::get_if<flutter::EncodableMap>(call.arguments())) {
            const auto found = LookupString(*map, "suggestedName");
            if (!found.empty()) suggested = found;
          }
          std::wstring wide_name = Utf8ToWide(suggested);
          wchar_t path_buf[MAX_PATH * 2] = {};
          wcsncpy_s(path_buf, wide_name.c_str(), _TRUNCATE);
          OPENFILENAMEW ofn{};
          ofn.lStructSize = sizeof(ofn);
          ofn.hwndOwner = hwnd_;
          ofn.lpstrFilter = L"SoundBloom Theme (*.sbtheme)\0*.sbtheme\0\0";
          ofn.lpstrDefExt = L"sbtheme";
          ofn.lpstrFile = path_buf;
          ofn.nMaxFile = static_cast<DWORD>(std::size(path_buf));
          ofn.Flags = OFN_OVERWRITEPROMPT | OFN_NOCHANGEDIR;
          if (GetSaveFileNameW(&ofn)) {
            result->Success(flutter::EncodableValue(WideToUtf8(std::wstring(path_buf))));
          } else {
            result->Success();
          }
          return;
        }
        result->NotImplemented();
      });

  NotifyWindowState();
}

bool SoundBloomBackgroundBridge::HandleWindowMessage(HWND hwnd,
                                                     UINT message,
                                                     WPARAM wparam,
                                                     LPARAM lparam,
                                                     LRESULT* out_result) {
  switch (message) {
    case kWmTrayCallback: {
      const UINT ev = LOWORD(lparam);
      if (ev == WM_LBUTTONUP || ev == WM_LBUTTONDBLCLK) {
        ShowAndFocusWindow();
      } else if (ev == WM_RBUTTONUP || ev == WM_CONTEXTMENU) {
        ShowTrayContextMenu();
      }
      *out_result = 0;
      return true;
    }

    case kWmSmtcCommand: {
      const auto cmd = static_cast<MediaCommand>(wparam);
      const int64_t pos_ms = static_cast<int64_t>(lparam);
      SendMediaCommand(cmd, pos_ms);
      *out_result = 0;
      return true;
    }

    case WM_COMMAND: {
      const UINT cmd_id = LOWORD(wparam);
      switch (cmd_id) {
        case kMenuShowWindow:
          ShowAndFocusWindow();
          *out_result = 0;
          return true;
        case kMenuPlayPause:
          SendMediaCommand(MediaCommand::kTogglePlayPause);
          *out_result = 0;
          return true;
        case kMenuNext:
          SendMediaCommand(MediaCommand::kNext);
          *out_result = 0;
          return true;
        case kMenuPrevious:
          SendMediaCommand(MediaCommand::kPrevious);
          *out_result = 0;
          return true;
        case kMenuExit:
          BeginCleanExit();
          *out_result = 0;
          return true;
        default:
          return false;
      }
    }

    case WM_APPCOMMAND: {
      const int app_cmd = GET_APPCOMMAND_LPARAM(lparam);
      switch (app_cmd) {
        case APPCOMMAND_MEDIA_PLAY_PAUSE:
          SendMediaCommand(MediaCommand::kTogglePlayPause);
          *out_result = TRUE;
          return true;
        case APPCOMMAND_MEDIA_PLAY:
          SendMediaCommand(MediaCommand::kPlay);
          *out_result = TRUE;
          return true;
        case APPCOMMAND_MEDIA_PAUSE:
          SendMediaCommand(MediaCommand::kPause);
          *out_result = TRUE;
          return true;
        case APPCOMMAND_MEDIA_NEXTTRACK:
          SendMediaCommand(MediaCommand::kNext);
          *out_result = TRUE;
          return true;
        case APPCOMMAND_MEDIA_PREVIOUSTRACK:
          SendMediaCommand(MediaCommand::kPrevious);
          *out_result = TRUE;
          return true;
        case APPCOMMAND_MEDIA_STOP:
          SendMediaCommand(MediaCommand::kStop);
          *out_result = TRUE;
          return true;
        default:
          return false;
      }
    }

    case WM_SIZE: {
      if (wparam == SIZE_MINIMIZED) {
        is_minimized_ = true;
        if (minimize_to_tray_) {
          HideToTray();
        } else {
          NotifyWindowState();
        }
      } else if (wparam == SIZE_RESTORED || wparam == SIZE_MAXIMIZED) {
        const bool changed = is_minimized_ || is_hidden_to_tray_;
        is_minimized_ = false;
        is_hidden_to_tray_ = false;
        if (changed) {
          NotifyWindowState();
        }
      }
      return false;
    }

    case WM_SHOWWINDOW: {
      const bool hidden = (wparam == FALSE);
      if (is_hidden_to_tray_ != hidden) {
        is_hidden_to_tray_ = hidden;
        NotifyWindowState();
      }
      return false;
    }

    case WM_POWERBROADCAST: {
      if (wparam == PBT_POWERSETTINGCHANGE && lparam != 0) {
        const auto* setting = reinterpret_cast<const POWERBROADCAST_SETTING*>(lparam);
        if (IsEqualGUID(setting->PowerSetting, GUID_CONSOLE_DISPLAY_STATE) &&
            setting->DataLength >= sizeof(DWORD)) {
          const DWORD display_state = *reinterpret_cast<const DWORD*>(setting->Data);
          const bool off = (display_state == 0);
          if (is_screen_off_ != off) {
            is_screen_off_ = off;
            NotifyWindowState();
          }
        }
      }
      return false;
    }

    case WM_TIMER: {
      if (wparam == kCleanExitTimerId) {
        KillTimer(hwnd, kCleanExitTimerId);
        CompleteCleanExit();
        *out_result = 0;
        return true;
      }
      return false;
    }

    case WM_CLOSE: {
      if (force_quit_) {
        return false;
      }
      if (close_to_tray_) {
        HideToTray();
        *out_result = 0;
        return true;
      }
      BeginCleanExit();
      *out_result = 0;
      return true;
    }

    case WM_DESTROY: {
      RemoveTrayIcon();
      ShutdownSmtc();
      return false;
    }

    default:
      return false;
  }
}

void SoundBloomBackgroundBridge::SetupTrayIcon() {
  if (!hwnd_ || tray_added_) return;

  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  nid.uCallbackMessage = kWmTrayCallback;
  nid.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcsncpy_s(nid.szTip, L"SoundBloom — Music in its purest form", _TRUNCATE);

  if (Shell_NotifyIconW(NIM_ADD, &nid)) {
    tray_added_ = true;
    nid.uVersion = NOTIFYICON_VERSION_4;
    Shell_NotifyIconW(NIM_SETVERSION, &nid);
  }
}

void SoundBloomBackgroundBridge::RemoveTrayIcon() {
  if (!hwnd_ || !tray_added_) return;
  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = hwnd_;
  nid.uID = kTrayIconId;
  Shell_NotifyIconW(NIM_DELETE, &nid);
  tray_added_ = false;
}

void SoundBloomBackgroundBridge::UpdateTrayTooltip(const std::wstring& tooltip) {
  current_track_label_ = tooltip.empty() ? L"SoundBloom — Ready" : tooltip;
  if (!hwnd_ || !tray_added_) return;

  NOTIFYICONDATAW nid{};
  nid.cbSize = sizeof(NOTIFYICONDATAW);
  nid.hWnd = hwnd_;
  nid.uID = kTrayIconId;
  nid.uFlags = NIF_TIP;
  wcsncpy_s(nid.szTip, current_track_label_.c_str(), _TRUNCATE);
  Shell_NotifyIconW(NIM_MODIFY, &nid);
}

void SoundBloomBackgroundBridge::ShowTrayContextMenu() {
  if (!hwnd_) return;
  POINT pt{};
  GetCursorPos(&pt);

  HMENU menu = CreatePopupMenu();
  if (!menu) return;

  std::wstring header = current_track_label_;
  if (header.size() > 64) {
    header = header.substr(0, 61) + L"...";
  }

  AppendMenuW(menu, MF_STRING | MF_GRAYED, kMenuTrackHeader, header.c_str());
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuShowWindow, L"Show SoundBloom");
  AppendMenuW(menu, MF_STRING, kMenuPlayPause, L"Play / Pause");
  AppendMenuW(menu, MF_STRING, kMenuNext, L"Next Track");
  AppendMenuW(menu, MF_STRING, kMenuPrevious, L"Previous Track");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuExit, L"Exit SoundBloom");

  SetForegroundWindow(hwnd_);
  TrackPopupMenu(
      menu, TPM_RIGHTBUTTON | TPM_BOTTOMALIGN | TPM_LEFTALIGN, pt.x, pt.y, 0, hwnd_, nullptr);
  PostMessageW(hwnd_, WM_NULL, 0, 0);
  DestroyMenu(menu);
}

void SoundBloomBackgroundBridge::ShowAndFocusWindow() {
  if (!hwnd_) return;
  if (IsIconic(hwnd_)) {
    ShowWindow(hwnd_, SW_RESTORE);
  } else {
    ShowWindow(hwnd_, SW_SHOW);
  }
  SetForegroundWindow(hwnd_);
  is_minimized_ = false;
  is_hidden_to_tray_ = false;
  NotifyWindowState();
}

void SoundBloomBackgroundBridge::HideToTray() {
  if (!hwnd_) return;
  ShowWindow(hwnd_, SW_HIDE);
  is_hidden_to_tray_ = true;
  NotifyWindowState();
}

void SoundBloomBackgroundBridge::InitSmtc() {
  if (!hwnd_) return;
  smtc_ = std::make_unique<SoundBloomSmtcImpl>();

  Microsoft::WRL::Wrappers::HStringReference smtc_class(
      RuntimeClass_Windows_Media_SystemMediaTransportControls);
  Microsoft::WRL::ComPtr<ISystemMediaTransportControlsInterop> interop;
  if (FAILED(RoGetActivationFactory(smtc_class.Get(), IID_PPV_ARGS(&interop))) || !interop) {
    smtc_.reset();
    return;
  }

  if (FAILED(interop->GetForWindow(hwnd_, IID_PPV_ARGS(&smtc_->controls))) ||
      !smtc_->controls) {
    smtc_.reset();
    return;
  }

  smtc_->controls->put_IsEnabled(TRUE);
  smtc_->controls->put_IsPlayEnabled(TRUE);
  smtc_->controls->put_IsPauseEnabled(TRUE);
  smtc_->controls->put_IsNextEnabled(TRUE);
  smtc_->controls->put_IsPreviousEnabled(TRUE);
  smtc_->controls->put_IsStopEnabled(TRUE);
  smtc_->controls->put_PlaybackStatus(ABI::Windows::Media::MediaPlaybackStatus_Stopped);
  smtc_->controls->get_DisplayUpdater(&smtc_->updater);

  const HWND target_hwnd = hwnd_;
  auto btn_handler = Microsoft::WRL::Callback<
      ABI::Windows::Foundation::ITypedEventHandler<
          ABI::Windows::Media::SystemMediaTransportControls*,
          ABI::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs*>>(
      [target_hwnd](ABI::Windows::Media::ISystemMediaTransportControls*,
                    ABI::Windows::Media::ISystemMediaTransportControlsButtonPressedEventArgs* args)
          -> HRESULT {
        if (!args || !IsWindow(target_hwnd)) return S_OK;
        ABI::Windows::Media::SystemMediaTransportControlsButton button{};
        if (FAILED(args->get_Button(&button))) return S_OK;

        MediaCommand cmd = MediaCommand::kTogglePlayPause;
        bool valid = true;
        switch (button) {
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Play:
            cmd = MediaCommand::kPlay;
            break;
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Pause:
            cmd = MediaCommand::kPause;
            break;
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Next:
            cmd = MediaCommand::kNext;
            break;
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Previous:
            cmd = MediaCommand::kPrevious;
            break;
          case ABI::Windows::Media::SystemMediaTransportControlsButton_Stop:
            cmd = MediaCommand::kStop;
            break;
          default:
            valid = false;
            break;
        }
        if (valid) {
          PostMessageW(target_hwnd, kWmSmtcCommand, static_cast<WPARAM>(cmd), -1);
        }
        return S_OK;
      });

  if (SUCCEEDED(smtc_->controls->add_ButtonPressed(btn_handler.Get(), &smtc_->button_token))) {
    smtc_->button_registered = true;
  }

  if (SUCCEEDED(smtc_->controls.As(&smtc_->controls2)) && smtc_->controls2) {
    auto seek_handler = Microsoft::WRL::Callback<
        ABI::Windows::Foundation::ITypedEventHandler<
            ABI::Windows::Media::SystemMediaTransportControls*,
            ABI::Windows::Media::PlaybackPositionChangeRequestedEventArgs*>>(
        [target_hwnd](ABI::Windows::Media::ISystemMediaTransportControls*,
                      ABI::Windows::Media::IPlaybackPositionChangeRequestedEventArgs* args)
            -> HRESULT {
          if (!args || !IsWindow(target_hwnd)) return S_OK;
          ABI::Windows::Foundation::TimeSpan requested{};
          if (SUCCEEDED(args->get_RequestedPlaybackPosition(&requested))) {
            const int64_t pos_ms = requested.Duration / 10000;
            PostMessageW(target_hwnd,
                         kWmSmtcCommand,
                         static_cast<WPARAM>(MediaCommand::kSeek),
                         static_cast<LPARAM>(pos_ms));
          }
          return S_OK;
        });

    if (SUCCEEDED(smtc_->controls2->add_PlaybackPositionChangeRequested(
            seek_handler.Get(), &smtc_->seek_token))) {
      smtc_->seek_registered = true;
    }
  }
}

void SoundBloomBackgroundBridge::ShutdownSmtc() {
  if (!smtc_) return;
  if (smtc_->controls) {
    if (smtc_->button_registered) {
      smtc_->controls->remove_ButtonPressed(smtc_->button_token);
      smtc_->button_registered = false;
    }
    if (smtc_->controls2 && smtc_->seek_registered) {
      smtc_->controls2->remove_PlaybackPositionChangeRequested(smtc_->seek_token);
      smtc_->seek_registered = false;
    }
    smtc_->controls->put_IsEnabled(FALSE);
  }
  smtc_.reset();
}

void SoundBloomBackgroundBridge::ClearSmtcMetadata() {
  UpdateTrayTooltip(L"SoundBloom — Music in its purest form");
  if (!smtc_ || !smtc_->controls) return;
  smtc_->controls->put_PlaybackStatus(ABI::Windows::Media::MediaPlaybackStatus_Stopped);
  if (smtc_->updater) {
    smtc_->updater->ClearAll();
    smtc_->updater->Update();
  }
  smtc_->last_artwork_path.clear();
}

void SoundBloomBackgroundBridge::PublishSmtcMetadata(
    const flutter::EncodableMap& payload) {
  const auto trim_cap = [](std::wstring s, size_t max_chars) {
    if (s.size() > max_chars) s.resize(max_chars);
    return s;
  };
  const std::wstring title = trim_cap(Utf8ToWide(LookupString(payload, "title")), 256);
  const std::wstring artist = trim_cap(Utf8ToWide(LookupString(payload, "artist")), 256);
  const std::wstring album = trim_cap(Utf8ToWide(LookupString(payload, "album")), 256);
  std::wstring artwork_path = trim_cap(Utf8ToWide(LookupString(payload, "artworkPath")), 1024);
  if (!artwork_path.empty()) {
    const bool is_unc = artwork_path.rfind(L"\\\\", 0) == 0;
    const DWORD attrs = is_unc ? INVALID_FILE_ATTRIBUTES : GetFileAttributesW(artwork_path.c_str());
    if (attrs == INVALID_FILE_ATTRIBUTES || (attrs & FILE_ATTRIBUTE_DIRECTORY) != 0) {
      artwork_path.clear();
    }
  }
  const bool is_playing = LookupBool(payload, "isPlaying", false);
  const bool can_next = LookupBool(payload, "canGoNext", false);
  const bool can_prev = LookupBool(payload, "canGoPrevious", false);
  const int64_t duration_ms = std::max<int64_t>(0, LookupInt64(payload, "durationMs", 0));
  const int64_t position_ms =
      std::clamp<int64_t>(LookupInt64(payload, "positionMs", 0), 0, duration_ms);

  std::wstring tip = L"SoundBloom";
  if (!title.empty()) {
    tip = title + (artist.empty() ? L"" : (L" — " + artist));
  }
  UpdateTrayTooltip(tip);

  if (!smtc_ || !smtc_->controls) return;

  smtc_->controls->put_IsNextEnabled(can_next ? TRUE : FALSE);
  smtc_->controls->put_IsPreviousEnabled(can_prev ? TRUE : FALSE);
  smtc_->controls->put_PlaybackStatus(
      is_playing ? ABI::Windows::Media::MediaPlaybackStatus_Playing
                 : ABI::Windows::Media::MediaPlaybackStatus_Paused);

  if (smtc_->controls2 && duration_ms > 0) {
    Microsoft::WRL::Wrappers::HStringReference timeline_class(
        RuntimeClass_Windows_Media_SystemMediaTransportControlsTimelineProperties);
    Microsoft::WRL::ComPtr<ABI::Windows::Media::ISystemMediaTransportControlsTimelineProperties>
        timeline;
    if (SUCCEEDED(RoActivateInstance(timeline_class.Get(), &timeline)) && timeline) {
      ABI::Windows::Foundation::TimeSpan zero_ts{0};
      ABI::Windows::Foundation::TimeSpan end_ts{duration_ms * 10000};
      ABI::Windows::Foundation::TimeSpan pos_ts{position_ms * 10000};
      timeline->put_StartTime(zero_ts);
      timeline->put_MinSeekTime(zero_ts);
      timeline->put_EndTime(end_ts);
      timeline->put_MaxSeekTime(end_ts);
      timeline->put_Position(pos_ts);
      smtc_->controls2->UpdateTimelineProperties(timeline.Get());
    }
  }

  if (smtc_->updater) {
    smtc_->updater->put_Type(ABI::Windows::Media::MediaPlaybackType_Music);
    Microsoft::WRL::ComPtr<ABI::Windows::Media::IMusicDisplayProperties> music;
    if (SUCCEEDED(smtc_->updater->get_MusicProperties(&music)) && music) {
      HSTRING hs_title = nullptr;
      HSTRING hs_artist = nullptr;
      HSTRING hs_album = nullptr;
      if (SUCCEEDED(CreateHStringFromWide(title, &hs_title))) {
        music->put_Title(hs_title);
        WindowsDeleteString(hs_title);
      }
      if (SUCCEEDED(CreateHStringFromWide(artist, &hs_artist))) {
        music->put_Artist(hs_artist);
        WindowsDeleteString(hs_artist);
      }
      if (SUCCEEDED(CreateHStringFromWide(album, &hs_album))) {
        Microsoft::WRL::ComPtr<ABI::Windows::Media::IMusicDisplayProperties2> music2;
        if (SUCCEEDED(music.As(&music2)) && music2) {
          music2->put_AlbumTitle(hs_album);
        }
        WindowsDeleteString(hs_album);
      }
    }

    if (artwork_path != smtc_->last_artwork_path) {
      smtc_->last_artwork_path = artwork_path;
      if (artwork_path.empty()) {
        smtc_->updater->put_Thumbnail(nullptr);
      } else {
        Microsoft::WRL::Wrappers::HStringReference sf_class(
            RuntimeClass_Windows_Storage_StorageFile);
        Microsoft::WRL::ComPtr<ABI::Windows::Storage::IStorageFileStatics> sf_statics;
        if (SUCCEEDED(RoGetActivationFactory(sf_class.Get(), IID_PPV_ARGS(&sf_statics))) &&
            sf_statics) {
          HSTRING hs_path = nullptr;
          if (SUCCEEDED(CreateHStringFromWide(artwork_path, &hs_path))) {
            Microsoft::WRL::ComPtr<
                ABI::Windows::Foundation::IAsyncOperation<ABI::Windows::Storage::StorageFile*>>
                async_op;
            if (SUCCEEDED(sf_statics->GetFileFromPathAsync(hs_path, &async_op)) && async_op) {
              auto updater_ref = smtc_->updater;
              auto completed = Microsoft::WRL::Callback<
                  ABI::Windows::Foundation::IAsyncOperationCompletedHandler<
                      ABI::Windows::Storage::StorageFile*>>(
                  [updater_ref](
                      ABI::Windows::Foundation::IAsyncOperation<
                          ABI::Windows::Storage::StorageFile*>* op,
                      ABI::Windows::Foundation::AsyncStatus status) -> HRESULT {
                    if (status != ABI::Windows::Foundation::AsyncStatus::Completed || !op) {
                      return S_OK;
                    }
                    Microsoft::WRL::ComPtr<ABI::Windows::Storage::IStorageFile> file;
                    if (FAILED(op->GetResults(&file)) || !file) return S_OK;

                    Microsoft::WRL::Wrappers::HStringReference ras_class(
                        RuntimeClass_Windows_Storage_Streams_RandomAccessStreamReference);
                    Microsoft::WRL::ComPtr<
                        ABI::Windows::Storage::Streams::IRandomAccessStreamReferenceStatics>
                        ras_statics;
                    if (SUCCEEDED(RoGetActivationFactory(
                            ras_class.Get(), IID_PPV_ARGS(&ras_statics))) &&
                        ras_statics) {
                      Microsoft::WRL::ComPtr<
                          ABI::Windows::Storage::Streams::IRandomAccessStreamReference>
                          thumb;
                      if (SUCCEEDED(ras_statics->CreateFromFile(file.Get(), &thumb)) && thumb) {
                        updater_ref->put_Thumbnail(thumb.Get());
                        updater_ref->Update();
                      }
                    }
                    return S_OK;
                  });
              async_op->put_Completed(completed.Get());
            }
            WindowsDeleteString(hs_path);
          }
        }
      }
    }

    smtc_->updater->Update();
  }
}

void SoundBloomBackgroundBridge::SendMediaCommand(MediaCommand cmd, int64_t position_ms) {
  if (!channel_) return;
  const char* name = "togglePlayPause";
  switch (cmd) {
    case MediaCommand::kPlay:
      name = "play";
      break;
    case MediaCommand::kPause:
      name = "pause";
      break;
    case MediaCommand::kTogglePlayPause:
      name = "togglePlayPause";
      break;
    case MediaCommand::kNext:
      name = "next";
      break;
    case MediaCommand::kPrevious:
      name = "previous";
      break;
    case MediaCommand::kStop:
      name = "stop";
      break;
    case MediaCommand::kSeek:
      name = "seek";
      break;
  }
  flutter::EncodableMap args;
  args[flutter::EncodableValue("command")] = flutter::EncodableValue(name);
  if (position_ms >= 0) {
    args[flutter::EncodableValue("positionMs")] = flutter::EncodableValue(position_ms);
  }
  channel_->InvokeMethod(
      "onMediaCommand", std::make_unique<flutter::EncodableValue>(std::move(args)));
}

void SoundBloomBackgroundBridge::NotifyWindowState() {
  if (!channel_) return;
  flutter::EncodableMap args;
  args[flutter::EncodableValue("isVisible")] =
      flutter::EncodableValue(!is_hidden_to_tray_ && !is_minimized_);
  args[flutter::EncodableValue("isMinimized")] = flutter::EncodableValue(is_minimized_);
  args[flutter::EncodableValue("isHiddenToTray")] =
      flutter::EncodableValue(is_hidden_to_tray_);
  args[flutter::EncodableValue("isScreenLockedOrOff")] =
      flutter::EncodableValue(is_screen_off_);
  channel_->InvokeMethod(
      "onWindowStateChanged", std::make_unique<flutter::EncodableValue>(std::move(args)));
}

void SoundBloomBackgroundBridge::BeginCleanExit() {
  if (clean_exit_in_progress_) return;
  clean_exit_in_progress_ = true;

  if (!channel_) {
    CompleteCleanExit();
    return;
  }

  if (hwnd_) {
    SetTimer(hwnd_, kCleanExitTimerId, 450, nullptr);
  }

  auto result = std::make_unique<flutter::MethodResultFunctions<flutter::EncodableValue>>(
      [this](const flutter::EncodableValue*) { CompleteCleanExit(); },
      [this](const std::string&, const std::string&, const flutter::EncodableValue*) {
        CompleteCleanExit();
      },
      [this]() { CompleteCleanExit(); });

  channel_->InvokeMethod("onExitRequested", nullptr, std::move(result));
}

void SoundBloomBackgroundBridge::CompleteCleanExit() {
  if (force_quit_) return;
  force_quit_ = true;
  if (hwnd_) {
    KillTimer(hwnd_, kCleanExitTimerId);
  }
  RemoveTrayIcon();
  ShutdownSmtc();
  if (hwnd_ && IsWindow(hwnd_)) {
    DestroyWindow(hwnd_);
  }
}
