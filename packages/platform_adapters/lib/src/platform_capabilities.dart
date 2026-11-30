import 'dart:async';
import 'dart:io';

import 'package:playback_state/playback_state.dart';

enum SoundBloomPlatformKind { windows, android, ios, other }

/// Describes OS-specific capabilities for audio output, background playback,
/// and system media controls.
class PlatformAudioCapabilities {
  const PlatformAudioCapabilities({
    required this.platform,
    required this.supportsWasapiExclusive,
    required this.supportsUsbDacDirect,
    required this.supportsSystemTray,
    required this.supportsMedia3ForegroundService,
    required this.supportsAvAudioSession,
  });

  final SoundBloomPlatformKind platform;
  final bool supportsWasapiExclusive;
  final bool supportsUsbDacDirect;
  final bool supportsSystemTray;
  final bool supportsMedia3ForegroundService;
  final bool supportsAvAudioSession;

  static PlatformAudioCapabilities detectCurrent() {
    if (Platform.isWindows) {
      return const PlatformAudioCapabilities(
        platform: SoundBloomPlatformKind.windows,
        supportsWasapiExclusive: true,
        supportsUsbDacDirect: true,
        supportsSystemTray: true,
        supportsMedia3ForegroundService: false,
        supportsAvAudioSession: false,
      );
    }
    if (Platform.isAndroid) {
      return const PlatformAudioCapabilities(
        platform: SoundBloomPlatformKind.android,
        supportsWasapiExclusive: false,
        supportsUsbDacDirect: true,
        supportsSystemTray: false,
        supportsMedia3ForegroundService: true,
        supportsAvAudioSession: false,
      );
    }
    if (Platform.isIOS) {
      return const PlatformAudioCapabilities(
        platform: SoundBloomPlatformKind.ios,
        supportsWasapiExclusive: false,
        supportsUsbDacDirect: true,
        supportsSystemTray: false,
        supportsMedia3ForegroundService: false,
        supportsAvAudioSession: true,
      );
    }
    return const PlatformAudioCapabilities(
      platform: SoundBloomPlatformKind.other,
      supportsWasapiExclusive: false,
      supportsUsbDacDirect: false,
      supportsSystemTray: false,
      supportsMedia3ForegroundService: false,
      supportsAvAudioSession: false,
    );
  }
}

/// Platform adapter for Android Media3 MediaSessionService over MethodChannel
/// or fallback no-op in non-Android environments.
class AndroidMedia3Adapter implements PlatformBackgroundAdapter {
  AndroidMedia3Adapter({
    Future<void> Function(String method, [Map<String, Object?>? args])?
        invokeMethod,
  }) : _invokeMethod = invokeMethod;

  final Future<void> Function(String method, [Map<String, Object?>? args])?
      _invokeMethod;

  @override
  Future<void> initialize({
    required BackgroundPlaybackConfig config,
    required void Function(MediaRemoteEvent event) onRemoteCommand,
    required void Function(BackgroundWindowState state) onWindowStateChanged,
    required Future<void> Function() onExitRequested,
  }) async {
    await _invokeMethod?.call('initializeMedia3Session');
    await updateConfig(config);
  }

  @override
  Future<void> publishMediaSession(MediaSessionSnapshot? snapshot) async {
    if (snapshot == null) {
      await _invokeMethod?.call('clearMedia3Metadata');
      return;
    }
    await _invokeMethod?.call('updateMedia3Metadata', snapshot.toChannelMap());
  }

  @override
  Future<void> updateConfig(BackgroundPlaybackConfig config) async {
    await _invokeMethod?.call('updateMedia3Config', <String, Object?>{
      'pauseOnHeadphonesDisconnected': config.pauseOnHeadphonesDisconnected,
      'suspendVisualsWhenHidden': config.suspendVisualsWhenHidden,
    });
  }

  @override
  Future<void> showMainWindow() async {}

  @override
  Future<void> hideToTray() async {}

  @override
  Future<void> requestCleanQuit() async {
    await _invokeMethod?.call('stopMedia3Service');
  }

  @override
  void dispose() {
    unawaited(_invokeMethod?.call('releaseMedia3Session') ?? Future.value());
  }
}
