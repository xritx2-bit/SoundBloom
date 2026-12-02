import 'dart:math' as math;

import 'biquad.dart';

/// Complete DSP chain configuration applied to the native audio engine and frequency graph.
class DspChainConfig {
  const DspChainConfig({
    this.bypass = false,
    this.preampDb = 0.0,
    this.balance = 0.0,
    this.crossfeedEnabled = false,
    this.limiterEnabled = true,
    this.bands = const <EqBand>[],
  });

  final bool bypass;
  final double preampDb;
  final double balance; // -1.0 (full left) to +1.0 (full right)
  final bool crossfeedEnabled;
  final bool limiterEnabled;
  final List<EqBand> bands;

  static const List<double> standard10BandFrequencies = <double>[
    31.25,
    62.5,
    125.0,
    250.0,
    500.0,
    1000.0,
    2000.0,
    4000.0,
    8000.0,
    16000.0,
  ];

  /// Computes the exact combined frequency response (dB) across [frequenciesHz].
  List<double> computeFrequencyResponseDb(
    List<double> frequenciesHz, {
    int sampleRateHz = 48000,
  }) {
    if (bypass) {
      return List<double>.filled(frequenciesHz.length, 0.0);
    }
    final coeffs = bands
        .map((b) => BiquadCoefficients.fromBand(b, sampleRateHz))
        .toList(growable: false);

    return frequenciesHz.map((f) {
      var db = preampDb;
      for (final c in coeffs) {
        db += c.magnitudeDbAt(f, sampleRateHz);
      }
      return db;
    }).toList(growable: false);
  }

  /// Calculates recommended negative preamp headroom (dB) to prevent digital clipping.
  double recommendedPreampDb({int sampleRateHz = 48000}) {
    if (bands.isEmpty) return 0.0;
    final probeFreqs = <double>[
      for (int i = 0; i < 64; i++)
        20.0 * math.pow(1000.0, i / 63.0).toDouble(),
    ];
    final coeffs = bands
        .map((b) => BiquadCoefficients.fromBand(b, sampleRateHz))
        .toList(growable: false);

    var maxPeakDb = 0.0;
    for (final f in probeFreqs) {
      var sum = 0.0;
      for (final c in coeffs) {
        sum += c.magnitudeDbAt(f, sampleRateHz);
      }
      if (sum > maxPeakDb) maxPeakDb = sum;
    }
    return maxPeakDb > 0.0 ? -maxPeakDb : 0.0;
  }

  DspChainConfig copyWith({
    bool? bypass,
    double? preampDb,
    double? balance,
    bool? crossfeedEnabled,
    bool? limiterEnabled,
    List<EqBand>? bands,
  }) {
    return DspChainConfig(
      bypass: bypass ?? this.bypass,
      preampDb: preampDb ?? this.preampDb,
      balance: balance ?? this.balance,
      crossfeedEnabled: crossfeedEnabled ?? this.crossfeedEnabled,
      limiterEnabled: limiterEnabled ?? this.limiterEnabled,
      bands: bands ?? this.bands,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'bypass': bypass,
        'preampDb': preampDb,
        'balance': balance,
        'crossfeedEnabled': crossfeedEnabled,
        'limiterEnabled': limiterEnabled,
        'bands': bands.map((b) => b.toJson()).toList(growable: false),
      };

  factory DspChainConfig.fromJson(Map<String, dynamic> json) {
    final rawBands = (json['bands'] as List<dynamic>?) ?? const <dynamic>[];
    return DspChainConfig(
      bypass: json['bypass'] == true,
      preampDb: ((json['preampDb'] as num?)?.toDouble() ?? 0.0).clamp(-24.0, 12.0),
      balance: ((json['balance'] as num?)?.toDouble() ?? 0.0).clamp(-1.0, 1.0),
      crossfeedEnabled: json['crossfeedEnabled'] == true,
      limiterEnabled: json['limiterEnabled'] != false,
      bands: rawBands
          .whereType<Map<String, dynamic>>()
          .map(EqBand.fromJson)
          .toList(growable: false),
    );
  }
}
