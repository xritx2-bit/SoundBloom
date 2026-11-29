/// Audio encoding and resolution metadata for a track or hardware endpoint.
class AudioFormat {
  const AudioFormat({
    required this.codec,
    required this.isLossless,
    this.sampleRateHz,
    this.bitDepth,
    this.channels,
    this.bitrateKbps,
  });

  final String codec;
  final bool isLossless;
  final int? sampleRateHz;
  final int? bitDepth;
  final int? channels;
  final int? bitrateKbps;

  bool get isHiRes =>
      isLossless &&
      ((sampleRateHz != null && sampleRateHz! > 48000) ||
          (bitDepth != null && bitDepth! > 16));

  String get formattedSummary {
    final parts = <String>[codec.toUpperCase()];
    if (bitDepth != null) {
      parts.add('$bitDepth-bit');
    }
    if (sampleRateHz != null) {
      final khz = sampleRateHz! / 1000.0;
      final label = khz == khz.roundToDouble()
          ? '${khz.toInt()} kHz'
          : '${khz.toStringAsFixed(1)} kHz';
      parts.add(label);
    }
    if (!isLossless && bitrateKbps != null) {
      parts.add('$bitrateKbps kbps');
    }
    return parts.join(' / ');
  }
}
