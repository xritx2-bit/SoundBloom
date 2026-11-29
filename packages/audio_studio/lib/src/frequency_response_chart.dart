import 'dart:math' as math;

import 'package:design_system/design_system.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:flutter/material.dart';

/// Real-time logarithmic 20 Hz - 20 kHz frequency response visualization solved
/// analytically from the active 64-bit biquad cascade.
class FrequencyResponseChart extends StatelessWidget {
  const FrequencyResponseChart({
    super.key,
    required this.config,
    this.sampleRateHz = 48000,
    this.height = 190,
  });

  final DspChainConfig config;
  final int sampleRateHz;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;

    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _FrequencyResponsePainter(
          config: config,
          sampleRateHz: sampleRateHz,
          accentStart: tokens.iceBlueAccent,
          accentEnd: tokens.violetAccent,
          gridColor: theme.colorScheme.onSurface.withValues(alpha: 0.14),
          labelColor: theme.colorScheme.onSurface.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}

class _FrequencyResponsePainter extends CustomPainter {
  _FrequencyResponsePainter({
    required this.config,
    required this.sampleRateHz,
    required this.accentStart,
    required this.accentEnd,
    required this.gridColor,
    required this.labelColor,
  });

  final DspChainConfig config;
  final int sampleRateHz;
  final Color accentStart;
  final Color accentEnd;
  final Color gridColor;
  final Color labelColor;

  static const double _minFreq = 20.0;
  static const double _maxFreq = 20000.0;
  static const double _minDb = -18.0;
  static const double _maxDb = 18.0;

  double _freqToX(double f, double width) {
    final norm =
        (math.log(f / _minFreq) / math.ln10) / (math.log(_maxFreq / _minFreq) / math.ln10);
    return norm.clamp(0.0, 1.0) * width;
  }

  double _dbToY(double db, double height) {
    final norm = ((_maxDb - db) / (_maxDb - _minDb)).clamp(0.0, 1.0);
    return norm * height;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final padLeft = 34.0;
    final padBottom = 20.0;
    final plotW = math.max(10.0, size.width - padLeft - 8);
    final plotH = math.max(10.0, size.height - padBottom - 8);
    final origin = Offset(padLeft, 4);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    // Horizontal dB lines
    for (final db in const [-12.0, -6.0, 0.0, 6.0, 12.0]) {
      final y = origin.dy + _dbToY(db, plotH);
      canvas.drawLine(
        Offset(origin.dx, y),
        Offset(origin.dx + plotW, y),
        db == 0.0
            ? (Paint()
              ..color = gridColor.withValues(alpha: 0.36)
              ..strokeWidth = 1.2)
            : gridPaint,
      );
      _drawText(
        canvas,
        '${db > 0 ? '+' : ''}${db.toInt()}',
        Offset(2, y - 6),
      );
    }

    // Vertical log-frequency grid lines
    for (final f in const [20.0, 50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0, 20000.0]) {
      final x = origin.dx + _freqToX(f, plotW);
      canvas.drawLine(
        Offset(x, origin.dy),
        Offset(x, origin.dy + plotH),
        gridPaint,
      );
      final label = f >= 1000 ? '${(f / 1000).toInt()}k' : '${f.toInt()}';
      _drawText(canvas, label, Offset(x - 8, origin.dy + plotH + 4));
    }

    // Solve 128 log-spaced points from active biquad filters
    const count = 128;
    final freqs = List<double>.generate(
      count,
      (i) => _minFreq * math.pow(_maxFreq / _minFreq, i / (count - 1)),
    );
    final dbs = config.computeFrequencyResponseDb(
      freqs,
      sampleRateHz: sampleRateHz,
    );

    final path = Path();
    final fillPath = Path();
    final zeroY = origin.dy + _dbToY(0.0, plotH);

    for (int i = 0; i < count; i++) {
      final x = origin.dx + _freqToX(freqs[i], plotW);
      final y = origin.dy + _dbToY(dbs[i], plotH);
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, zeroY);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(origin.dx + plotW, zeroY);
    fillPath.close();

    final rect = Rect.fromLTWH(origin.dx, origin.dy, plotW, plotH);
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          colors: [
            accentStart.withValues(alpha: 0.24),
            accentEnd.withValues(alpha: 0.20),
          ],
        ).createShader(rect),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [accentStart, accentEnd],
        ).createShader(rect),
    );
  }

  void _drawText(Canvas canvas, String text, Offset offset) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: labelColor, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _FrequencyResponsePainter oldDelegate) =>
      oldDelegate.config != config || oldDelegate.sampleRateHz != sampleRateHz;
}
