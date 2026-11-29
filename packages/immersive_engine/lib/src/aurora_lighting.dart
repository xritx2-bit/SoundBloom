import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

class AuroraSettings {
  const AuroraSettings({
    this.enabled = true,
    this.brightness = 0.72,
    this.saturation = 1.0,
    this.blur = 42.0,
    this.spread = 0.35,
    this.speedSeconds = 10.0,
    this.edgeThickness = 0.22,
    this.cornerIntensity = 0.85,
    this.bassSensitivity = 0.65,
    this.beatSensitivity = 0.5,
    this.cornerOnly = false,
    this.staticLighting = false,
    this.customPalette,
  });

  final bool enabled;
  final double brightness;
  final double saturation;
  final double blur;
  final double spread;
  final double speedSeconds;
  final double edgeThickness;
  final double cornerIntensity;
  final double bassSensitivity;
  final double beatSensitivity;
  final bool cornerOnly;
  final bool staticLighting;
  final List<Color>? customPalette;

  AuroraSettings copyWith({
    bool? enabled,
    double? brightness,
    double? saturation,
    double? blur,
    double? spread,
    double? speedSeconds,
    double? edgeThickness,
    double? cornerIntensity,
    double? bassSensitivity,
    double? beatSensitivity,
    bool? cornerOnly,
    bool? staticLighting,
    List<Color>? customPalette,
  }) {
    return AuroraSettings(
      enabled: enabled ?? this.enabled,
      brightness: brightness ?? this.brightness,
      saturation: saturation ?? this.saturation,
      blur: blur ?? this.blur,
      spread: spread ?? this.spread,
      speedSeconds: speedSeconds ?? this.speedSeconds,
      edgeThickness: edgeThickness ?? this.edgeThickness,
      cornerIntensity: cornerIntensity ?? this.cornerIntensity,
      bassSensitivity: bassSensitivity ?? this.bassSensitivity,
      beatSensitivity: beatSensitivity ?? this.beatSensitivity,
      cornerOnly: cornerOnly ?? this.cornerOnly,
      staticLighting: staticLighting ?? this.staticLighting,
      customPalette: customPalette ?? this.customPalette,
    );
  }
}

/// Extracts dominant artwork colors from raw RGBA pixels without AI dependencies.
abstract final class ArtworkPaletteExtractor {
  static List<Color> extractFromRgba(Uint8List rgbaBytes) {
    if (rgbaBytes.length < 4) {
      return const [Color(0xFF38BDF8), Color(0xFF6366F1), Color(0xFFA855F7)];
    }
    int rSum = 0, gSum = 0, bSum = 0, count = 0;
    int warmR = 0, warmG = 0, warmB = 0, warmN = 0;
    int coolR = 0, coolG = 0, coolB = 0, coolN = 0;

    final step = math.max(1, (rgbaBytes.length ~/ 4) ~/ 256) * 4;
    for (int i = 0; i + 3 < rgbaBytes.length; i += step) {
      final r = rgbaBytes[i];
      final g = rgbaBytes[i + 1];
      final b = rgbaBytes[i + 2];
      final a = rgbaBytes[i + 3];
      if (a < 32) continue;
      rSum += r;
      gSum += g;
      bSum += b;
      count++;
      if (r >= b) {
        warmR += r;
        warmG += g;
        warmB += b;
        warmN++;
      } else {
        coolR += r;
        coolG += g;
        coolB += b;
        coolN++;
      }
    }

    if (count == 0) {
      return const [Color(0xFF38BDF8), Color(0xFF6366F1), Color(0xFFA855F7)];
    }
    final avg = Color.fromARGB(255, rSum ~/ count, gSum ~/ count, bSum ~/ count);
    final warm = warmN > 0
        ? Color.fromARGB(255, warmR ~/ warmN, warmG ~/ warmN, warmB ~/ warmN)
        : avg;
    final cool = coolN > 0
        ? Color.fromARGB(255, coolR ~/ coolN, coolG ~/ coolN, coolB ~/ coolN)
        : avg;
    return [warm, avg, cool];
  }
}

/// Renders smooth corner & full-edge Aurora ambient lighting without harsh strobes.
class AuroraAmbientOverlay extends StatelessWidget {
  const AuroraAmbientOverlay({
    super.key,
    required this.settings,
    required this.palette,
    required this.phase,
    this.bassEnergy = 0.0,
    this.beatPulse = 0.0,
  });

  final AuroraSettings settings;
  final List<Color> palette;
  final double phase; // 0..1 continuous cycle
  final double bassEnergy;
  final double beatPulse;

  @override
  Widget build(BuildContext context) {
    if (!settings.enabled) return const SizedBox.shrink();
    final colors = (settings.customPalette != null && settings.customPalette!.isNotEmpty)
        ? settings.customPalette!
        : palette;
    return IgnorePointer(
      child: CustomPaint(
        painter: _AuroraPainter(
          settings: settings,
          colors: colors,
          phase: settings.staticLighting ? 0.0 : phase,
          bassEnergy: bassEnergy,
          beatPulse: beatPulse,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({
    required this.settings,
    required this.colors,
    required this.phase,
    required this.bassEnergy,
    required this.beatPulse,
  });

  final AuroraSettings settings;
  final List<Color> colors;
  final double phase;
  final double bassEnergy;
  final double beatPulse;

  @override
  void paint(Canvas canvas, Size size) {
    final c0 = _applySaturation(colors[0 % colors.length], settings.saturation);
    final c1 = _applySaturation(colors[1 % colors.length], settings.saturation);
    final c2 = _applySaturation(colors[2 % colors.length], settings.saturation);

    final energyBoost = 1.0 +
        (bassEnergy * settings.bassSensitivity * 0.35 +
                beatPulse * settings.beatSensitivity * 0.20)
            .clamp(0.0, 0.55);
    final baseAlpha = (settings.brightness * settings.cornerIntensity * energyBoost)
        .clamp(0.05, 0.72);

    final shift = math.sin(phase * 2.0 * math.pi) * 0.12;
    final radius = math.max(size.width, size.height) * (0.45 + settings.spread * 0.35);

    void drawCornerGlow(Offset center, Color color) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: baseAlpha),
            color.withValues(alpha: baseAlpha * 0.35),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    drawCornerGlow(Offset(size.width * (0.05 + shift), 0), c0);
    drawCornerGlow(Offset(size.width * (0.95 - shift), 0), c1);
    drawCornerGlow(Offset(0, size.height * (0.95 - shift)), c2);
    drawCornerGlow(Offset(size.width, size.height * (0.95 + shift)), c0);

    if (!settings.cornerOnly) {
      final borderWidth = (settings.edgeThickness * 44.0).clamp(4.0, 28.0);
      final edgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = borderWidth
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, settings.blur * 0.5)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            c0.withValues(alpha: baseAlpha * 0.75),
            c1.withValues(alpha: baseAlpha * 0.75),
            c2.withValues(alpha: baseAlpha * 0.75),
          ],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, edgePaint);
    }
  }

  static Color _applySaturation(Color c, double sat) {
    final hsl = HSLColor.fromColor(c);
    return hsl.withSaturation((hsl.saturation * sat).clamp(0.0, 1.0)).toColor();
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.bassEnergy != bassEnergy ||
      oldDelegate.beatPulse != beatPulse ||
      oldDelegate.settings != settings;
}
