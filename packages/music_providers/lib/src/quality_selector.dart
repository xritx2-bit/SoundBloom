import 'package:app_core/app_core.dart';

enum StreamingQualityTier {
  dataSaver('Data Saver'),
  standard('Standard'),
  highQuality('High Quality'),
  lossless('Lossless'),
  hiResLossless('Hi-Res Lossless');

  const StreamingQualityTier(this.label);
  final String label;
}

class AvailableStreamVariant {
  const AvailableStreamVariant({
    required this.tier,
    required this.uri,
    required this.format,
  });

  final StreamingQualityTier tier;
  final String uri;
  final AudioFormat format;
}

/// Selects the highest genuinely available stream quality up to [preference]
/// without ever claiming upsampled/lossy streams are lossless.
abstract final class QualityNegotiator {
  static AvailableStreamVariant? selectBestVariant(
    List<AvailableStreamVariant> variants,
    StreamingQualityTier preference,
  ) {
    if (variants.isEmpty) return null;
    final sorted = List<AvailableStreamVariant>.from(variants)
      ..sort((a, b) => a.tier.index.compareTo(b.tier.index));

    final withinCap = sorted.where((v) => v.tier.index <= preference.index);
    if (withinCap.isNotEmpty) {
      return withinCap.last;
    }
    return sorted.first;
  }
}
