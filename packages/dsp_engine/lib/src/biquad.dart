import 'dart:math' as math;

enum BiquadFilterType { peak, lowShelf, highShelf }

/// Single parametric EQ filter band.
class EqBand {
  const EqBand({
    required this.frequencyHz,
    required this.gainDb,
    required this.q,
    this.type = BiquadFilterType.peak,
    this.enabled = true,
  });

  final double frequencyHz;
  final double gainDb;
  final double q;
  final BiquadFilterType type;
  final bool enabled;

  EqBand copyWith({
    double? frequencyHz,
    double? gainDb,
    double? q,
    BiquadFilterType? type,
    bool? enabled,
  }) {
    return EqBand(
      frequencyHz: frequencyHz ?? this.frequencyHz,
      gainDb: gainDb ?? this.gainDb,
      q: q ?? this.q,
      type: type ?? this.type,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'frequencyHz': frequencyHz,
        'gainDb': gainDb,
        'q': q,
        'type': type.name,
        'enabled': enabled,
      };

  factory EqBand.fromJson(Map<String, dynamic> json) {
    final typeName = '${json['type'] ?? 'peak'}';
    final resolvedType = BiquadFilterType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => BiquadFilterType.peak,
    );
    return EqBand(
      frequencyHz:
          ((json['frequencyHz'] as num?)?.toDouble() ?? 1000.0).clamp(16.0, 24000.0),
      gainDb: ((json['gainDb'] as num?)?.toDouble() ?? 0.0).clamp(-24.0, 24.0),
      q: ((json['q'] as num?)?.toDouble() ?? 1.41).clamp(0.1, 24.0),
      type: resolvedType,
      enabled: json['enabled'] != false,
    );
  }
}

/// Double-precision (64-bit float) RBJ Audio EQ Cookbook biquad filter.
class BiquadCoefficients {
  const BiquadCoefficients({
    required this.b0,
    required this.b1,
    required this.b2,
    required this.a1,
    required this.a2,
  });

  final double b0;
  final double b1;
  final double b2;
  final double a1;
  final double a2;

  static const BiquadCoefficients identity = BiquadCoefficients(
    b0: 1.0,
    b1: 0.0,
    b2: 0.0,
    a1: 0.0,
    a2: 0.0,
  );

  /// Computes normalized biquad coefficients (`a0 == 1`) for [band] at [sampleRateHz].
  factory BiquadCoefficients.fromBand(EqBand band, int sampleRateHz) {
    if (!band.enabled ||
        band.gainDb.abs() < 1e-6 ||
        sampleRateHz <= 0 ||
        band.frequencyHz <= 0 ||
        band.frequencyHz >= sampleRateHz * 0.495) {
      return identity;
    }

    final a = math.pow(10.0, band.gainDb / 40.0).toDouble();
    final omega = 2.0 * math.pi * band.frequencyHz / sampleRateHz;
    final sinW = math.sin(omega);
    final cosW = math.cos(omega);
    final q = band.q.clamp(0.1, 24.0);
    final alpha = sinW / (2.0 * q);

    late final double b0, b1, b2, a0, a1, a2;

    switch (band.type) {
      case BiquadFilterType.peak:
        b0 = 1.0 + alpha * a;
        b1 = -2.0 * cosW;
        b2 = 1.0 - alpha * a;
        a0 = 1.0 + alpha / a;
        a1 = -2.0 * cosW;
        a2 = 1.0 - alpha / a;
      case BiquadFilterType.lowShelf:
        final sqrtA2Alpha =
            2.0 * math.sqrt(a) * (sinW / 2.0) * math.sqrt((a + 1.0 / a) * (1.0 / q - 1.0) + 2.0);
        // Standard RBJ S=1 / Q shelf formulation
        final shelfAlpha = sinW / 2.0 * math.sqrt((a + 1.0 / a) * (1.0 / q - 1.0) + 2.0);
        final term = shelfAlpha.isNaN ? alpha : 2.0 * math.sqrt(a) * shelfAlpha;
        final _ = sqrtA2Alpha;
        b0 = a * ((a + 1.0) - (a - 1.0) * cosW + term);
        b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cosW);
        b2 = a * ((a + 1.0) - (a - 1.0) * cosW - term);
        a0 = (a + 1.0) + (a - 1.0) * cosW + term;
        a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cosW);
        a2 = (a + 1.0) + (a - 1.0) * cosW - term;
      case BiquadFilterType.highShelf:
        final shelfAlpha = sinW / 2.0 * math.sqrt((a + 1.0 / a) * (1.0 / q - 1.0) + 2.0);
        final term = shelfAlpha.isNaN ? alpha : 2.0 * math.sqrt(a) * shelfAlpha;
        b0 = a * ((a + 1.0) + (a - 1.0) * cosW + term);
        b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cosW);
        b2 = a * ((a + 1.0) + (a - 1.0) * cosW - term);
        a0 = (a + 1.0) - (a - 1.0) * cosW + term;
        a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cosW);
        a2 = (a + 1.0) - (a - 1.0) * cosW - term;
    }

    return BiquadCoefficients(
      b0: b0 / a0,
      b1: b1 / a0,
      b2: b2 / a0,
      a1: a1 / a0,
      a2: a2 / a0,
    );
  }

  /// Exact complex transfer magnitude |H(e^{j*w})| in dB at [freqHz].
  double magnitudeDbAt(double freqHz, int sampleRateHz) {
    if (sampleRateHz <= 0) return 0.0;
    final w = 2.0 * math.pi * freqHz / sampleRateHz;
    final cosW = math.cos(w);
    final sinW = math.sin(w);
    final cos2W = math.cos(2.0 * w);
    final sin2W = math.sin(2.0 * w);

    final numRe = b0 + b1 * cosW + b2 * cos2W;
    final numIm = -(b1 * sinW + b2 * sin2W);
    final denRe = 1.0 + a1 * cosW + a2 * cos2W;
    final denIm = -(a1 * sinW + a2 * sin2W);

    final numMag2 = numRe * numRe + numIm * numIm;
    final denMag2 = denRe * denRe + denIm * denIm;
    if (denMag2 <= 1e-18 || numMag2 <= 1e-18) return -120.0;
    return 10.0 * (math.log(numMag2 / denMag2) / math.ln10);
  }
}

/// Real-time stateful Direct Form II Transposed 64-bit biquad processor (stereo).
class StereoBiquadProcessor {
  StereoBiquadProcessor(this.coeffs);

  final BiquadCoefficients coeffs;
  double _lz1 = 0.0, _lz2 = 0.0;
  double _rz1 = 0.0, _rz2 = 0.0;

  void reset() {
    _lz1 = _lz2 = _rz1 = _rz2 = 0.0;
  }

  double processLeft(double x) {
    final y = coeffs.b0 * x + _lz1;
    _lz1 = coeffs.b1 * x - coeffs.a1 * y + _lz2;
    _lz2 = coeffs.b2 * x - coeffs.a2 * y;
    return y;
  }

  double processRight(double x) {
    final y = coeffs.b0 * x + _rz1;
    _rz1 = coeffs.b1 * x - coeffs.a1 * y + _rz2;
    _rz2 = coeffs.b2 * x - coeffs.a2 * y;
    return y;
  }
}
