#ifndef RUNNER_BACKGROUND_BRIDGE_H_
#define RUNNER_BACKGROUND_BRIDGE_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <cstdint>
#include <memory>
#include <optional>
#include <string>

struct SoundBloomSmtcImpl;

/// Bridges Win32 system tray, minimize/close-to-tray, global media keys,
/// power display state, and WinRT SystemMediaTransportControls to Flutter.
class SoundBloomBackgroundBridge {
 public:
  explicit SoundBloomBackgroundBridge(HWND hwnd);
  ~SoundBloomBackgroundBridge();

  void AttachFlutterController(flutter::FlutterViewController* controller);
  void Detach();

  /// Returns true if the message was completely handled and default processing
  /// should be skipped (returning *out_result).
  bool HandleWindowMessage(HWND hwnd,
                           UINT message,
                           WPARAM wparam,
                           LPARAM lparam,
                           LRESULT* out_result);

  void ShowAndFocusWindow();
  void HideToTray();

 private:
  enum class MediaCommand : WPARAM {
    kPlay = 1,
    kPause = 2,
    kTogglePlayPause = 3,
    kNext = 4,
    kPrevious = 5,
    kStop = 6,
    kSeek = 7,
  };

  void SetupTrayIcon();
  void RemoveTrayIcon();
  void ShowTrayContextMenu();
  void UpdateTrayTooltip(const std::wstring& tooltip);

  void InitSmtc();
  void ShutdownSmtc();
  void PublishSmtcMetadata(const flutter::EncodableMap& payload);
  void ClearSmtcMetadata();

  void SendMediaCommand(MediaCommand cmd, int64_t position_ms = -1);
  void NotifyWindowState();
  void BeginCleanExit();
  void CompleteCleanExit();

  HWND hwnd_ = nullptr;
  HPOWERNOTIFY power_notify_handle_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<SoundBloomSmtcImpl> smtc_;

  bool tray_added_ = false;
  bool minimize_to_tray_ = true;
  bool close_to_tray_ = false;

  bool is_minimized_ = false;
  bool is_hidden_to_tray_ = false;
  bool is_screen_off_ = false;
  bool clean_exit_in_progress_ = false;
  bool force_quit_ = false;

  std::wstring current_track_label_ = L"SoundBloom — Ready";
};

#endif  // RUNNER_BACKGROUND_BRIDGE_H_
