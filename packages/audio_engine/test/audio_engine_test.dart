import 'dart:ffi';

import 'package:app_core/app_core.dart';
import 'package:audio_engine/audio_engine.dart';
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';
import 'package:test/test.dart';

void main() {
  test('Native FFI struct layouts compile and AudioEngineController handles missing DLL honestly', () {
    expect(sizeOf<SbDeviceInfo>(), greaterThan(512));
    expect(sizeOf<SbDspSettings>(), greaterThan(100));
    expect(sizeOf<SbSignalPathReport>(), greaterThan(280));
    expect(sizeOf<SbEngineTelemetry>(), greaterThan(280));

    final clock = AuthoritativePlaybackClock();
    final queue = PlaybackQueueManager(clock: clock);
    final controller = AudioEngineController(clock: clock, queueManager: queue);
    addTearDown(controller.dispose);

    // Must never fabricate devices or bit-perfect signal paths when native DLL is absent
    if (!controller.isNativeLibraryLoaded) {
      expect(controller.listOutputDevices(), isEmpty);
      expect(controller.readCurrentSignalPath(), isNull);
    }
  });

  test('AudioEngineController reports error rather than faking playback on empty track URI', () async {
    final clock = AuthoritativePlaybackClock();
    final queue = PlaybackQueueManager(clock: clock);
    final controller = AudioEngineController(clock: clock, queueManager: queue);
    addTearDown(controller.dispose);

    const track = Track(
      id: 'no-uri',
      providerId: 'local',
      title: 'Missing URI',
      artist: 'Test',
      album: 'Test',
      duration: Duration(seconds: 5),
      format: AudioFormat(codec: 'FLAC', isLossless: true),
    );
    final ok = await controller.playTrack(track);
    expect(ok, isFalse);
    expect(controller.lastError, isNotNull);
  });
}
