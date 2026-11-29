import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

import 'audio_analyzer.dart';

enum VisualizerStyle {
  spectrumBars('Spectrum Bars'),
  circularSpectrum('Circular Spectrum'),
  waveform('Waveform'),
  fluidWaves('Fluid Gradient Waves'),
  minimalPulse('Minimal Pulse'),
  subtleParticles('Subtle Particles'),
  rotatingVinyl('Rotating Vinyl'),
  artworkOnly('Album Artwork'),
  auroraOnly('Aurora Only');

  const VisualizerStyle(this.label);
  final String label;
}

/// Audio-reactive visualizer widget synchronized to real PCM analysis when available.
class SoundBloomVisualizer extends StatelessWidget {
  const SoundBloomVisualizer({
    super.key,
    required this.style,
    required this.analysis,
    required this.phase,
    this.intensity = 1.0,
    this.artwork,
  });

  final VisualizerStyle style;
  final AudioAnalysisFrame analysis;
  final double phase;
  final double intensity;
  final Widget? artwork;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<SoundBloomGlassTokens>()!;
    if (style == VisualizerStyle.auroraOnly) {
      return const SizedBox.shrink();
    }
    if (style == VisualizerStyle.artworkOnly) {
      return Center(child: artwork ?? const SoundBloomBrandMark(size: 180));
    }
    if (style == VisualizerStyle.rotatingVinyl) {
      return Center(
        child: Transform.rotate(
          angle: phase * 2 * math.pi,
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF0A0F1A),
              border: Border.all(color: tokens.iceBlueAccent.withValues(alpha: 0.4), width: 3),
            ),
            child: Center(
              child: ClipOval(
                child: SizedBox(
                  width: 110,
                  height: 110,
                  child: artwork ?? const SoundBloomBrandMark(size: 72),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return CustomPaint(
      painter: _VisualizerPainter(
        style: style,
        analysis: analysis,
        phase: phase,
        intensity: intensity,
        colorA: tokens.iceBlueAccent,
        colorB: tokens.violetAccent,
      ),
      child: const SizedBox.expand(),
    );
  }
}

class _VisualizerPainter extends CustomPainter {
  _VisualizerPainter({
    required this.style,
    required this.analysis,
    required this.phase,
    required this.intensity,
    required this.colorA,
    required this.colorB,
  });

  final VisualizerStyle style;
  final AudioAnalysisFrame analysis;
  final double phase;
  final double intensity;
  final Color colorA;
  final Color colorB;

  @override
  void paint(Canvas canvas, Size size) {
    final bins = analysis.isLivePcmAvailable && analysis.spectrumBins.isNotEmpty
        ? analysis.spectrumBins
        : List<double>.filled(32, 0.08);
    final wave = analysis.isLivePcmAvailable && analysis.waveform.isNotEmpty
        ? analysis.waveform
        : List<double>.filled(64, 0.0);

    final paint = Paint()
      ..shader = LinearGradient(
        colors: [colorA, colorB],
      ).createShader(Offset.zero & size);

    switch (style) {
      case VisualizerStyle.spectrumBars:
        final barW = size.width / (bins.length * 1.45);
        final step = size.width / bins.length;
        for (int i = 0; i < bins.length; i++) {
          final h = (bins[i] * intensity * size.height * 0.72).clamp(4.0, size.height);
          final rect = RRect.fromRectAndRadius(
            Rect.fromLTWH(i * step + (step - barW) / 2, size.height - h, barW, h),
            const Radius.circular(4),
          );
          canvas.drawRRect(rect, paint);
        }
      case VisualizerStyle.circularSpectrum:
        final center = size.center(Offset.zero);
        final baseR = math.min(size.width, size.height) * 0.24;
        for (int i = 0; i < bins.length; i++) {
          final ang = (i / bins.length) * 2 * math.pi - math.pi / 2;
          final len = (bins[i] * intensity * baseR * 0.95).clamp(4.0, baseR);
          final p0 = Offset(center.dx + math.cos(ang) * baseR, center.dy + math.sin(ang) * baseR);
          final p1 = Offset(center.dx + math.cos(ang) * (baseR + len), center.dy + math.sin(ang) * (baseR + len));
          canvas.drawLine(p0, p1, paint..strokeWidth = 4..strokeCap = StrokeCap.round);
        }
      case VisualizerStyle.waveform:
        final path = Path();
        for (int i = 0; i < wave.length; i++) {
          final x = (i / math.max(1, wave.length - 1)) * size.width;
          final y = size.height / 2 + wave[i] * intensity * size.height * 0.42;
          if (i == 0) path.moveTo(x, y); else path.lineTo(x, y);
        }
        canvas.drawPath(path, paint..style = PaintingStyle.stroke..strokeWidth = 2.6);
      case VisualizerStyle.fluidWaves:
        final path = Path();
        for (int i = 0; i <= 64; i++) {
          final t = i / 64.0;
          final x = t * size.width;
          final amp = (0.12 + analysis.bassEnergy * 0.25 * intensity) * size.height;
          final y = size.height * 0.6 + math.sin(t * 6.0 + phase * 2 * math.pi) * amp;
          if (i == 0) path.moveTo(x, y); else path.lineTo(x, y);
        }
        canvas.drawPath(path, paint..style = PaintingStyle.stroke..strokeWidth = 3.0);
      case VisualizerStyle.minimalPulse:
        final r = math.min(size.width, size.height) * (0.16 + analysis.rms * 0.22 * intensity);
        canvas.drawCircle(
          size.center(Offset.zero),
          r,
          paint..style = PaintingStyle.stroke..strokeWidth = 2.5,
        );
      case VisualizerStyle.subtleParticles:
        for (int i = 0; i < 24; i++) {
          final px = ((i * 73 + phase * 200) % 100) / 100.0 * size.width;
          final py = ((i * 37 + (analysis.trebleEnergy * 40)) % 100) / 100.0 * size.height;
          canvas.drawCircle(
            Offset(px, py),
            2.0 + analysis.bassEnergy * 3.0 * intensity,
            paint..style = PaintingStyle.fill,
          );
        }
      case VisualizerStyle.rotatingVinyl:
      case VisualizerStyle.artworkOnly:
      case VisualizerStyle.auroraOnly:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _VisualizerPainter oldDelegate) => true;
}
