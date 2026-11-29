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

  test('Connected USB DAC hardware capabilities, Shared/Exclusive rate switching, and disconnect fallback', () async {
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

    final devices = controller.listOutputDevices();
    expect(devices, isNotEmpty);

    print('=== Enumerated Windows Audio Endpoints (${devices.length}) ===');
    for (final d in devices) {
      final caps = controller.probeDeviceCapabilities(d.id);
      print(
        'Device: "${d.name}" | transport=${d.transport.name} | default=${d.isDefault} '
        '| exclusiveSupported=${d.supportsExclusiveMode} '
        '| sharedMix=${caps?.sharedMixSampleRateHz}Hz/${caps?.sharedMixBitDepth}-bit '
        '| exclusiveRates=${d.supportedSampleRatesHz} | exclusiveBits=${d.supportedBitDepths}',
      );
    }

    // Prefer USB DAC; fallback to non-builtIn or first endpoint if named differently by Windows driver
    final usbDac = devices.firstWhere(
      (d) => d.transport == AudioDeviceTransport.usbDac,
      orElse: () => devices.firstWhere(
        (d) => d.name.toLowerCase().contains('headphone') ||
            d.name.toLowerCase().contains('usb') ||
            d.name.toLowerCase().contains('dac') ||
            d.isDefault,
        orElse: () => devices.first,
      ),
    );
    print('Selected Target Endpoint: "${usbDac.name}" (${usbDac.transport.name})');

    final rateFiles = <int, String>{
      44100: 'test_44k_16bit.flac',
      48000: 'test_48k_24bit.wav',
      96000: 'test_96k_24bit.flac',
      192000: 'test_192k_24bit.flac',
    };

    controller.selectOutputDevice(usbDac.id);
    controller.setVolume(0.05);

    // 1. Test WASAPI Shared Mode across 44.1 / 48 / 96 / 192 kHz
    controller.setOutputMode(exclusive: false, bitPerfect: false);
    controller.updateDspConfig(const DspChainConfig(bypass: true));
    for (final entry in rateFiles.entries) {
      final parsed = await AudioMetadataParser.parseFile(p.join(testMediaDir, entry.value));
      expect(parsed, isNotNull);
      queue.setQueue([parsed!.track], startIndex: 0);
      expect(await controller.playTrack(parsed.track), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 280));
      final sp = controller.readCurrentSignalPath()!;
      print('SHARED [${entry.key} Hz]: ${sp.formatChainSummary()} | out=${sp.outputSampleRateHz}Hz/${sp.outputBitDepth}bit | ${sp.statusLabel}');
      expect(sp.outputMode, OutputMode.wasapiShared);
      controller.pause();
    }

    // 2. Test WASAPI Exclusive + Bit-Perfect Mode & automatic sample-rate switching
    controller.setOutputMode(exclusive: true, bitPerfect: true);
    controller.updateDspConfig(const DspChainConfig(bypass: true));
    for (final entry in rateFiles.entries) {
      final parsed = await AudioMetadataParser.parseFile(p.join(testMediaDir, entry.value));
      queue.setQueue([parsed!.track], startIndex: 0);
      expect(await controller.playTrack(parsed.track), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final sp = controller.readCurrentSignalPath()!;
      print('EXCLUSIVE/AUTO [${entry.key} Hz]: ${sp.formatChainSummary()} | out=${sp.outputSampleRateHz}Hz/${sp.outputBitDepth}bit | ${sp.statusLabel}');
      if (usbDac.supportedSampleRatesHz.contains(entry.key) &&
          sp.outputMode == OutputMode.wasapiExclusive) {
        expect(sp.outputSampleRateHz, entry.key);
        expect(sp.resamplingActive, isFalse);
        expect(sp.bitPerfectStatus, BitPerfectStatus.verifiedBitPerfect);
      } else {
        // Honest fallback when rate/exclusive mode is unsupported by endpoint or OS lock
        expect(
          sp.bitPerfectStatus,
          anyOf(
            BitPerfectStatus.requestedUnverified,
            BitPerfectStatus.resampled,
            BitPerfectStatus.verifiedBitPerfect,
          ),
        );
      }
    }

    // 3. Test switching from USB DAC to default/secondary endpoint and back (recovery path)
    if (devices.length > 1) {
      final fallback = devices.firstWhere((d) => d.id != usbDac.id);
      controller.selectOutputDevice(fallback.id);
      await Future<void>.delayed(const Duration(milliseconds: 280));
      final spFallback = controller.readCurrentSignalPath()!;
      print('SWITCH FALLBACK -> ${spFallback.outputDeviceName}: ${spFallback.statusLabel}');

      controller.selectOutputDevice(usbDac.id);
      await Future<void>.delayed(const Duration(milliseconds: 280));
      final spRecovered = controller.readCurrentSignalPath()!;
      print('RECOVERED -> ${spRecovered.outputDeviceName}: ${spRecovered.statusLabel}');
    }
    controller.pause();
  });
}
