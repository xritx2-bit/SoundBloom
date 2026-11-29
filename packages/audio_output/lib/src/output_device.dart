import 'package:app_core/app_core.dart';

enum AudioDeviceTransport {
  builtIn,
  usbDac,
  bluetooth,
  hdmiOrDisplayPort,
  virtualOrOther,
}

/// Hardware audio endpoint metadata reported by Windows WASAPI or platform audio.
class AudioOutputDevice {
  const AudioOutputDevice({
    required this.id,
    required this.name,
    required this.transport,
    this.isDefault = false,
    this.supportsExclusiveMode = false,
    this.supportedSampleRatesHz = const <int>[],
    this.supportedBitDepths = const <int>[],
    this.maxChannels = 2,
  });

  final String id;
  final String name;
  final AudioDeviceTransport transport;
  final bool isDefault;
  final bool supportsExclusiveMode;
  final List<int> supportedSampleRatesHz;
  final List<int> supportedBitDepths;
  final int maxChannels;

  bool supportsFormat(int sampleRateHz, int bitDepth) {
    final srOk = supportedSampleRatesHz.isEmpty ||
        supportedSampleRatesHz.contains(sampleRateHz);
    final bdOk =
        supportedBitDepths.isEmpty || supportedBitDepths.contains(bitDepth);
    return srOk && bdOk;
  }
}

/// Pure, verifiable evaluation of bit-perfect eligibility & fallback rules.
abstract final class BitPerfectVerifier {
  static BitPerfectStatus evaluate({
    required AudioFormat sourceFormat,
    required OutputMode activeMode,
    required bool bitPerfectRequested,
    required bool dspBypassed,
    required bool resamplingActive,
    required int? outputSampleRateHz,
    required int? outputBitDepth,
    required bool hardwareConfirmedExclusive,
  }) {
    if (!dspBypassed) {
      return BitPerfectStatus.dspProcessed;
    }
    if (resamplingActive ||
        (sourceFormat.sampleRateHz != null &&
            outputSampleRateHz != null &&
            sourceFormat.sampleRateHz != outputSampleRateHz)) {
      return BitPerfectStatus.resampled;
    }
    if (!bitPerfectRequested) {
      return BitPerfectStatus.standardPlayback;
    }
    if (activeMode != OutputMode.wasapiExclusive) {
      return BitPerfectStatus.requestedUnverified;
    }
    if (!sourceFormat.isLossless || !hardwareConfirmedExclusive) {
      return BitPerfectStatus.requestedUnverified;
    }
    final srcBits = sourceFormat.bitDepth;
    if (srcBits != null && outputBitDepth != null && outputBitDepth < srcBits) {
      return BitPerfectStatus.requestedUnverified;
    }
    return BitPerfectStatus.verifiedBitPerfect;
  }
}
