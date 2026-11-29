import 'dart:convert';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:immersive_engine/immersive_engine.dart';

/// Validated, versioned SoundBloom theme configuration (`.sbtheme` JSON schema v1).
///
/// Contains pure declarative styling values only — never executes arbitrary code.
class SoundBloomThemeConfig {
  const SoundBloomThemeConfig({
    required this.id,
    required this.name,
    this.schemaVersion = 1,
    this.author = 'Local User',
    this.brightness = Brightness.dark,
    this.glassBlurSigma = 24.0,
    this.glassTintOpacity = 0.11,
    this.panelRadius = 20.0,
    this.iceBlueHex = 0xFF38BDF8,
    this.violetHex = 0xFF8B5CF6,
    this.useArtworkColors = true,
    this.lyricPreset = LyricStylePreset.fluid,
    this.lyricFontScale = 1.0,
    this.lyricAlignment = TextAlign.center,
    this.visualizerStyle = VisualizerStyle.spectrumBars,
    this.fullscreenLayout = FullscreenLayout.artworkAndLyrics,
    this.auroraEnabled = true,
    this.auroraBrightness = 0.72,
    this.auroraSpeedSeconds = 10.0,
    this.auroraCornerOnly = false,
  });

  final String id;
  final String name;
  final int schemaVersion;
  final String author;
  final Brightness brightness;
  final double glassBlurSigma;
  final double glassTintOpacity;
  final double panelRadius;
  final int iceBlueHex;
  final int violetHex;
  final bool useArtworkColors;
  final LyricStylePreset lyricPreset;
  final double lyricFontScale;
  final TextAlign lyricAlignment;
  final VisualizerStyle visualizerStyle;
  final FullscreenLayout fullscreenLayout;
  final bool auroraEnabled;
  final double auroraBrightness;
  final double auroraSpeedSeconds;
  final bool auroraCornerOnly;

  static const SoundBloomThemeConfig defaultDark = SoundBloomThemeConfig(
    id: 'soundbloom-default-dark',
    name: 'SoundBloom Ice & Violet (Dark)',
    author: 'SoundBloom',
    brightness: Brightness.dark,
  );

  static const SoundBloomThemeConfig defaultLight = SoundBloomThemeConfig(
    id: 'soundbloom-default-light',
    name: 'SoundBloom Pure Frost (Light)',
    author: 'SoundBloom',
    brightness: Brightness.light,
    glassTintOpacity: 0.62,
    iceBlueHex: 0xFF0284C7,
    violetHex: 0xFF7C3AED,
  );

  SoundBloomGlassTokens toGlassTokens({
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
  }) {
    final blur = glassBlurSigma.clamp(0.0, 48.0);
    final tint = glassTintOpacity.clamp(0.04, 0.85);
    final radius = panelRadius.clamp(8.0, 36.0);
    return brightness == Brightness.dark
        ? SoundBloomGlassTokens.dark(
            blurSigma: blur,
            panelTintOpacity: tint,
            panelRadius: radius,
            iceBlueAccent: Color(iceBlueHex),
            violetAccent: Color(violetHex),
            lowPowerOpaqueMode: lowPowerOpaqueMode,
            reducedMotion: reducedMotion,
          )
        : SoundBloomGlassTokens.light(
            blurSigma: blur,
            panelTintOpacity: tint,
            panelRadius: radius,
            iceBlueAccent: Color(iceBlueHex),
            violetAccent: Color(violetHex),
            lowPowerOpaqueMode: lowPowerOpaqueMode,
            reducedMotion: reducedMotion,
          );
  }

  AuroraSettings toAuroraSettings() => AuroraSettings(
        enabled: auroraEnabled,
        brightness: auroraBrightness.clamp(0.1, 1.0),
        speedSeconds: auroraSpeedSeconds.clamp(4.0, 20.0),
        cornerOnly: auroraCornerOnly,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'schemaVersion': schemaVersion,
        'format': 'soundbloom.sbtheme',
        'id': id,
        'name': name,
        'author': author,
        'brightness': brightness.name,
        'glassBlurSigma': glassBlurSigma,
        'glassTintOpacity': glassTintOpacity,
        'panelRadius': panelRadius,
        'iceBlueHex': iceBlueHex,
        'violetHex': violetHex,
        'useArtworkColors': useArtworkColors,
        'lyricPreset': lyricPreset.name,
        'lyricFontScale': lyricFontScale,
        'lyricAlignment': lyricAlignment.name,
        'visualizerStyle': visualizerStyle.name,
        'fullscreenLayout': fullscreenLayout.name,
        'auroraEnabled': auroraEnabled,
        'auroraBrightness': auroraBrightness,
        'auroraSpeedSeconds': auroraSpeedSeconds,
        'auroraCornerOnly': auroraCornerOnly,
      };

  String exportSbThemeJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Strictly validates and parses a `.sbtheme` JSON string. Throws [FormatException] on invalid data.
  static SoundBloomThemeConfig parseSbThemeJson(String rawJson) {
    if (rawJson.length > 65536) {
      throw const FormatException('Theme JSON exceeds 64 KB safety limit.');
    }
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Theme file must be a JSON object.');
    }

    const forbiddenKeys = <String>{
      'script',
      'scripts',
      'shader',
      'shaderCode',
      'glsl',
      'wgsl',
      'hlsl',
      'eval',
      'exec',
      'command',
      'shell',
      'webhook',
      'networkUrl',
    };
    for (final key in decoded.keys) {
      if (forbiddenKeys.contains(key)) {
        throw FormatException('Disallowed executable or network key in theme: $key');
      }
    }

    final version = decoded['schemaVersion'];
    if (version is! int || version < 1 || version > 1) {
      throw FormatException('Unsupported theme schemaVersion: $version');
    }
    final name = decoded['name'];
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 80 ||
        _containsUnsafeText(name)) {
      throw const FormatException('Invalid or unsafe theme name.');
    }

    final rawAuthor = decoded['author'];
    if (rawAuthor is String &&
        (rawAuthor.length > 60 || _containsUnsafeText(rawAuthor))) {
      throw const FormatException('Invalid or unsafe theme author.');
    }

    final rawId = (decoded['id'] as String?)?.trim();
    if (rawId != null &&
        rawId.isNotEmpty &&
        (!RegExp(r'^[a-zA-Z0-9._\-]{1,64}$').hasMatch(rawId) ||
            rawId.contains('..'))) {
      throw const FormatException('Unsafe theme identifier characters.');
    }
    final safeId = (rawId != null && rawId.isNotEmpty)
        ? rawId
        : 'imported-${DateTime.now().millisecondsSinceEpoch}';

    double numField(String k, double fallback, double min, double max) {
      final v = decoded[k];
      if (v is num) return v.toDouble().clamp(min, max);
      return fallback;
    }

    int hexField(String k, int fallback) {
      final v = decoded[k];
      if (v is int) return (v & 0x00FFFFFF) | 0xFF000000;
      return fallback;
    }

    T enumField<T extends Enum>(String k, List<T> values, T fallback) {
      final v = decoded[k];
      if (v is String) {
        return values.firstWhere((e) => e.name == v, orElse: () => fallback);
      }
      return fallback;
    }

    return SoundBloomThemeConfig(
      id: safeId,
      name: name.trim(),
      schemaVersion: version,
      author: (decoded['author'] as String?)?.trim().isNotEmpty == true
          ? (decoded['author'] as String).trim()
          : 'Community Author',
      brightness: enumField('brightness', Brightness.values, Brightness.dark),
      glassBlurSigma: numField('glassBlurSigma', 24.0, 0.0, 48.0),
      glassTintOpacity: numField('glassTintOpacity', 0.11, 0.04, 0.85),
      panelRadius: numField('panelRadius', 20.0, 8.0, 36.0),
      iceBlueHex: hexField('iceBlueHex', 0xFF38BDF8),
      violetHex: hexField('violetHex', 0xFF8B5CF6),
      useArtworkColors: decoded['useArtworkColors'] is bool
          ? decoded['useArtworkColors'] as bool
          : true,
      lyricPreset: enumField('lyricPreset', LyricStylePreset.values, LyricStylePreset.fluid),
      lyricFontScale: numField('lyricFontScale', 1.0, 0.7, 1.6),
      lyricAlignment: enumField('lyricAlignment', TextAlign.values, TextAlign.center),
      visualizerStyle: enumField(
          'visualizerStyle', VisualizerStyle.values, VisualizerStyle.spectrumBars),
      fullscreenLayout: enumField(
          'fullscreenLayout', FullscreenLayout.values, FullscreenLayout.artworkAndLyrics),
      auroraEnabled: decoded['auroraEnabled'] is bool
          ? decoded['auroraEnabled'] as bool
          : true,
      auroraBrightness: numField('auroraBrightness', 0.72, 0.1, 1.0),
      auroraSpeedSeconds: numField('auroraSpeedSeconds', 10.0, 4.0, 20.0),
      auroraCornerOnly: decoded['auroraCornerOnly'] is bool
          ? decoded['auroraCornerOnly'] as bool
          : false,
    );
  }

  static bool _containsUnsafeText(String input) {
    final lower = input.toLowerCase();
    for (final code in input.codeUnits) {
      if (code < 0x20 && code != 0x09 && code != 0x0A && code != 0x0D) {
        return true;
      }
    }
    return lower.contains('<script') ||
        lower.contains('</script') ||
        lower.contains('javascript:') ||
        lower.contains('vbscript:') ||
        lower.contains('data:text/html') ||
        RegExp(r'on[a-z]{2,}\s*=').hasMatch(lower) ||
        input.contains('<') ||
        input.contains('>');
  }

  SoundBloomThemeConfig copyWith({
    String? id,
    String? name,
    String? author,
    Brightness? brightness,
    double? glassBlurSigma,
    double? glassTintOpacity,
    double? panelRadius,
    int? iceBlueHex,
    int? violetHex,
    bool? useArtworkColors,
    LyricStylePreset? lyricPreset,
    double? lyricFontScale,
    TextAlign? lyricAlignment,
    VisualizerStyle? visualizerStyle,
    FullscreenLayout? fullscreenLayout,
    bool? auroraEnabled,
    double? auroraBrightness,
    double? auroraSpeedSeconds,
    bool? auroraCornerOnly,
  }) {
    return SoundBloomThemeConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      schemaVersion: schemaVersion,
      author: author ?? this.author,
      brightness: brightness ?? this.brightness,
      glassBlurSigma: glassBlurSigma ?? this.glassBlurSigma,
      glassTintOpacity: glassTintOpacity ?? this.glassTintOpacity,
      panelRadius: panelRadius ?? this.panelRadius,
      iceBlueHex: iceBlueHex ?? this.iceBlueHex,
      violetHex: violetHex ?? this.violetHex,
      useArtworkColors: useArtworkColors ?? this.useArtworkColors,
      lyricPreset: lyricPreset ?? this.lyricPreset,
      lyricFontScale: lyricFontScale ?? this.lyricFontScale,
      lyricAlignment: lyricAlignment ?? this.lyricAlignment,
      visualizerStyle: visualizerStyle ?? this.visualizerStyle,
      fullscreenLayout: fullscreenLayout ?? this.fullscreenLayout,
      auroraEnabled: auroraEnabled ?? this.auroraEnabled,
      auroraBrightness: auroraBrightness ?? this.auroraBrightness,
      auroraSpeedSeconds: auroraSpeedSeconds ?? this.auroraSpeedSeconds,
      auroraCornerOnly: auroraCornerOnly ?? this.auroraCornerOnly,
    );
  }
}
