import 'package:app_core/app_core.dart';
import 'package:audio_output/audio_output.dart';
import 'package:test/test.dart';

void main() {
  test('BitPerfectVerifier grants verified status only with lossless + WASAPI Exclusive + bypass', () {
    const flac96 = AudioFormat(
      codec: 'FLAC',
      isLossless: true,
      sampleRateHz: 96000,
      bitDepth: 24,
      channels: 2,
    );

    expect(
      BitPerfectVerifier.evaluate(
        sourceFormat: flac96,
        activeMode: OutputMode.wasapiExclusive,
        bitPerfectRequested: true,
        dspBypassed: true,
        resamplingActive: false,
        outputSampleRateHz: 96000,
        outputBitDepth: 24,
        hardwareConfirmedExclusive: true,
      ),
      BitPerfectStatus.verifiedBitPerfect,
    );

    // Shared mode cannot claim Verified Bit-Perfect
    expect(
      BitPerfectVerifier.evaluate(
        sourceFormat: flac96,
        activeMode: OutputMode.wasapiShared,
        bitPerfectRequested: true,
        dspBypassed: true,
        resamplingActive: false,
        outputSampleRateHz: 96000,
        outputBitDepth: 24,
        hardwareConfirmedExclusive: false,
      ),
      BitPerfectStatus.requestedUnverified,
    );

    // Active EQ/DSP marks path as DSP Processed
    expect(
      BitPerfectVerifier.evaluate(
        sourceFormat: flac96,
        activeMode: OutputMode.wasapiExclusive,
        bitPerfectRequested: true,
        dspBypassed: false,
        resamplingActive: false,
        outputSampleRateHz: 96000,
        outputBitDepth: 24,
        hardwareConfirmedExclusive: true,
      ),
      BitPerfectStatus.dspProcessed,
    );
  });
}
