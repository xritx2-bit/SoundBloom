import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:playback_state/playback_state.dart';

/// MethodChannel bridge to Windows Runner (`SoundBloomBackgroundBridge`)
/// for system tray, minimize/close-to-tray, WinRT SMTC, and global media keys.
class WindowsBackgroundAdapter implements PlatformBackgroundAdapter {
  static const MethodChannel _channel = MethodChannel('soundbloom/background');

  void Function(MediaRemoteEvent event)? _onRemoteCommand;
  void Function(BackgroundWindowState state)? _onWindowStateChanged;
  Future<void> Function()? _onExitRequested;
  bool _handlerAttached = false;

  @override
  Future<void> initialize({
    required BackgroundPlaybackConfig config,
    required void Function(MediaRemoteEvent event) onRemoteCommand,
    required void Function(BackgroundWindowState state) onWindowStateChanged,
    required Future<void> Function() onExitRequested,
  }) async {
    _onRemoteCommand = onRemoteCommand;
    _onWindowStateChanged = onWindowStateChanged;
    _onExitRequested = onExitRequested;

    if (!Platform.isWindows) return;
    if (!_handlerAttached) {
      _handlerAttached = true;
      _channel.setMethodCallHandler(_handleMethodCall);
    }
    await updateConfig(config);
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    switch (call.method) {
      case 'onMediaCommand':
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        final cmdName = args['command'] as String? ?? 'togglePlayPause';
        final posMs = (args['positionMs'] as num?)?.toInt();
        final cmd = MediaRemoteCommand.values.firstWhere(
          (e) => e.name == cmdName,
          orElse: () => MediaRemoteCommand.togglePlayPause,
        );
        _onRemoteCommand?.call(
          MediaRemoteEvent(
            command: cmd,
            seekPosition: posMs != null ? Duration(milliseconds: posMs) : null,
          ),
        );
        return null;

      case 'onWindowStateChanged':
        final args = Map<Object?, Object?>.from(call.arguments as Map);
        _onWindowStateChanged?.call(
          BackgroundWindowState(
            isWindowVisible: args['isVisible'] as bool? ?? true,
            isMinimized: args['isMinimized'] as bool? ?? false,
            isHiddenToTray: args['isHiddenToTray'] as bool? ?? false,
            isScreenLockedOrOff: args['isScreenLockedOrOff'] as bool? ?? false,
          ),
        );
        return null;

      case 'onExitRequested':
        await _onExitRequested?.call();
        return null;

      default:
        return null;
    }
  }

  Future<void> _safeInvoke(String method, [Object? arguments]) async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Headless widget tests run without the Win32 runner method channel.
    } on PlatformException {
      // Ignore transient platform channel failures during teardown.
    }
  }

  @override
  Future<void> updateConfig(BackgroundPlaybackConfig config) async {
    await _safeInvoke('configure', <String, Object>{
      'minimizeToTray': config.minimizeToTray,
      'closeToTray': config.closeToTray,
    });
  }

  @override
  Future<void> publishMediaSession(MediaSessionSnapshot? snapshot) async {
    await _safeInvoke('publishSession', snapshot?.toChannelMap());
  }

  @override
  Future<void> showMainWindow() async {
    await _safeInvoke('showWindow');
  }

  @override
  Future<void> hideToTray() async {
    await _safeInvoke('hideToTray');
  }

  @override
  Future<void> requestCleanQuit() async {
    await _safeInvoke('requestQuit');
  }

  @override
  void dispose() {
    if (_handlerAttached) {
      _channel.setMethodCallHandler(null);
      _handlerAttached = false;
    }
  }
}
