import 'biquad.dart';
import 'dsp_config.dart';

class EqProfile {
  const EqProfile({
    required this.id,
    required this.name,
    required this.deviceType,
    required this.config,
    this.isBuiltIn = false,
  });

  final String id;
  final String name;
  final String deviceType; // e.g., 'IEM', 'Headphone', 'General'
  final DspChainConfig config;
  final bool isBuiltIn;
}

/// Parses AutoEQ / EqualizerAPO ParametricEQ `.txt` files into [DspChainConfig].
abstract final class AutoEqParser {
  static final RegExp _preampRegex = RegExp(
    r'^Preamp:\s*([+-]?\d+(?:\.\d+)?)\s*dB',
    caseSensitive: false,
  );
  static final RegExp _filterRegex = RegExp(
    r'^Filter\s+\d+:\s*(ON|OFF)\s+(PK|LSC|HSC|LP|HP)\s+Fc\s+(\d+(?:\.\d+)?)\s*Hz\s+Gain\s+([+-]?\d+(?:\.\d+)?)\s*dB\s+Q\s+(\d+(?:\.\d+)?)',
    caseSensitive: false,
  );

  static EqProfile parseParametricApoText({
    required String id,
    required String name,
    required String rawText,
    String deviceType = 'IEM',
  }) {
    var preampDb = 0.0;
    final bands = <EqBand>[];

    for (final rawLine in rawText.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;

      final preampMatch = _preampRegex.firstMatch(line);
      if (preampMatch != null) {
        preampDb = double.tryParse(preampMatch.group(1)!) ?? 0.0;
        continue;
      }

      final filterMatch = _filterRegex.firstMatch(line);
      if (filterMatch != null) {
        final enabled = filterMatch.group(1)!.toUpperCase() == 'ON';
        final typeToken = filterMatch.group(2)!.toUpperCase();
        final freq = double.parse(filterMatch.group(3)!);
        final gain = double.parse(filterMatch.group(4)!);
        final q = double.parse(filterMatch.group(5)!);

        final type = switch (typeToken) {
          'LSC' => BiquadFilterType.lowShelf,
          'HSC' => BiquadFilterType.highShelf,
          _ => BiquadFilterType.peak,
        };

        bands.add(
          EqBand(
            frequencyHz: freq,
            gainDb: gain,
            q: q,
            type: type,
            enabled: enabled,
          ),
        );
      }
    }

    return EqProfile(
      id: id,
      name: name,
      deviceType: deviceType,
      config: DspChainConfig(
        preampDb: preampDb,
        bands: bands,
      ),
    );
  }
}
