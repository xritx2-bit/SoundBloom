import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

void main() {
  group('AudioFormat', () {
    test('detects Hi-Res lossless correctly', () {
      const hiRes = AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 96000,
        bitDepth: 24,
        channels: 2,
      );
      expect(hiRes.isHiRes, isTrue);
      expect(hiRes.formattedSummary, 'FLAC / 24-bit / 96 kHz');

      const cd = AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 44100,
        bitDepth: 16,
        channels: 2,
      );
      expect(cd.isHiRes, isFalse);
      expect(cd.formattedSummary, 'FLAC / 16-bit / 44.1 kHz');
    });
  });

  group('SignalPath', () {
    test('formats verified bit-perfect chain accurately', () {
      const path = SignalPath(
        sourceFormat: AudioFormat(
          codec: 'FLAC',
          isLossless: true,
          sampleRateHz: 96000,
          bitDepth: 24,
          channels: 2,
        ),
        decoderOutputDescription: 'Native PCM',
        dspBypassed: true,
        activeDspStages: [],
        resamplingActive: false,
        outputDeviceName: 'USB DAC',
        outputMode: OutputMode.wasapiExclusive,
        outputSampleRateHz: 96000,
        outputBitDepth: 24,
        bitPerfectStatus: BitPerfectStatus.verifiedBitPerfect,
      );

      expect(
        path.formatChainSummary(),
        'FLAC / 24-bit / 96 kHz -> Native PCM -> DSP Bypassed -> Native Rate -> WASAPI Exclusive -> USB DAC',
      );
      expect(path.statusLabel, 'Verified Bit-Perfect');
    });
  });
}
