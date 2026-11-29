import 'package:dsp_engine/dsp_engine.dart';

/// Built-in 10-band, genre, and Harman-inspired EQ presets.
abstract final class BuiltInEqPresets {
  static List<EqBand> tenBandFromGains(List<double> gainsDb) {
    const freqs = DspChainConfig.standard10BandFrequencies;
    return [
      for (int i = 0; i < freqs.length; i++)
        EqBand(
          frequencyHz: freqs[i],
          gainDb: i < gainsDb.length ? gainsDb[i] : 0.0,
          q: 1.41,
          type: BiquadFilterType.peak,
        ),
    ];
  }

  static final List<EqProfile> all = <EqProfile>[
    EqProfile(
      id: 'flat',
      name: 'Flat (Reference)',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: 0.0,
        bands: tenBandFromGains(const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
      ),
    ),
    EqProfile(
      id: 'harman-iem-2019',
      name: 'Harman In-Ear Target (Inspired)',
      deviceType: 'IEM',
      isBuiltIn: true,
      config: const DspChainConfig(
        preampDb: -4.5,
        bands: [
          EqBand(frequencyHz: 105, gainDb: 4.2, q: 0.71, type: BiquadFilterType.lowShelf),
          EqBand(frequencyHz: 220, gainDb: -1.6, q: 1.2),
          EqBand(frequencyHz: 1400, gainDb: 1.8, q: 1.4),
          EqBand(frequencyHz: 3000, gainDb: 3.2, q: 1.8),
          EqBand(frequencyHz: 8000, gainDb: -1.5, q: 2.2),
        ],
      ),
    ),
    EqProfile(
      id: 'harman-oe-2018',
      name: 'Harman Over-Ear Target (Inspired)',
      deviceType: 'Headphone',
      isBuiltIn: true,
      config: const DspChainConfig(
        preampDb: -4.0,
        bands: [
          EqBand(frequencyHz: 95, gainDb: 3.6, q: 0.71, type: BiquadFilterType.lowShelf),
          EqBand(frequencyHz: 250, gainDb: -1.2, q: 1.1),
          EqBand(frequencyHz: 3200, gainDb: 2.4, q: 1.6),
          EqBand(frequencyHz: 9500, gainDb: 1.0, q: 0.71, type: BiquadFilterType.highShelf),
        ],
      ),
    ),
    EqProfile(
      id: 'bass-boost',
      name: 'Bass Boost',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: -5.0,
        bands: tenBandFromGains(const [5.0, 4.0, 2.5, 0.5, 0.0, 0.0, 0.0, 0.0, 0.5, 1.0]),
      ),
    ),
    EqProfile(
      id: 'vocal',
      name: 'Vocal Clarity',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: -3.5,
        bands: tenBandFromGains(const [-1.5, -1.0, 0.0, 1.0, 2.5, 3.5, 3.0, 1.5, 0.5, 0.0]),
      ),
    ),
    EqProfile(
      id: 'rock',
      name: 'Rock',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: -4.5,
        bands: tenBandFromGains(const [4.0, 3.0, 1.5, -0.5, -1.5, 0.5, 2.5, 3.5, 4.0, 3.0]),
      ),
    ),
    EqProfile(
      id: 'pop',
      name: 'Pop',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: -4.0,
        bands: tenBandFromGains(const [2.0, 3.0, 2.0, 0.5, -1.0, 0.5, 2.0, 3.0, 2.5, 1.5]),
      ),
    ),
    EqProfile(
      id: 'classical',
      name: 'Classical',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: -3.0,
        bands: tenBandFromGains(const [2.5, 1.5, 0.5, 0.0, -0.5, 0.0, 1.0, 2.0, 2.5, 3.0]),
      ),
    ),
    EqProfile(
      id: 'jazz',
      name: 'Jazz',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: -3.5,
        bands: tenBandFromGains(const [2.5, 2.0, 1.0, 1.5, -1.0, 1.0, 2.0, 2.5, 2.0, 1.5]),
      ),
    ),
    EqProfile(
      id: 'electronic',
      name: 'Electronic',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: -5.0,
        bands: tenBandFromGains(const [4.5, 3.5, 1.5, 0.0, -1.5, 0.5, 1.5, 3.0, 4.0, 4.5]),
      ),
    ),
    EqProfile(
      id: 'acoustic',
      name: 'Acoustic',
      deviceType: 'General',
      isBuiltIn: true,
      config: DspChainConfig(
        preampDb: -3.0,
        bands: tenBandFromGains(const [2.0, 1.5, 1.0, 0.5, 1.5, 2.0, 2.5, 2.0, 1.5, 1.0]),
      ),
    ),
  ];
}
