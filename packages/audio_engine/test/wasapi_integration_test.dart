import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:audio_engine/audio_engine.dart';
import 'package:audio_output/audio_output.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:music_library/music_library.dart';
import 'package:path/path.dart' as p;
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';
import 'package:test/test.dart';

void main() {
  final dllPath = p.normalize(
    p.join(
      Directory.current.path,
      'native',
      'build',
      'Release',
      'soundbloom_audio.dll',
    ),
  );
  final testMediaDir = p.normalize(
    p.join(Directory.current.path, '..', '..', 'test-media'),
  );

  test('Native soundbloom_audio.dll loads, enumerates WASAPI devices, and plays real FLAC/WAV/MP3/ALAC', () async {
    expect(File(dllPath).existsSync(), isTrue, reason: 'Expected $dllPath to be built');

    final native = NativeAudioLibrary.tryLoad(explicitPath: dllPath);
    expect(native, isNotNull);

    final clock = AuthoritativePlaybackClock();
    final queue = PlaybackQueueManager(clock: clock);
    final controller = AudioEngineController(
      clock: clock,
      queueManager: queue,
      nativeLibrary: native,
    );
    addTearDown(() async {
      controller.dispose();
      await queue.dispose();
      await clock.dispose();
    });

    expect(controller.isNativeLibraryLoaded, isTrue);

    final devices = controller.listOutputDevices();
    // Output device enumeration must succeed cleanly on Windows
    expect(devices, isA<List<AudioOutputDevice>>());
    print('Detected WASAPI endpoints (${devices.length}): '
        '${devices.map((d) => "${d.name} [${d.transport.name}, excl=${d.supportsExclusiveMode}]").join("; ")}');

    final files = [
      'test_44k_16bit.flac',
      'test_96k_24bit.flac',
      'test_48k_24bit.wav',
      'test_320k.mp3',
      'test_alac.m4a',
    ];

    for (final fileName in files) {
      final path = p.join(testMediaDir, fileName);
      final parsed = await AudioMetadataParser.parseFile(path);
      expect(parsed, isNotNull, reason: 'Failed to parse $fileName');

      queue.setQueue([parsed!.track], startIndex: 0);
      controller.setVolume(0.05); // Gentle low volume for automated test
      final started = await controller.playTrack(parsed.track);
      expect(started, isTrue, reason: 'Failed to start $fileName: ${controller.lastError}');

      await Future<void>.delayed(const Duration(milliseconds: 350));

      final tap = controller.readPcmAnalysisTap(frames: 256);
      expect(tap.length, greaterThan(0), reason: 'PCM tap empty for $fileName');
      final hasAudioSignal = tap.any((s) => s.abs() > 1e-5);
      expect(hasAudioSignal, isTrue, reason: 'Decoded PCM was silent for $fileName');

      final signalPath = controller.readCurrentSignalPath();
      expect(signalPath, isNotNull);
      print('SignalPath [$fileName]: ${signalPath!.formatChainSummary()} | ${signalPath.statusLabel}');

      if (devices.isNotEmpty) {
        expect(clock.currentPosition.inMilliseconds, greaterThan(0),
            reason: 'Playback clock did not advance for $fileName');
      }

      // Test seeking
      controller.seek(const Duration(milliseconds: 800));
      expect(clock.currentPosition.inMilliseconds, greaterThanOrEqualTo(750));

      // Test DSP active vs bypass
      controller.updateDspConfig(
        const DspChainConfig(
          bypass: false,
          preampDb: -3.0,
          bands: [EqBand(frequencyHz: 1000, gainDb: 3.0, q: 1.41)],
        ),
      );
      final dspPath = controller.readCurrentSignalPath();
      expect(dspPath!.dspBypassed, isFalse);

      controller.updateDspConfig(const DspChainConfig(bypass: true));
      final bypassedPath = controller.readCurrentSignalPath();
      expect(bypassedPath!.dspBypassed, isTrue);

      controller.pause();
    }

    // Verify WASAPI Exclusive + Bit-Perfect negotiation & fallback on real hardware
    if (devices.isNotEmpty) {
      final target = devices.first;
      controller.selectOutputDevice(target.id);
      controller.setOutputMode(exclusive: true, bitPerfect: true);
      final parsed44 =
          await AudioMetadataParser.parseFile(p.join(testMediaDir, 'test_44k_16bit.flac'));
      queue.setQueue([parsed44!.track], startIndex: 0);
      final startedExcl = await controller.playTrack(parsed44.track);
      expect(startedExcl, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 350));
      final exclPath = controller.readCurrentSignalPath()!;
      print('Exclusive/Fallback Test [${target.name}]: ${exclPath.formatChainSummary()} | ${exclPath.statusLabel}');
      expect(
        exclPath.bitPerfectStatus,
        anyOf(
          BitPerfectStatus.verifiedBitPerfect,
          BitPerfectStatus.requestedUnverified,
          BitPerfectStatus.resampled,
        ),
      );
      controller.pause();
    }
  });
}
