import 'dart:async';

import 'package:local_storage/local_storage.dart';
import 'package:playback_clock/playback_clock.dart';

import 'playback_queue_manager.dart';

/// User-configurable background playback preferences persisted in SQLite.
class BackgroundPlaybackConfig {
  const BackgroundPlaybackConfig({
    this.minimizeToTray = true,
    this.closeToTray = false,
    this.pauseOnHeadphonesDisconnected = true,
    this.suspendVisualsWhenHidden = true,
    this.preserveAudioQualityInBackground = true,
  });

  final bool minimizeToTray;
  final bool closeToTray;
  final bool pauseOnHeadphonesDisconnected;
  final bool suspendVisualsWhenHidden;
  final bool preserveAudioQualityInBackground;

  static const String settingKeyMinimizeToTray = 'bg_minimize_to_tray';
  static const String settingKeyCloseToTray = 'bg_close_to_tray';
  static const String settingKeyPauseOnHeadphonesDisconnected =
      'bg_pause_on_disconnect';
  static const String settingKeySuspendVisuals = 'bg_suspend_visuals';

  BackgroundPlaybackConfig copyWith({
    bool? minimizeToTray,
    bool? closeToTray,
    bool? pauseOnHeadphonesDisconnected,
    bool? suspendVisualsWhenHidden,
    bool? preserveAudioQualityInBackground,
  }) {
    return BackgroundPlaybackConfig(
      minimizeToTray: minimizeToTray ?? this.minimizeToTray,
      closeToTray: closeToTray ?? this.closeToTray,
      pauseOnHeadphonesDisconnected:
          pauseOnHeadphonesDisconnected ?? this.pauseOnHeadphonesDisconnected,
      suspendVisualsWhenHidden:
          suspendVisualsWhenHidden ?? this.suspendVisualsWhenHidden,
      preserveAudioQualityInBackground: preserveAudioQualityInBackground ??
          this.preserveAudioQualityInBackground,
    );
  }

  static BackgroundPlaybackConfig loadFrom(SoundBloomDatabase? storage) {
    if (storage == null) return const BackgroundPlaybackConfig();
    bool readBool(String key, bool fallback) {
      final raw = storage.getSetting(key);
      if (raw == null) return fallback;
      return raw == '1' || raw.toLowerCase() == 'true';
    }

    return BackgroundPlaybackConfig(
      minimizeToTray: readBool(settingKeyMinimizeToTray, true),
      closeToTray: readBool(settingKeyCloseToTray, false),
      pauseOnHeadphonesDisconnected:
          readBool(settingKeyPauseOnHeadphonesDisconnected, true),
      suspendVisualsWhenHidden: readBool(settingKeySuspendVisuals, true),
    );
  }

  void saveTo(SoundBloomDatabase? storage) {
    if (storage == null) return;
    storage.setSetting(settingKeyMinimizeToTray, minimizeToTray ? '1' : '0');
    storage.setSetting(settingKeyCloseToTray, closeToTray ? '1' : '0');
    storage.setSetting(
      settingKeyPauseOnHeadphonesDisconnected,
      pauseOnHeadphonesDisconnected ? '1' : '0',
    );
    storage.setSetting(
      settingKeySuspendVisuals,
      suspendVisualsWhenHidden ? '1' : '0',
    );
  }
}

/// Tracks window/screen visibility so expensive UI shaders/tickers suspend off-screen.
class BackgroundWindowState {
  const BackgroundWindowState({
    this.isWindowVisible = true,
    this.isMinimized = false,
    this.isHiddenToTray = false,
    this.isScreenLockedOrOff = false,
  });

  final bool isWindowVisible;
  final bool isMinimized;
  final bool isHiddenToTray;
  final bool isScreenLockedOrOff;

  bool get isBackgrounded =>
      !isWindowVisible || isMinimized || isHiddenToTray || isScreenLockedOrOff;

  BackgroundWindowState copyWith({
    bool? isWindowVisible,
    bool? isMinimized,
    bool? isHiddenToTray,
    bool? isScreenLockedOrOff,
  }) {
    return BackgroundWindowState(
      isWindowVisible: isWindowVisible ?? this.isWindowVisible,
      isMinimized: isMinimized ?? this.isMinimized,
      isHiddenToTray: isHiddenToTray ?? this.isHiddenToTray,
      isScreenLockedOrOff: isScreenLockedOrOff ?? this.isScreenLockedOrOff,
    );
  }
}

enum MediaRemoteCommand {
  play,
  pause,
  togglePlayPause,
  next,
  previous,
  stop,
  seek,
}

class MediaRemoteEvent {
  const MediaRemoteEvent({
    required this.command,
    this.seekPosition,
  });

  final MediaRemoteCommand command;
  final Duration? seekPosition;
}

/// Cross-platform media session payload sent to Windows SMTC / Android Media3 / iOS Now Playing.
class MediaSessionSnapshot {
  const MediaSessionSnapshot({
    required this.trackId,
    required this.title,
    required this.artist,
    required this.album,
    this.artworkPath,
    required this.duration,
    required this.position,
    required this.isPlaying,
    required this.canGoNext,
    required this.canGoPrevious,
  });

  final String trackId;
  final String title;
  final String artist;
  final String album;
  final String? artworkPath;
  final Duration duration;
  final Duration position;
  final bool isPlaying;
  final bool canGoNext;
  final bool canGoPrevious;

  Map<String, Object?> toChannelMap() => <String, Object?>{
        'trackId': trackId,
        'title': title,
        'artist': artist,
        'album': album,
        'artworkPath': artworkPath ?? '',
        'durationMs': duration.inMilliseconds,
        'positionMs': position.inMilliseconds,
        'isPlaying': isPlaying,
        'canGoNext': canGoNext,
        'canGoPrevious': canGoPrevious,
      };
}

/// Abstract platform adapter for system tray, Windows SMTC, Android Media3, and iOS AVAudioSession.
abstract interface class PlatformBackgroundAdapter {
  Future<void> initialize({
    required BackgroundPlaybackConfig config,
    required void Function(MediaRemoteEvent event) onRemoteCommand,
    required void Function(BackgroundWindowState state) onWindowStateChanged,
    required Future<void> Function() onExitRequested,
  });

  Future<void> updateConfig(BackgroundPlaybackConfig config);
  Future<void> publishMediaSession(MediaSessionSnapshot? snapshot);
  Future<void> showMainWindow();
  Future<void> hideToTray();
  Future<void> requestCleanQuit();
  void dispose();
}

/// Coordinates background audio continuity, periodic queue checkpointing,
/// visual render suspension, and OS media session publishing.
class BackgroundSessionCoordinator {
  BackgroundSessionCoordinator({
    required this.clock,
    required this.queueManager,
    this.storage,
    PlatformBackgroundAdapter? adapter,
  }) : _adapter = adapter {
    _config = BackgroundPlaybackConfig.loadFrom(storage);
  }

  final AuthoritativePlaybackClock clock;
  final PlaybackQueueManager queueManager;
  final SoundBloomDatabase? storage;
  final PlatformBackgroundAdapter? _adapter;

  BackgroundPlaybackConfig _config = const BackgroundPlaybackConfig();
  BackgroundWindowState _windowState = const BackgroundWindowState();
  Timer? _checkpointTimer;
  DateTime _lastSessionPublish = DateTime.fromMillisecondsSinceEpoch(0);
  bool _initialized = false;

  BackgroundPlaybackConfig get config => _config;
  BackgroundWindowState get windowState => _windowState;

  /// True when GPU-heavy Glass blur, Aurora shaders, lyric animations, and FFT visualizers
  /// should suspend to save battery/CPU while the native audio thread continues unaffected.
  bool get isVisualRenderingSuspended =>
      _config.suspendVisualsWhenHidden && _windowState.isBackgrounded;

  Future<void> initialize({
    required void Function(MediaRemoteEvent event) onRemoteCommand,
    required void Function(BackgroundWindowState state) onWindowStateChanged,
    required Future<void> Function() onExitRequested,
  }) async {
    if (_initialized) return;
    _initialized = true;

    if (_adapter != null) {
      await _adapter.initialize(
        config: _config,
        onRemoteCommand: onRemoteCommand,
        onWindowStateChanged: (nextState) {
          updateWindowState(nextState);
          onWindowStateChanged(nextState);
        },
        onExitRequested: () async {
          queueManager.persistSessionNow();
          await onExitRequested();
        },
      );
    }

    _checkpointTimer ??= Timer.periodic(
      const Duration(seconds: 5),
      (_) {
        if (clock.isPlaying) {
          queueManager.persistSessionNow();
          publishCurrentSession(force: false);
        }
      },
    );
  }

  Future<void> updateConfig(BackgroundPlaybackConfig next) async {
    _config = next;
    _config.saveTo(storage);
    await _adapter?.updateConfig(_config);
  }

  void updateWindowState(BackgroundWindowState next) {
    final becameHidden = !_windowState.isBackgrounded && next.isBackgrounded;
    _windowState = next;
    if (becameHidden) {
      queueManager.persistSessionNow();
    }
  }

  MediaSessionSnapshot? buildSnapshot() {
    final track = queueManager.currentTrack;
    if (track == null) return null;
    final q = queueManager.queue;
    final idx = queueManager.currentIndex;
    final canPrev = q.isNotEmpty &&
        (idx > 0 || queueManager.repeatMode == QueueRepeatMode.queue);
    final canNext = q.isNotEmpty &&
        (idx + 1 < q.length || queueManager.repeatMode == QueueRepeatMode.queue);
    return MediaSessionSnapshot(
      trackId: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      artworkPath: track.artworkUri,
      duration: track.duration,
      position: clock.currentPosition,
      isPlaying: clock.isPlaying,
      canGoNext: canNext,
      canGoPrevious: canPrev,
    );
  }

  Future<void> publishCurrentSession({bool force = true}) async {
    if (_adapter == null) return;
    final now = DateTime.now();
    if (!force && now.difference(_lastSessionPublish).inMilliseconds < 900) {
      return;
    }
    _lastSessionPublish = now;
    await _adapter.publishMediaSession(buildSnapshot());
  }

  Future<void> showMainWindow() async {
    await _adapter?.showMainWindow();
  }

  Future<void> hideToTray() async {
    queueManager.persistSessionNow();
    await _adapter?.hideToTray();
  }

  Future<void> requestCleanQuit() async {
    queueManager.persistSessionNow();
    await _adapter?.requestCleanQuit();
  }

  void dispose() {
    _checkpointTimer?.cancel();
    _checkpointTimer = null;
    queueManager.persistSessionNow();
    _adapter?.dispose();
  }
}
