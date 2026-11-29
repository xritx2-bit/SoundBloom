import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:audio_engine/audio_engine.dart';
import 'package:audio_output/audio_output.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:local_storage/local_storage.dart';
import 'package:path/path.dart' as p;
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';
import 'package:test/test.dart';

class _InMemoryBgAdapter implements PlatformBackgroundAdapter {
  MediaSessionSnapshot? snapshot;
  BackgroundWindowState state = const BackgroundWindowState();

  @override
  Future<void> initialize({
    required BackgroundPlaybackConfig config,
    required void Function(MediaRemoteEvent event) onRemoteCommand,
    required void Function(BackgroundWindowState state) onWindowStateChanged,
    required Future<void> Function() onExitRequested,
  }) async {}

  @override
  Future<void> updateConfig(BackgroundPlaybackConfig config) async {}

  @override
  Future<void> publishMediaSession(MediaSessionSnapshot? snapshot) async {
    this.snapshot = snapshot;
  }

  @override
  Future<void> showMainWindow() async {
    state = const BackgroundWindowState();
  }

  @override
  Future<void> hideToTray() async {
    state = const BackgroundWindowState(
      isWindowVisible: false,
      isMinimized: true,
      isHiddenToTray: true,
    );
  }

  @override
  Future<void> requestCleanQuit() async {}

  @override
  void dispose() {}
}

void main() {
  test('Background playback preserves audio quality, DSP/Exclusive signal path, clock continuity, and queue checkpointing', () async {
    final mediaDir = p.normalize(p.join(Directory.current.path, '..', '..', 'test-media'));
    final f44 = p.join(mediaDir, 'test_44k_16bit.flac');
    final f96 = p.join(mediaDir, 'test_96k_24bit.flac');
    if (!File(f44).existsSync() || !File(f96).existsSync()) {
      markTestSkipped('Test media fixtures missing');
      return;
    }

    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);

    final track44 = Track(
      id: 'bg-44',
      providerId: 'local',
      title: 'Background 44.1k',
      artist: 'SoundBloom',
      album: 'Test Suite',
      duration: const Duration(seconds: 4),
      format: const AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 44100,
        bitDepth: 16,
        channels: 2,
      ),
      sourceUri: f44,
    );
    final track96 = Track(
      id: 'bg-96',
      providerId: 'local',
      title: 'Background 96k',
      artist: 'SoundBloom',
      album: 'Test Suite',
      duration: const Duration(seconds: 4),
      format: const AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 96000,
        bitDepth: 24,
        channels: 2,
      ),
      sourceUri: f96,
    );
    db.upsertTracks([track44, track96]);

    final clock = AuthoritativePlaybackClock();
    final queue = PlaybackQueueManager(clock: clock, storage: db);
    final engine = AudioEngineController(
      clock: clock,
      queueManager: queue,
      storage: db,
    );
    if (!engine.isNativeLibraryLoaded) {
      markTestSkipped('soundbloom_audio.dll not loaded');
      engine.dispose();
      return;
    }

    final devices = engine.listOutputDevices();
    final usbDac = devices.where((d) => d.transport == AudioDeviceTransport.usbDac).firstOrNull;
    if (usbDac != null) {
      engine.selectOutputDevice(usbDac.id);
    }
    engine.setOutputMode(exclusive: true, bitPerfect: true);

    final coordinator = BackgroundSessionCoordinator(
      clock: clock,
      queueManager: queue,
      storage: db,
      adapter: _InMemoryBgAdapter(),
    );
    await coordinator.initialize(
      onRemoteCommand: (_) {},
      onWindowStateChanged: (_) {},
      onExitRequested: () async {},
    );

    queue.setQueue([track44, track96], startIndex: 0);
    final ok = await engine.playTrack(track44);
    expect(ok, isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 300));
    final fgSignal = engine.readCurrentSignalPath();
    expect(fgSignal, isNotNull);

    // Enter background / hidden-to-tray / screen-off state while audio is playing
    coordinator.updateWindowState(
      const BackgroundWindowState(
        isWindowVisible: false,
        isMinimized: true,
        isHiddenToTray: true,
        isScreenLockedOrOff: true,
      ),
    );
    expect(coordinator.isVisualRenderingSuspended, isTrue);

    final posBefore = clock.currentPosition;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final posDuringBg = clock.currentPosition;
    expect(posDuringBg, greaterThan(posBefore));

    // Confirm no quality degradation / unexpected resampling in background
    final bgSignal = engine.readCurrentSignalPath();
    expect(bgSignal?.outputSampleRateHz, fgSignal?.outputSampleRateHz);
    expect(bgSignal?.outputBitDepth, fgSignal?.outputBitDepth);
    expect(bgSignal?.bitPerfectStatus, fgSignal?.bitPerfectStatus);
    if (usbDac != null) {
      expect(bgSignal?.bitPerfectStatus, BitPerfectStatus.verifiedBitPerfect);
    }

    // Queue transition while still in background (44.1 -> 96 kHz)
    final next = queue.next();
    expect(next?.id, track96.id);
    await engine.playTrack(track96);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final nextSignal = engine.readCurrentSignalPath();
    if (usbDac != null) {
      expect(nextSignal?.outputSampleRateHz, 96000);
      expect(nextSignal?.bitPerfectStatus, BitPerfectStatus.verifiedBitPerfect);
    }

    // Pause persists queue + position cleanly in SQLite
    engine.pause();
    final savedSession = db.loadPlaybackSession();
    expect(savedSession?.currentTrackId, track96.id);
    expect(savedSession?.queueTrackIds, [track44.id, track96.id]);

    // Apply Parametric EQ profile in Shared mode and verify DSP remains intact when backgrounded
    engine.setOutputMode(exclusive: false, bitPerfect: false);
    engine.updateDspConfig(
      const DspChainConfig(
        preampDb: -3.0,
        bands: [
          EqBand(frequencyHz: 1000, gainDb: 2.5, q: 1.4, type: BiquadFilterType.peak),
        ],
      ),
    );
    engine.resume();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final dspBgSignal = engine.readCurrentSignalPath();
    expect(dspBgSignal?.dspBypassed, isFalse);

    coordinator.dispose();
    engine.dispose();
  });
}
