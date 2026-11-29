import 'audio_format.dart';

enum BitPerfectStatus {
  verifiedBitPerfect,
  requestedUnverified,
  standardPlayback,
  dspProcessed,
  resampled,
  unsupportedConfiguration,
}

enum OutputMode {
  wasapiShared,
  wasapiExclusive,
  androidNative,
  unknown,
}

/// Real-time signal path reported directly from the audio engine.
class SignalPath {
  const SignalPath({
    required this.sourceFormat,
    required this.decoderOutputDescription,
    required this.dspBypassed,
    required this.activeDspStages,
    required this.resamplingActive,
    required this.outputDeviceName,
    required this.outputMode,
    required this.bitPerfectStatus,
    this.outputSampleRateHz,
    this.outputBitDepth,
    this.resamplerDescription,
  });

  final AudioFormat sourceFormat;
  final String decoderOutputDescription;
  final bool dspBypassed;
  final List<String> activeDspStages;
  final bool resamplingActive;
  final String? resamplerDescription;
  final String outputDeviceName;
  final OutputMode outputMode;
  final int? outputSampleRateHz;
  final int? outputBitDepth;
  final BitPerfectStatus bitPerfectStatus;

  String get modeLabel => switch (outputMode) {
        OutputMode.wasapiShared => 'WASAPI Shared',
        OutputMode.wasapiExclusive => 'WASAPI Exclusive',
        OutputMode.androidNative => 'Android Audio',
        OutputMode.unknown => 'Unknown Mode',
      };

  String get statusLabel => switch (bitPerfectStatus) {
        BitPerfectStatus.verifiedBitPerfect => 'Verified Bit-Perfect',
        BitPerfectStatus.requestedUnverified =>
          'Bit-Perfect Requested (Unverified)',
        BitPerfectStatus.standardPlayback => 'Standard Playback',
        BitPerfectStatus.dspProcessed => 'DSP Processed',
        BitPerfectStatus.resampled => 'Resampled Playback',
        BitPerfectStatus.unsupportedConfiguration =>
          'Unsupported Output Configuration',
      };

  String formatChainSummary() {
    final dspText = dspBypassed
        ? 'DSP Bypassed'
        : (activeDspStages.isEmpty
            ? 'DSP Active'
            : activeDspStages.join(' + '));
    final resampleText = resamplingActive
        ? (resamplerDescription ?? 'Resampled')
        : 'Native Rate';
    return '${sourceFormat.formattedSummary} -> $decoderOutputDescription -> '
        '$dspText -> $resampleText -> $modeLabel -> $outputDeviceName';
  }
}
