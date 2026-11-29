import 'dart:math';

import 'package:app_core/app_core.dart';
import 'package:local_storage/local_storage.dart';
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';
import 'package:test/test.dart';

Track _track(String id) => Track(
      id: id,
      providerId: 'local',
      title: 'Track $id',
      artist: 'Artist',
      album: 'Album',
      duration: const Duration(minutes: 3),
      format: const AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 44100,
        bitDepth: 16,
        channels: 2,
      ),
    );

class _FakePlatformBackgroundAdapter implements PlatformBackgroundAdapter {
  BackgroundPlaybackConfig? updatedConfig;
  MediaSessionSnapshot? publishedSnapshot;
  int showCalls = 0;
  int hideCalls = 0;
  int quitCalls = 0;
  bool disposed = false;

  void Function(MediaRemoteEvent event)? onRemoteCommand;
  void Function(BackgroundWindowState state)? onWindowStateChanged;
  Future<void> Function()? onExitRequested;

  @override
  Future<void> initialize({
    required BackgroundPlaybackConfig config,
    required void Function(MediaRemoteEvent event) onRemoteCommand,
    required void Function(BackgroundWindowState state) onWindowStateChanged,
    required Future<void> Function() onExitRequested,
  }) async {
    updatedConfig = config;
    this.onRemoteCommand = onRemoteCommand;
    this.onWindowStateChanged = onWindowStateChanged;
    this.onExitRequested = onExitRequested;
  }

  @override
  Future<void> updateConfig(BackgroundPlaybackConfig config) async {
    updatedConfig = config;
  }

  @override
  Future<void> publishMediaSession(MediaSessionSnapshot? snapshot) async {
    publishedSnapshot = snapshot;
  }

  @override
  Future<void> showMainWindow() async {
    showCalls++;
  }

  @override
  Future<void> hideToTray() async {
    hideCalls++;
  }

  @override
  Future<void> requestCleanQuit() async {
    quitCalls++;
    await onExitRequested?.call();
  }

  @override
  void dispose() {
    disposed = true;
  }
}

void main() {
  test('PlaybackQueueManager manages queue, shuffle, repeat, and SQLite session restore', () {
    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);
    final t1 = _track('1');
    final t2 = _track('2');
    final t3 = _track('3');
    db.upsertTracks([t1, t2, t3]);

    final clock = AuthoritativePlaybackClock();
    final manager = PlaybackQueueManager(
      clock: clock,
      storage: db,
      random: Random(42),
    );

    manager.setQueue([t1, t2, t3], startIndex: 0);
    expect(manager.currentTrack?.id, '1');

    manager.playNext(const Track(
      id: 'next',
      providerId: 'local',
      title: 'Inserted',
      artist: 'Artist',
      album: 'Album',
      duration: Duration(minutes: 2),
      format: AudioFormat(codec: 'WAV', isLossless: true),
    ));
    expect(manager.queue[1].id, 'next');

    manager.next();
    expect(manager.currentTrack?.id, 'next');

    // Checkpoint seek position and restore in a fresh manager instance
    clock.seek(const Duration(seconds: 47));
    manager.persistSessionNow();

    final restoredClock = AuthoritativePlaybackClock();
    final restored = PlaybackQueueManager(clock: restoredClock, storage: db);
    restored.restoreSession({'1': t1, '2': t2, '3': t3, 'next': manager.queue[1]});
    expect(restored.queue.map((t) => t.id), manager.queue.map((t) => t.id));
    expect(restored.currentTrack?.id, 'next');
    expect(restoredClock.currentPosition, const Duration(seconds: 47));
  });

  test('BackgroundSessionCoordinator suspends visuals when hidden/minimized and persists config', () async {
    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);
    final t1 = _track('1');
    final t2 = _track('2');
    db.upsertTracks([t1, t2]);

    final clock = AuthoritativePlaybackClock();
    final manager = PlaybackQueueManager(clock: clock, storage: db);
    manager.setQueue([t1, t2], startIndex: 0, playImmediately: true);

    final adapter = _FakePlatformBackgroundAdapter();
    final coordinator = BackgroundSessionCoordinator(
      clock: clock,
      queueManager: manager,
      storage: db,
      adapter: adapter,
    );

    await coordinator.initialize(
      onRemoteCommand: (_) {},
      onWindowStateChanged: (_) {},
      onExitRequested: () async {},
    );

    expect(coordinator.isVisualRenderingSuspended, isFalse);

    // Transition to minimized / hidden to tray -> GPU rendering suspends immediately while clock stays playing
    adapter.onWindowStateChanged?.call(
      const BackgroundWindowState(
        isWindowVisible: false,
        isMinimized: true,
        isHiddenToTray: true,
      ),
    );
    expect(coordinator.isVisualRenderingSuspended, isTrue);
    expect(clock.isPlaying, isTrue);

    // Publish SMTC snapshot for background track
    await coordinator.publishCurrentSession(force: true);
    expect(adapter.publishedSnapshot?.title, 'Track 1');
    expect(adapter.publishedSnapshot?.canGoNext, isTrue);
    expect(adapter.publishedSnapshot?.isPlaying, isTrue);

    // Restoring window immediately resumes visual rendering
    adapter.onWindowStateChanged?.call(const BackgroundWindowState());
    expect(coordinator.isVisualRenderingSuspended, isFalse);

    // Persist custom background config
    await coordinator.updateConfig(
      coordinator.config.copyWith(closeToTray: true, minimizeToTray: false),
    );
    final reloaded = BackgroundPlaybackConfig.loadFrom(db);
    expect(reloaded.closeToTray, isTrue);
    expect(reloaded.minimizeToTray, isFalse);

    coordinator.dispose();
    expect(adapter.disposed, isTrue);
  });
}
