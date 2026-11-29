import 'dart:math' as math;

import 'package:dsp_engine/dsp_engine.dart';
import 'package:test/test.dart';

void main() {
  test('BiquadCoefficients accurately boosts peak frequency and solves response', () {
    const band = EqBand(
      frequencyHz: 1000.0,
      gainDb: 6.0,
      q: 1.41,
      type: BiquadFilterType.peak,
    );
    const config = DspChainConfig(preampDb: -6.0, bands: [band]);
    final response = config.computeFrequencyResponseDb(
      [100.0, 1000.0, 10000.0],
      sampleRateHz: 48000,
    );

    // At 1000 Hz, +6 dB filter + -6 dB preamp = ~0 dB; off-center ~ -6 dB
    expect(response[1], closeTo(0.0, 0.05));
    expect(response[0], closeTo(-6.0, 0.2));
    expect(response[2], closeTo(-6.0, 0.2));

    // Verify time-domain 1kHz sine wave gain matches ~+6 dB before preamp
    final proc = StereoBiquadProcessor(BiquadCoefficients.fromBand(band, 48000));
    double maxOut = 0.0;
    for (int i = 0; i < 4800; i++) {
      final sample = 0.25 * math.sin(2.0 * math.pi * 1000.0 * i / 48000.0);
      final out = proc.processLeft(sample);
      if (i > 2400) maxOut = math.max(maxOut, out.abs());
    }
    final gainDb = 20.0 * (math.log(maxOut / 0.25) / math.ln10);
    expect(gainDb, closeTo(6.0, 0.15));
  });

  test('AutoEqParser imports real EqualizerAPO ParametricEQ format and DSP bypass returns flat 0 dB', () {
    const rawAutoEq = '''
Preamp: -4.2 dB
Filter 1: ON LSC Fc 105 Hz Gain 3.8 dB Q 0.70
Filter 2: ON PK Fc 2800 Hz Gain -2.5 dB Q 2.10
Filter 3: OFF PK Fc 6000 Hz Gain 4.0 dB Q 3.00
''';
    final profile = AutoEqParser.parseParametricApoText(
      id: 'moondrop-blessing3',
      name: 'Moondrop Blessing 3 (Harman Target)',
      rawText: rawAutoEq,
    );

    expect(profile.config.preampDb, -4.2);
    expect(profile.config.bands, hasLength(3));
    expect(profile.config.bands[0].type, BiquadFilterType.lowShelf);
    expect(profile.config.bands[2].enabled, isFalse);

    final bypassed = profile.config.copyWith(bypass: true);
    expect(
      bypassed.computeFrequencyResponseDb([105, 2800, 6000]),
      everyElement(0.0),
    );
  });
}
