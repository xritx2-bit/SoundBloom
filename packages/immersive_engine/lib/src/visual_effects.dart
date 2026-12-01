import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

import 'audio_analyzer.dart';

/// Two independently selectable Now Playing layouts.
enum NowPlayingLayout {
  immersiveArtwork('immersiveArtwork', 'Immersive Artwork'),
  lyricsFocus('lyricsFocus', 'Lyrics Focus');

  const NowPlayingLayout(this.id, this.label);
  final String id;
  final String label;

  static NowPlayingLayout fromSerialized(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'lyricsfocus' || 'lyrics_focus' || 'p2' || 'lyricsonly' =>
        NowPlayingLayout.lyricsFocus,
      _ => NowPlayingLayout.immersiveArtwork,
    };
  }
}

/// Five SoundBloom music-reactive visual effects (plus Off).
enum MusicReactiveEffect {
  off('off', 'Off'),
  pulseRing('pulseRing', 'Pulse Ring'),
  liquidMotion('liquidMotion', 'Liquid Motion'),
  waveform('waveform', 'Waveform'),
  silkFlow('silkFlow', 'Silk Flow'),
  ripple('ripple', 'Ripple');

  const MusicReactiveEffect(this.id, this.label);
  final String id;
  final String label;

  static MusicReactiveEffect fromSerialized(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'off' || 'none' || 'artworkonly' || 'auroraonly' => MusicReactiveEffect.off,
      'pulsering' || 'pulse_ring' || 'e1' || 'circularspectrum' =>
        MusicReactiveEffect.pulseRing,
      'liquidmotion' || 'liquid_motion' || 'e2' || 'fluidwaves' || 'spectrumbars' =>
        MusicReactiveEffect.liquidMotion,
      'waveform' || 'e4' => MusicReactiveEffect.waveform,
      'silkflow' || 'silk_flow' || 'e6' => MusicReactiveEffect.silkFlow,
      'ripple' || 'e8' || 'minimalpulse' || 'subtleparticles' =>
        MusicReactiveEffect.ripple,
      _ => MusicReactiveEffect.liquidMotion,
    };
  }
}

/// Three selectable album artwork effects (plus Off).
enum ArtworkEffect {
  off('off', 'Off'),
  floatingArtwork('floatingArtwork', 'Floating Artwork'),
  artworkDiffusion('artworkDiffusion', 'Artwork Diffusion'),
  cinematicDepth('cinematicDepth', 'Cinematic Depth');

  const ArtworkEffect(this.id, this.label);
  final String id;
  final String label;

  static ArtworkEffect fromSerialized(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'off' || 'none' => ArtworkEffect.off,
      'floatingartwork' || 'floating_artwork' || 'a1' =>
        ArtworkEffect.floatingArtwork,
      'artworkdiffusion' || 'artwork_diffusion' || 'a2' =>
        ArtworkEffect.artworkDiffusion,
      'cinematicdepth' || 'cinematic_depth' || 'a4' =>
        ArtworkEffect.cinematicDepth,
      _ => ArtworkEffect.artworkDiffusion,
    };
  }
}

/// Supported album artwork container shapes.
enum ArtworkShape {
  rounded('rounded', 'Rounded'),
  square('square', 'Square'),
  circle('circle', 'Circle');

  const ArtworkShape(this.id, this.label);
  final String id;
  final String label;

  static ArtworkShape fromSerialized(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'square' => ArtworkShape.square,
      'circle' => ArtworkShape.circle,
      _ => ArtworkShape.rounded,
    };
  }
}

/// Extracted dominant & accent palette from album artwork bytes.
class ArtworkPalette {
  const ArtworkPalette({
    required this.dominant,
    required this.accent,
    required this.muted,
  });

  final Color dominant;
  final Color accent;
  final Color muted;

  static ArtworkPalette fallback(SoundBloomGlassTokens tokens) => ArtworkPalette(
        dominant: tokens.accentColor,
        accent: tokens.secondaryAccent,
        muted: tokens.accentColor.withValues(alpha: 0.45),
      );
}

/// Extracts bounded quantized color palettes from album artwork image bytes.
abstract final class ArtworkColorExtractor {
  static final Map<String, ArtworkPalette> _cache = <String, ArtworkPalette>{};

  static Future<ArtworkPalette?> extractFromPath(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return null;
    final cached = _cache[filePath];
    if (cached != null) return cached;
    try {
      final f = File(filePath);
      if (!await f.exists()) return null;
      final bytes = await f.readAsBytes();
      final palette = await extractFromBytes(bytes);
      if (palette != null) {
        if (_cache.length >= 64) {
          _cache.remove(_cache.keys.first);
        }
        _cache[filePath] = palette;
      }
      return palette;
    } catch (_) {
      return null;
    }
  }

  static Future<ArtworkPalette?> extractFromBytes(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) return null;
    try {
      final completer = Completer<ui.Image>();
      ui.decodeImageFromList(bytes, (img) => completer.complete(img));
      final img = await completer.future.timeout(const Duration(seconds: 2));
      final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = img.width;
      final h = img.height;
      img.dispose();
      if (byteData == null) return null;

      final data = byteData.buffer.asUint8List();
      final stride = math.max(1, (w * h) ~/ 256);
      final buckets = <int, _ColorBucket>{};

      for (int idx = 0; idx < w * h; idx += stride) {
        final offset = idx * 4;
        if (offset + 3 >= data.length) break;
        final a = data[offset + 3];
        if (a < 160) continue;
        final r = data[offset];
        final g = data[offset + 1];
        final b = data[offset + 2];
        final qr = r >> 4;
        final qg = g >> 4;
        final qb = b >> 4;
        final key = (qr << 8) | (qg << 4) | qb;
        final bucket = buckets.putIfAbsent(key, () => _ColorBucket());
        bucket.rSum += r;
        bucket.gSum += g;
        bucket.bSum += b;
        bucket.count++;
      }

      if (buckets.isEmpty) return null;
      final sorted = buckets.values.toList()
        ..sort((a, b) => b.score.compareTo(a.score));

      Color toColor(_ColorBucket b) => Color.fromARGB(
            255,
            (b.rSum ~/ b.count).clamp(0, 255),
            (b.gSum ~/ b.count).clamp(0, 255),
            (b.bSum ~/ b.count).clamp(0, 255),
          );

      final dominant = toColor(sorted.first);
      final accent = sorted.length > 1 ? toColor(sorted[1]) : dominant;
      final muted = Color.lerp(dominant, accent, 0.5) ?? dominant;
      return ArtworkPalette(dominant: dominant, accent: accent, muted: muted);
    } catch (_) {
      return null;
    }
  }
}

class _ColorBucket {
  int rSum = 0;
  int gSum = 0;
  int bSum = 0;
  int count = 0;

  double get score {
    if (count == 0) return 0;
    final r = rSum / count;
    final g = gSum / count;
    final b = bSum / count;
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final sat = maxC > 0 ? (maxC - minC) / maxC : 0.0;
    return count * (1.0 + sat * 1.4);
  }
}

/// Configuration for the centralized music-reactive visual effects system.
class VisualEffectConfig {
  const VisualEffectConfig({
    this.effect = MusicReactiveEffect.liquidMotion,
    this.intensity = 0.72,
    this.speed = 1.0,
    this.sensitivity = 1.0,
    this.opacity = 0.75,
    this.useArtworkColors = true,
    this.primaryColorHex,
    this.secondaryColorHex,
    this.ringThickness = 3.0,
    this.ringRadiusFactor = 0.78,
    this.liquidComplexity = 3,
    this.waveformThickness = 2.5,
    this.waveformMirrored = true,
    this.waveformFilled = true,
    this.silkRibbonCount = 3,
    this.rippleMaxCount = 4,
    this.rippleThickness = 2.5,
    this.rippleSizeFactor = 0.9,
  });

  final MusicReactiveEffect effect;
  final double intensity;
  final double speed;
  final double sensitivity;
  final double opacity;
  final bool useArtworkColors;
  final int? primaryColorHex;
  final int? secondaryColorHex;
  final double ringThickness;
  final double ringRadiusFactor;
  final int liquidComplexity;
  final double waveformThickness;
  final bool waveformMirrored;
  final bool waveformFilled;
  final int silkRibbonCount;
  final int rippleMaxCount;
  final double rippleThickness;
  final double rippleSizeFactor;

  VisualEffectConfig copyWith({
    MusicReactiveEffect? effect,
    double? intensity,
    double? speed,
    double? sensitivity,
    double? opacity,
    bool? useArtworkColors,
    int? primaryColorHex,
    int? secondaryColorHex,
    double? ringThickness,
    double? ringRadiusFactor,
    int? liquidComplexity,
    double? waveformThickness,
    bool? waveformMirrored,
    bool? waveformFilled,
    int? silkRibbonCount,
    int? rippleMaxCount,
    double? rippleThickness,
    double? rippleSizeFactor,
  }) {
    return VisualEffectConfig(
      effect: effect ?? this.effect,
      intensity: (intensity ?? this.intensity).clamp(0.15, 1.5),
      speed: (speed ?? this.speed).clamp(0.2, 2.0),
      sensitivity: (sensitivity ?? this.sensitivity).clamp(0.3, 2.0),
      opacity: (opacity ?? this.opacity).clamp(0.1, 1.0),
      useArtworkColors: useArtworkColors ?? this.useArtworkColors,
      primaryColorHex: primaryColorHex ?? this.primaryColorHex,
      secondaryColorHex: secondaryColorHex ?? this.secondaryColorHex,
      ringThickness: (ringThickness ?? this.ringThickness).clamp(1.5, 8.0),
      ringRadiusFactor: (ringRadiusFactor ?? this.ringRadiusFactor).clamp(0.55, 0.96),
      liquidComplexity: (liquidComplexity ?? this.liquidComplexity).clamp(2, 6),
      waveformThickness: (waveformThickness ?? this.waveformThickness).clamp(1.5, 6.0),
      waveformMirrored: waveformMirrored ?? this.waveformMirrored,
      waveformFilled: waveformFilled ?? this.waveformFilled,
      silkRibbonCount: (silkRibbonCount ?? this.silkRibbonCount).clamp(2, 6),
      rippleMaxCount: (rippleMaxCount ?? this.rippleMaxCount).clamp(2, 8),
      rippleThickness: (rippleThickness ?? this.rippleThickness).clamp(1.5, 6.0),
      rippleSizeFactor: (rippleSizeFactor ?? this.rippleSizeFactor).clamp(0.5, 1.2),
    );
  }
}

/// Configuration for album artwork animations and presentation.
class ArtworkEffectConfig {
  const ArtworkEffectConfig({
    this.effect = ArtworkEffect.artworkDiffusion,
    this.intensity = 0.65,
    this.speed = 1.0,
    this.diffusionOpacity = 0.55,
    this.diffusionBlur = 32.0,
    this.diffusionSaturation = 1.0,
    this.floatingDistance = 7.0,
    this.softShadow = true,
    this.shape = ArtworkShape.rounded,
  });

  final ArtworkEffect effect;
  final double intensity;
  final double speed;
  final double diffusionOpacity;
  final double diffusionBlur;
  final double diffusionSaturation;
  final double floatingDistance;
  final bool softShadow;
  final ArtworkShape shape;

  ArtworkEffectConfig copyWith({
    ArtworkEffect? effect,
    double? intensity,
    double? speed,
    double? diffusionOpacity,
    double? diffusionBlur,
    double? diffusionSaturation,
    double? floatingDistance,
    bool? softShadow,
    ArtworkShape? shape,
  }) {
    return ArtworkEffectConfig(
      effect: effect ?? this.effect,
      intensity: (intensity ?? this.intensity).clamp(0.1, 1.4),
      speed: (speed ?? this.speed).clamp(0.2, 2.0),
      diffusionOpacity: (diffusionOpacity ?? this.diffusionOpacity).clamp(0.1, 0.9),
      diffusionBlur: (diffusionBlur ?? this.diffusionBlur).clamp(8.0, 56.0),
      diffusionSaturation: (diffusionSaturation ?? this.diffusionSaturation).clamp(0.4, 1.6),
      floatingDistance: (floatingDistance ?? this.floatingDistance).clamp(2.0, 14.0),
      softShadow: softShadow ?? this.softShadow,
      shape: shape ?? this.shape,
    );
  }
}

class _ActiveRipple {
  _ActiveRipple({required this.bornAtSec, required this.strength});
  final double bornAtSec;
  final double strength;
}

/// Centralized, frame-rate-independent canvas for all 5 music-reactive effects.
///
/// Consumes genuine [AudioAnalysisFrame] data; suspends cleanly when minimized/hidden
/// or paused, and supports an explicit sample preview mode for Theme Studio.
class SoundBloomVisualEffectCanvas extends StatefulWidget {
  const SoundBloomVisualEffectCanvas({
    super.key,
    required this.config,
    required this.analysis,
    required this.isPlaying,
    this.artworkPalette,
    this.suspended = false,
    this.reducedMotion = false,
    this.lowPowerMode = false,
    this.isPreviewSample = false,
  });

  final VisualEffectConfig config;
  final AudioAnalysisFrame analysis;
  final bool isPlaying;
  final ArtworkPalette? artworkPalette;
  final bool suspended;
  final bool reducedMotion;
  final bool lowPowerMode;
  final bool isPreviewSample;

  @override
  State<SoundBloomVisualEffectCanvas> createState() =>
      _SoundBloomVisualEffectCanvasState();
}

class _SoundBloomVisualEffectCanvasState
    extends State<SoundBloomVisualEffectCanvas>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  final Stopwatch _clock = Stopwatch()..start();
  final List<_ActiveRipple> _ripples = <_ActiveRipple>[];
  double _lastRippleSec = -10.0;
  double _smoothBass = 0.0;
  double _smoothMid = 0.0;
  double _smoothTreble = 0.0;

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..addListener(_stepAnalysisEnvelope);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant SoundBloomVisualEffectCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

  bool get _shouldAnimate =>
      !widget.suspended &&
      !widget.reducedMotion &&
      widget.config.effect != MusicReactiveEffect.off &&
      (widget.isPlaying || widget.isPreviewSample);

  void _syncTicker() {
    if (_shouldAnimate) {
      if (!_ticker.isAnimating) _ticker.repeat();
    } else {
      if (_ticker.isAnimating) _ticker.stop();
    }
  }

  AudioAnalysisFrame _effectiveAnalysis(double timeSec) {
    if (widget.analysis.isLivePcmAvailable) {
      return widget.analysis;
    }
    if (widget.isPreviewSample) {
      final bins = List<double>.generate(32, (i) {
        final wave = 0.45 + 0.35 * math.sin(timeSec * 2.2 + i * 0.42);
        return wave.clamp(0.08, 0.92);
      });
      final wave = List<double>.generate(64, (i) {
        return 0.42 * math.sin(timeSec * 4.5 + i * 0.25) +
            0.18 * math.cos(timeSec * 7.0 + i * 0.52);
      });
      final pulse = (0.5 + 0.5 * math.sin(timeSec * 3.1)).clamp(0.0, 1.0);
      return AudioAnalysisFrame(
        isLivePcmAvailable: true,
        rms: 0.48,
        bassEnergy: 0.45 + 0.32 * pulse,
        midEnergy: 0.42 + 0.22 * math.cos(timeSec * 2.1),
        trebleEnergy: 0.36 + 0.18 * math.sin(timeSec * 3.7),
        beatPulse: pulse > 0.85 ? pulse : 0.0,
        spectrumBins: bins,
        waveform: wave,
      );
    }
    return AudioAnalysisFrame.unavailable;
  }

  void _stepAnalysisEnvelope() {
    final t = _clock.elapsedMicroseconds / 1e6;
    final frame = _effectiveAnalysis(t);
    final sens = widget.config.sensitivity;
    if (frame.isLivePcmAvailable) {
      final targetBass = (frame.bassEnergy * sens).clamp(0.0, 1.2);
      final targetMid = (frame.midEnergy * sens).clamp(0.0, 1.2);
      final targetTreble = (frame.trebleEnergy * sens).clamp(0.0, 1.2);
      _smoothBass = _smoothBass * 0.72 + targetBass * 0.28;
      _smoothMid = _smoothMid * 0.75 + targetMid * 0.25;
      _smoothTreble = _smoothTreble * 0.75 + targetTreble * 0.25;

      if (widget.config.effect == MusicReactiveEffect.ripple &&
          (frame.beatPulse * sens) >= 0.42 &&
          (t - _lastRippleSec) >= (0.34 / widget.config.speed).clamp(0.18, 0.7)) {
        _lastRippleSec = t;
        _ripples.add(_ActiveRipple(bornAtSec: t, strength: frame.beatPulse.clamp(0.3, 1.0)));
        while (_ripples.length > widget.config.rippleMaxCount) {
          _ripples.removeAt(0);
        }
      }
      _ripples.removeWhere((r) => (t - r.bornAtSec) * widget.config.speed > 2.4);
    } else {
      _smoothBass *= 0.85;
      _smoothMid *= 0.85;
      _smoothTreble *= 0.85;
      _ripples.clear();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.suspended || widget.config.effect == MusicReactiveEffect.off) {
      return const SizedBox.shrink();
    }
    final tokens = Theme.of(context).extension<SoundBloomGlassTokens>() ??
        SoundBloomGlassTokens.softLight();
    final palette = widget.artworkPalette ?? ArtworkPalette.fallback(tokens);
    final colorA = widget.config.primaryColorHex != null
        ? Color(widget.config.primaryColorHex!)
        : (widget.config.useArtworkColors ? palette.dominant : tokens.accentColor);
    final colorB = widget.config.secondaryColorHex != null
        ? Color(widget.config.secondaryColorHex!)
        : (widget.config.useArtworkColors ? palette.accent : tokens.secondaryAccent);
    final isLightBg = tokens.mainBackground.computeLuminance() > 0.5;

    return AnimatedBuilder(
      animation: _ticker,
      builder: (context, _) {
        final t = (_clock.elapsedMicroseconds / 1e6) * widget.config.speed;
        final frame = _effectiveAnalysis(t);
        if (!frame.isLivePcmAvailable && !widget.isPreviewSample) {
          return const SizedBox.shrink();
        }
        return CustomPaint(
          painter: _MusicEffectsPainter(
            config: widget.config,
            frame: frame,
            timeSec: t,
            bass: _smoothBass,
            mid: _smoothMid,
            treble: _smoothTreble,
            ripples: List<_ActiveRipple>.unmodifiable(_ripples),
            colorA: colorA,
            colorB: colorB,
            isLightTheme: isLightBg,
            lowPowerMode: widget.lowPowerMode,
          ),
          child: const SizedBox.expand(),
        );
      },
    );
  }
}

class _MusicEffectsPainter extends CustomPainter {
  _MusicEffectsPainter({
    required this.config,
    required this.frame,
    required this.timeSec,
    required this.bass,
    required this.mid,
    required this.treble,
    required this.ripples,
    required this.colorA,
    required this.colorB,
    required this.isLightTheme,
    required this.lowPowerMode,
  });

  final VisualEffectConfig config;
  final AudioAnalysisFrame frame;
  final double timeSec;
  final double bass;
  final double mid;
  final double treble;
  final List<_ActiveRipple> ripples;
  final Color colorA;
  final Color colorB;
  final bool isLightTheme;
  final bool lowPowerMode;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bins = frame.spectrumBins.isEmpty
        ? List<double>.filled(32, 0.15)
        : frame.spectrumBins;
    final wave = frame.waveform.isEmpty
        ? List<double>.filled(64, 0.0)
        : frame.waveform;
    final alphaFactor =
        (config.opacity * (isLightTheme ? 0.58 : 0.72)).clamp(0.08, 0.92);

    switch (config.effect) {
      case MusicReactiveEffect.off:
        return;
      case MusicReactiveEffect.pulseRing:
        _paintPulseRing(canvas, size, bins, alphaFactor);
      case MusicReactiveEffect.liquidMotion:
        _paintLiquidMotion(canvas, size, bins, alphaFactor);
      case MusicReactiveEffect.waveform:
        _paintWaveform(canvas, size, wave, alphaFactor);
      case MusicReactiveEffect.silkFlow:
        _paintSilkFlow(canvas, size, bins, alphaFactor);
      case MusicReactiveEffect.ripple:
        _paintRipples(canvas, size, alphaFactor);
    }
  }

  void _paintPulseRing(
    Canvas canvas,
    Size size,
    List<double> bins,
    double alphaFactor,
  ) {
    final center = size.center(Offset.zero);
    final maxR = math.min(size.width, size.height) * 0.44 * config.ringRadiusFactor;
    final expandedR = maxR * (0.86 + bass * 0.14 * config.intensity);
    final barCount = lowPowerMode ? 24 : math.min(bins.length, 48);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = config.ringThickness
      ..color = colorA.withValues(alpha: alphaFactor * 0.65);
    canvas.drawCircle(center, expandedR, ringPaint);

    final barPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = config.ringThickness.clamp(1.5, 5.5)
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: [
          colorA.withValues(alpha: alphaFactor),
          colorB.withValues(alpha: alphaFactor),
          colorA.withValues(alpha: alphaFactor),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: expandedR * 1.25));

    for (int i = 0; i < barCount; i++) {
      final binIdx = (i * bins.length) ~/ barCount;
      final angle = (i / barCount) * math.pi * 2 - math.pi / 2;
      final mag = (bins[binIdx] * config.sensitivity * config.intensity).clamp(0.0, 1.3);
      final barLen = 4.0 + mag * maxR * 0.34;
      final p0 = Offset(
        center.dx + math.cos(angle) * (expandedR + 4),
        center.dy + math.sin(angle) * (expandedR + 4),
      );
      final p1 = Offset(
        center.dx + math.cos(angle) * (expandedR + 4 + barLen),
        center.dy + math.sin(angle) * (expandedR + 4 + barLen),
      );
      canvas.drawLine(p0, p1, barPaint);
    }
  }

  void _paintLiquidMotion(
    Canvas canvas,
    Size size,
    List<double> bins,
    double alphaFactor,
  ) {
    final layers = lowPowerMode ? 2 : config.liquidComplexity;
    final baselineY = size.height * 0.66;
    for (int l = 0; l < layers; l++) {
      final path = Path()..moveTo(0, size.height);
      final layerPhase = timeSec * (0.65 + l * 0.22);
      final amp = (14.0 + bass * 46.0 * config.intensity) * (1.0 - l * 0.14);
      final bandShift = l / layers;
      final color = Color.lerp(colorA, colorB, bandShift)!;

      final pts = 18;
      for (int i = 0; i <= pts; i++) {
        final t = i / pts;
        final x = t * size.width;
        final bin = bins[(t * (bins.length - 1)).round().clamp(0, bins.length - 1)];
        final y = baselineY -
            l * 16.0 +
            math.sin(t * math.pi * (2.2 + l * 0.6) + layerPhase) * amp * (0.55 + bin * 0.85) +
            math.cos(t * math.pi * 1.4 - layerPhase * 0.7) * mid * 16.0;
        if (i == 0) {
          path.lineTo(x, y);
        } else {
          final prevX = ((i - 1) / pts) * size.width;
          final cx = (prevX + x) * 0.5;
          path.quadraticBezierTo(cx, y, x, y);
        }
      }
      path.lineTo(size.width, size.height);
      path.close();

      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.fill
          ..color = color.withValues(alpha: (alphaFactor * (0.28 - l * 0.04)).clamp(0.06, 0.45)),
      );
    }
  }

  void _paintWaveform(
    Canvas canvas,
    Size size,
    List<double> wave,
    double alphaFactor,
  ) {
    final midY = size.height * 0.5;
    final maxAmp = size.height * 0.34 * config.intensity * config.sensitivity;
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = config.waveformThickness
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        colors: [
          colorA.withValues(alpha: alphaFactor),
          colorB.withValues(alpha: alphaFactor),
        ],
      ).createShader(Offset.zero & size);

    final topPath = Path();
    final step = size.width / math.max(1, wave.length - 1);
    for (int i = 0; i < wave.length; i++) {
      final x = i * step;
      final y = midY - (wave[i] * maxAmp).clamp(-size.height * 0.45, size.height * 0.45);
      if (i == 0) {
        topPath.moveTo(x, y);
      } else {
        topPath.lineTo(x, y);
      }
    }

    if (config.waveformFilled) {
      final fillPath = Path.from(topPath);
      if (config.waveformMirrored) {
        for (int i = wave.length - 1; i >= 0; i--) {
          final x = i * step;
          final y = midY + (wave[i] * maxAmp).clamp(-size.height * 0.45, size.height * 0.45);
          fillPath.lineTo(x, y);
        }
      } else {
        fillPath.lineTo(size.width, midY);
        fillPath.lineTo(0, midY);
      }
      fillPath.close();
      canvas.drawPath(
        fillPath,
        Paint()
          ..style = PaintingStyle.fill
          ..shader = LinearGradient(
            colors: [
              colorA.withValues(alpha: alphaFactor * 0.25),
              colorB.withValues(alpha: alphaFactor * 0.22),
            ],
          ).createShader(Offset.zero & size),
      );
    }

    canvas.drawPath(topPath, strokePaint);
    if (config.waveformMirrored) {
      final mirrorPath = Path();
      for (int i = 0; i < wave.length; i++) {
        final x = i * step;
        final y = midY + (wave[i] * maxAmp).clamp(-size.height * 0.45, size.height * 0.45);
        if (i == 0) {
          mirrorPath.moveTo(x, y);
        } else {
          mirrorPath.lineTo(x, y);
        }
      }
      canvas.drawPath(mirrorPath, strokePaint);
    }
  }

  void _paintSilkFlow(
    Canvas canvas,
    Size size,
    List<double> bins,
    double alphaFactor,
  ) {
    final count = lowPowerMode ? 2 : config.silkRibbonCount;
    for (int r = 0; r < count; r++) {
      final path = Path();
      final yCenter = size.height * (0.42 + (r - count / 2) * 0.08);
      final ribbonColor = Color.lerp(colorA, colorB, r / math.max(1, count - 1))!;
      final phaseOffset = r * 0.9 + timeSec * (0.85 + r * 0.14);
      final amp = (18.0 + (r.isEven ? bass : treble) * 42.0 * config.intensity);

      const samples = 24;
      for (int i = 0; i <= samples; i++) {
        final t = i / samples;
        final x = t * size.width;
        final bin = bins[(t * (bins.length - 1)).round().clamp(0, bins.length - 1)];
        final dy = math.sin(t * math.pi * 2.5 + phaseOffset) * amp * (0.65 + bin * 0.6) +
            math.cos(t * math.pi * 1.7 - phaseOffset * 0.5) * mid * 18.0;
        final y = yCenter + dy;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 + (count - r) * 0.7
          ..strokeCap = StrokeCap.round
          ..color = ribbonColor.withValues(alpha: (alphaFactor * 0.55).clamp(0.1, 0.7)),
      );
    }
  }

  void _paintRipples(Canvas canvas, Size size, double alphaFactor) {
    final center = size.center(Offset.zero);
    final maxR = math.min(size.width, size.height) * 0.48 * config.rippleSizeFactor;
    final rawSec = timeSec / config.speed;

    // Gentle center pulse circle even between beats
    final baseR = maxR * (0.28 + bass * 0.08 * config.intensity);
    canvas.drawCircle(
      center,
      baseR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = config.rippleThickness * 0.8
        ..color = colorA.withValues(alpha: alphaFactor * 0.25),
    );

    for (final rip in ripples) {
      final age = (rawSec - rip.bornAtSec) * config.speed;
      final progress = (age / 2.2).clamp(0.0, 1.0);
      if (progress >= 1.0) continue;
      final fade = (1.0 - progress) * (1.0 - progress);
      final radius = baseR + (maxR - baseR) * progress * (0.85 + rip.strength * 0.25);
      final color = Color.lerp(colorA, colorB, progress)!;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = config.rippleThickness * (1.1 - progress * 0.4)
          ..color = color.withValues(alpha: (alphaFactor * fade).clamp(0.0, 0.85)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MusicEffectsPainter oldDelegate) => true;
}

/// Presents album artwork with the 3 new Artwork Effects:
/// Floating Artwork, Artwork Diffusion, and Cinematic Depth (or Off).
class SoundBloomArtworkPresenter extends StatefulWidget {
  const SoundBloomArtworkPresenter({
    super.key,
    required this.child,
    required this.config,
    this.artworkPalette,
    this.size = 280,
    this.energy = 0.0,
    this.isPlaying = false,
    this.reducedMotion = false,
    this.lowPowerMode = false,
  });

  final Widget child;
  final ArtworkEffectConfig config;
  final ArtworkPalette? artworkPalette;
  final double size;
  final double energy;
  final bool isPlaying;
  final bool reducedMotion;
  final bool lowPowerMode;

  @override
  State<SoundBloomArtworkPresenter> createState() =>
      _SoundBloomArtworkPresenterState();
}

class _SoundBloomArtworkPresenterState extends State<SoundBloomArtworkPresenter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatCtrl;
  Offset _pointerOffset = Offset.zero;

  @override
  void initState() {
    super.initState();
    _floatCtrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: (4200 / widget.config.speed).round().clamp(1800, 9000)),
    );
    _syncController();
  }

  @override
  void didUpdateWidget(covariant SoundBloomArtworkPresenter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config.speed != widget.config.speed) {
      _floatCtrl.duration = Duration(
        milliseconds: (4200 / widget.config.speed).round().clamp(1800, 9000),
      );
    }
    _syncController();
  }

  void _syncController() {
    final active = !widget.reducedMotion &&
        widget.isPlaying &&
        widget.config.effect == ArtworkEffect.floatingArtwork;
    if (active) {
      if (!_floatCtrl.isAnimating) _floatCtrl.repeat(reverse: true);
    } else {
      if (_floatCtrl.isAnimating) _floatCtrl.stop();
    }
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<SoundBloomGlassTokens>() ??
        SoundBloomGlassTokens.softLight();
    final palette = widget.artworkPalette ?? ArtworkPalette.fallback(tokens);
    final shape = widget.config.shape;
    final BorderRadius? borderRadius = switch (shape) {
      ArtworkShape.circle => null,
      ArtworkShape.square => BorderRadius.circular(4),
      ArtworkShape.rounded => BorderRadius.circular(tokens.panelRadius.clamp(12.0, 28.0)),
    };

    Widget artContainer = SizedBox(
      width: widget.size,
      height: widget.size,
      child: shape == ArtworkShape.circle
          ? ClipOval(child: widget.child)
          : ClipRRect(
              borderRadius: borderRadius!,
              child: widget.child,
            ),
    );

    if (widget.config.softShadow && tokens.preset != BuiltInThemePreset.amoled) {
      artContainer = DecoratedBox(
        decoration: BoxDecoration(
          shape: shape == ArtworkShape.circle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: palette.dominant.withValues(alpha: 0.22),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: artContainer,
      );
    }

    // A2 — Artwork Diffusion (localized behind album art, never screen-edge Aurora)
    if (widget.config.effect == ArtworkEffect.artworkDiffusion && !widget.lowPowerMode) {
      final diffusionColor = Color.lerp(
            palette.dominant,
            palette.accent,
            0.35,
          ) ??
          palette.dominant;
      artContainer = Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: widget.reducedMotion
                ? Duration.zero
                : SoundBloomMotion.artworkCrossfade,
            width: widget.size * 1.18,
            height: widget.size * 1.18,
            decoration: BoxDecoration(
              shape: shape == ArtworkShape.circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: shape == ArtworkShape.circle
                  ? null
                  : BorderRadius.circular(widget.size * 0.16),
              gradient: RadialGradient(
                colors: [
                  diffusionColor.withValues(
                    alpha: (widget.config.diffusionOpacity * widget.config.intensity * 0.55)
                        .clamp(0.08, 0.52),
                  ),
                  palette.accent.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
          artContainer,
        ],
      );
    }

    // A1 — Floating Artwork
    if (widget.config.effect == ArtworkEffect.floatingArtwork && !widget.reducedMotion) {
      artContainer = AnimatedBuilder(
        animation: _floatCtrl,
        builder: (context, child) {
          final dy = math.sin(_floatCtrl.value * math.pi * 2) *
              widget.config.floatingDistance *
              widget.config.intensity;
          final liftScale = 1.0 + (widget.energy * 0.015 * widget.config.intensity);
          return Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(scale: liftScale, child: child),
          );
        },
        child: artContainer,
      );
    }

    // A4 — Cinematic Depth (pointer & touch parallax)
    if (widget.config.effect == ArtworkEffect.cinematicDepth && !widget.reducedMotion) {
      final tiltMax = 0.075 * widget.config.intensity;
      final rx = -_pointerOffset.dy * tiltMax;
      final ry = _pointerOffset.dx * tiltMax;
      final matrix = Matrix4.identity()
        ..setEntry(3, 2, 0.0012)
        ..rotateX(rx)
        ..rotateY(ry);

      artContainer = MouseRegion(
        onHover: (event) {
          final nx = ((event.localPosition.dx / widget.size) - 0.5) * 2.0;
          final ny = ((event.localPosition.dy / widget.size) - 0.5) * 2.0;
          setState(() => _pointerOffset = Offset(nx.clamp(-1.0, 1.0), ny.clamp(-1.0, 1.0)));
        },
        onExit: (_) => setState(() => _pointerOffset = Offset.zero),
        child: Listener(
          onPointerMove: (event) {
            final nx = ((event.localPosition.dx / widget.size) - 0.5) * 2.0;
            final ny = ((event.localPosition.dy / widget.size) - 0.5) * 2.0;
            setState(() => _pointerOffset = Offset(nx.clamp(-1.0, 1.0), ny.clamp(-1.0, 1.0)));
          },
          onPointerUp: (_) => setState(() => _pointerOffset = Offset.zero),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            transformAlignment: Alignment.center,
            transform: matrix,
            child: artContainer,
          ),
        ),
      );
    }

    return artContainer;
  }
}
