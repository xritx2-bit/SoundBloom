import 'dart:convert';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:immersive_engine/immersive_engine.dart';

/// Declarative, validated SoundBloom theme configuration (`.sbtheme` JSON schema v2).
///
/// Zero Aurora properties, zero executable scripts/shaders, and full backward
/// migration from legacy v1 themes.
class SoundBloomThemeConfig {
  const SoundBloomThemeConfig({
    required this.id,
    required this.name,
    this.schemaVersion = 2,
    this.author = 'Local User',
    this.description = '',
    this.category = 'Custom',
    this.preset = BuiltInThemePreset.softLight,
    this.brightness = Brightness.light,
    this.backgroundHex = 0xFFF7F6F2,
    this.secondaryBackgroundHex = 0xFFEFEDE7,
    this.surfaceHex = 0xFFFFFFFF,
    this.primaryTextHex = 0xFF202124,
    this.secondaryTextHex = 0xFF5F615C,
    this.accentHex = 0xFF789A88,
    this.secondaryAccentHex = 0xFF5E7E6E,
    this.fontFamily,
    this.fontSizeScale = 1.0,
    this.compactDensity = false,
    this.glassBlurSigma = 0.0,
    this.glassTintOpacity = 1.0,
    this.panelRadius = 18.0,
    this.artworkShape = ArtworkShape.rounded,
    this.nowPlayingLayout = NowPlayingLayout.immersiveArtwork,
    this.visualEffect = MusicReactiveEffect.liquidMotion,
    this.effectIntensity = 0.72,
    this.effectSpeed = 1.0,
    this.effectSensitivity = 1.0,
    this.effectOpacity = 0.72,
    this.effectColorHex,
    this.useArtworkColors = true,
    this.ringThickness = 3.0,
    this.ringRadiusFactor = 0.78,
    this.waveformThickness = 2.5,
    this.waveformMirrored = true,
    this.waveformFilled = true,
    this.silkRibbonCount = 3,
    this.rippleMaxCount = 4,
    this.rippleThickness = 2.5,
    this.artworkEffect = ArtworkEffect.artworkDiffusion,
    this.artworkAnimationIntensity = 0.65,
    this.artworkAnimationSpeed = 1.0,
    this.artworkDiffusionBlur = 32.0,
    this.artworkFloatingDistance = 7.0,
    this.lyricPreset = LyricStylePreset.wordFlow,
    this.lyricFontScale = 1.0,
    this.lyricLineSpacing = 14.0,
    this.lyricAlignment = TextAlign.center,
    this.lyricHighlightHex,
    this.lyricSoftFocusBlur = true,
    this.lyricAnimationIntensity = 1.0,
    this.poetrySerif = true,
  });

  final String id;
  final String name;
  final int schemaVersion;
  final String author;
  final String description;
  final String category;
  final BuiltInThemePreset preset;
  final Brightness brightness;
  final int backgroundHex;
  final int secondaryBackgroundHex;
  final int surfaceHex;
  final int primaryTextHex;
  final int secondaryTextHex;
  final int accentHex;
  final int secondaryAccentHex;
  final String? fontFamily;
  final double fontSizeScale;
  final bool compactDensity;
  final double glassBlurSigma;
  final double glassTintOpacity;
  final double panelRadius;
  final ArtworkShape artworkShape;
  final NowPlayingLayout nowPlayingLayout;
  final MusicReactiveEffect visualEffect;
  final double effectIntensity;
  final double effectSpeed;
  final double effectSensitivity;
  final double effectOpacity;
  final int? effectColorHex;
  final bool useArtworkColors;
  final double ringThickness;
  final double ringRadiusFactor;
  final double waveformThickness;
  final bool waveformMirrored;
  final bool waveformFilled;
  final int silkRibbonCount;
  final int rippleMaxCount;
  final double rippleThickness;
  final ArtworkEffect artworkEffect;
  final double artworkAnimationIntensity;
  final double artworkAnimationSpeed;
  final double artworkDiffusionBlur;
  final double artworkFloatingDistance;
  final LyricStylePreset lyricPreset;
  final double lyricFontScale;
  final double lyricLineSpacing;
  final TextAlign lyricAlignment;
  final int? lyricHighlightHex;
  final bool lyricSoftFocusBlur;
  final double lyricAnimationIntensity;
  final bool poetrySerif;

  /// T7 — Soft Light (Default theme for new installations).
  static const SoundBloomThemeConfig softLight = SoundBloomThemeConfig(
    id: 'soundbloom-soft-light',
    name: 'Soft Light',
    author: 'SoundBloom',
    category: 'Light',
    preset: BuiltInThemePreset.softLight,
    brightness: Brightness.light,
    backgroundHex: 0xFFF7F6F2,
    secondaryBackgroundHex: 0xFFEFEDE7,
    surfaceHex: 0xFFFFFFFF,
    primaryTextHex: 0xFF202124,
    secondaryTextHex: 0xFF5F615C,
    accentHex: 0xFF789A88,
    secondaryAccentHex: 0xFF5E7E6E,
    panelRadius: 18.0,
    glassBlurSigma: 0.0,
    glassTintOpacity: 1.0,
    visualEffect: MusicReactiveEffect.liquidMotion,
    artworkEffect: ArtworkEffect.artworkDiffusion,
    lyricPreset: LyricStylePreset.wordFlow,
  );

  /// T1 — Liquid Glass (frosted translucent cards & depth).
  static const SoundBloomThemeConfig liquidGlass = SoundBloomThemeConfig(
    id: 'soundbloom-liquid-glass',
    name: 'Liquid Glass',
    author: 'SoundBloom',
    category: 'Glass',
    preset: BuiltInThemePreset.liquidGlass,
    brightness: Brightness.dark,
    backgroundHex: 0xFF0B111E,
    secondaryBackgroundHex: 0xFF111B2E,
    surfaceHex: 0xFF172236,
    primaryTextHex: 0xFFF3F6FA,
    secondaryTextHex: 0xFFAAB4C4,
    accentHex: 0xFF38BDF8,
    secondaryAccentHex: 0xFF8B5CF6,
    panelRadius: 20.0,
    glassBlurSigma: 20.0,
    glassTintOpacity: 0.14,
    visualEffect: MusicReactiveEffect.liquidMotion,
    artworkEffect: ArtworkEffect.artworkDiffusion,
    lyricPreset: LyricStylePreset.wordFlow,
  );

  /// T2 — Midnight Minimal (deep charcoal, restrained accent).
  static const SoundBloomThemeConfig midnightMinimal = SoundBloomThemeConfig(
    id: 'soundbloom-midnight-minimal',
    name: 'Midnight Minimal',
    author: 'SoundBloom',
    category: 'Dark',
    preset: BuiltInThemePreset.midnightMinimal,
    brightness: Brightness.dark,
    backgroundHex: 0xFF121212,
    secondaryBackgroundHex: 0xFF181818,
    surfaceHex: 0xFF222222,
    primaryTextHex: 0xFFF5F5F5,
    secondaryTextHex: 0xFFA7A7A7,
    accentHex: 0xFF7CA7D9,
    secondaryAccentHex: 0xFF5D89BC,
    panelRadius: 16.0,
    glassBlurSigma: 0.0,
    glassTintOpacity: 1.0,
    visualEffect: MusicReactiveEffect.liquidMotion,
    artworkEffect: ArtworkEffect.artworkDiffusion,
    lyricPreset: LyricStylePreset.wordFlow,
  );

  /// T8 — AMOLED (pure #000000 black background, minimal dark-gray surfaces).
  static const SoundBloomThemeConfig amoled = SoundBloomThemeConfig(
    id: 'soundbloom-amoled',
    name: 'AMOLED',
    author: 'SoundBloom',
    category: 'AMOLED',
    preset: BuiltInThemePreset.amoled,
    brightness: Brightness.dark,
    backgroundHex: 0xFF000000,
    secondaryBackgroundHex: 0xFF0B0B0D,
    surfaceHex: 0xFF141417,
    primaryTextHex: 0xFFFFFFFF,
    secondaryTextHex: 0xFFB0B4BC,
    accentHex: 0xFF5CC8FF,
    secondaryAccentHex: 0xFF8AA8FF,
    panelRadius: 16.0,
    glassBlurSigma: 0.0,
    glassTintOpacity: 1.0,
    visualEffect: MusicReactiveEffect.liquidMotion,
    artworkEffect: ArtworkEffect.artworkDiffusion,
    lyricPreset: LyricStylePreset.wordFlow,
  );

  static const List<SoundBloomThemeConfig> builtInThemes = <SoundBloomThemeConfig>[
    softLight,
    liquidGlass,
    midnightMinimal,
    amoled,
  ];

  /// Legacy defaults mapped safely to approved v2 presets.
  static const SoundBloomThemeConfig defaultLight = softLight;
  static const SoundBloomThemeConfig defaultDark = midnightMinimal;

  static SoundBloomThemeConfig forBuiltInPreset(
    BuiltInThemePreset preset, {
    Brightness systemBrightness = Brightness.light,
  }) {
    return switch (preset) {
      BuiltInThemePreset.softLight => softLight,
      BuiltInThemePreset.liquidGlass =>
        liquidGlass.copyWith(brightness: systemBrightness),
      BuiltInThemePreset.midnightMinimal => midnightMinimal,
      BuiltInThemePreset.amoled => amoled,
    };
  }

  SoundBloomGlassTokens toGlassTokens({
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
    bool highContrast = false,
  }) {
    return switch (preset) {
      BuiltInThemePreset.softLight => SoundBloomGlassTokens.softLight(
          mainBackground: Color(backgroundHex),
          secondaryBackground: Color(secondaryBackgroundHex),
          surfaceColor: Color(surfaceHex),
          primaryText: Color(primaryTextHex),
          secondaryText: Color(secondaryTextHex),
          accentColor: Color(accentHex),
          secondaryAccent: Color(secondaryAccentHex),
          panelRadius: panelRadius.clamp(8.0, 32.0),
          lowPowerOpaqueMode: lowPowerOpaqueMode,
          reducedMotion: reducedMotion,
          highContrast: highContrast,
          fontFamily: fontFamily,
        ),
      BuiltInThemePreset.liquidGlass => SoundBloomGlassTokens.liquidGlass(
          brightness: brightness,
          blurSigma: glassBlurSigma.clamp(0.0, 32.0),
          panelTintOpacity: glassTintOpacity.clamp(0.08, 0.85),
          panelRadius: panelRadius.clamp(8.0, 32.0),
          accentColor: Color(accentHex),
          secondaryAccent: Color(secondaryAccentHex),
          lowPowerOpaqueMode: lowPowerOpaqueMode,
          reducedMotion: reducedMotion,
          highContrast: highContrast,
          fontFamily: fontFamily,
        ),
      BuiltInThemePreset.midnightMinimal => SoundBloomGlassTokens.midnightMinimal(
          mainBackground: Color(backgroundHex),
          secondaryBackground: Color(secondaryBackgroundHex),
          surfaceColor: Color(surfaceHex),
          primaryText: Color(primaryTextHex),
          secondaryText: Color(secondaryTextHex),
          accentColor: Color(accentHex),
          secondaryAccent: Color(secondaryAccentHex),
          panelRadius: panelRadius.clamp(8.0, 32.0),
          lowPowerOpaqueMode: lowPowerOpaqueMode,
          reducedMotion: reducedMotion,
          highContrast: highContrast,
          fontFamily: fontFamily,
        ),
      BuiltInThemePreset.amoled => SoundBloomGlassTokens.amoled(
          accentColor: Color(accentHex),
          secondaryAccent: Color(secondaryAccentHex),
          panelRadius: panelRadius.clamp(8.0, 32.0),
          reducedMotion: reducedMotion,
          highContrast: highContrast,
          fontFamily: fontFamily,
        ),
    };
  }

  VisualEffectConfig toVisualEffectConfig() => VisualEffectConfig(
        effect: visualEffect,
        intensity: effectIntensity,
        speed: effectSpeed,
        sensitivity: effectSensitivity,
        opacity: effectOpacity,
        useArtworkColors: useArtworkColors,
        primaryColorHex: effectColorHex,
        ringThickness: ringThickness,
        ringRadiusFactor: ringRadiusFactor,
        waveformThickness: waveformThickness,
        waveformMirrored: waveformMirrored,
        waveformFilled: waveformFilled,
        silkRibbonCount: silkRibbonCount,
        rippleMaxCount: rippleMaxCount,
        rippleThickness: rippleThickness,
      );

  ArtworkEffectConfig toArtworkEffectConfig() => ArtworkEffectConfig(
        effect: artworkEffect,
        intensity: artworkAnimationIntensity,
        speed: artworkAnimationSpeed,
        diffusionBlur: artworkDiffusionBlur,
        floatingDistance: artworkFloatingDistance,
        shape: artworkShape,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'schemaVersion': 2,
        'format': 'soundbloom.sbtheme',
        'id': id,
        'name': name,
        'author': author,
        'description': description,
        'category': category,
        'preset': preset.id,
        'brightness': brightness.name,
        'backgroundHex': backgroundHex,
        'secondaryBackgroundHex': secondaryBackgroundHex,
        'surfaceHex': surfaceHex,
        'primaryTextHex': primaryTextHex,
        'secondaryTextHex': secondaryTextHex,
        'accentHex': accentHex,
        'secondaryAccentHex': secondaryAccentHex,
        if (fontFamily != null) 'fontFamily': fontFamily,
        'fontSizeScale': fontSizeScale,
        'compactDensity': compactDensity,
        'glassBlurSigma': glassBlurSigma,
        'glassTintOpacity': glassTintOpacity,
        'panelRadius': panelRadius,
        'artworkShape': artworkShape.id,
        'nowPlayingLayout': nowPlayingLayout.id,
        'visualEffect': visualEffect.id,
        'effectIntensity': effectIntensity,
        'effectSpeed': effectSpeed,
        'effectSensitivity': effectSensitivity,
        'effectOpacity': effectOpacity,
        if (effectColorHex != null) 'effectColorHex': effectColorHex,
        'useArtworkColors': useArtworkColors,
        'ringThickness': ringThickness,
        'ringRadiusFactor': ringRadiusFactor,
        'waveformThickness': waveformThickness,
        'waveformMirrored': waveformMirrored,
        'waveformFilled': waveformFilled,
        'silkRibbonCount': silkRibbonCount,
        'rippleMaxCount': rippleMaxCount,
        'rippleThickness': rippleThickness,
        'artworkEffect': artworkEffect.id,
        'artworkAnimationIntensity': artworkAnimationIntensity,
        'artworkAnimationSpeed': artworkAnimationSpeed,
        'artworkDiffusionBlur': artworkDiffusionBlur,
        'artworkFloatingDistance': artworkFloatingDistance,
        'lyricPreset': lyricPreset.id,
        'lyricFontScale': lyricFontScale,
        'lyricLineSpacing': lyricLineSpacing,
        'lyricAlignment': lyricAlignment.name,
        if (lyricHighlightHex != null) 'lyricHighlightHex': lyricHighlightHex,
        'lyricSoftFocusBlur': lyricSoftFocusBlur,
        'lyricAnimationIntensity': lyricAnimationIntensity,
        'poetrySerif': poetrySerif,
      };

  String exportSbThemeJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Strictly validates `.sbtheme` JSON (v1 and v2), strips obsolete Aurora keys,
  /// and migrates legacy presets without crashing. Throws [FormatException] on malicious payloads.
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
    if (version is! int || version < 1 || version > 2) {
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
    final rawDesc = decoded['description'];
    if (rawDesc is String &&
        (rawDesc.length > 240 || _containsUnsafeText(rawDesc))) {
      throw const FormatException('Invalid or unsafe theme description.');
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

    int intField(String k, int fallback, int min, int max) {
      final v = decoded[k];
      if (v is num) return v.toInt().clamp(min, max);
      return fallback;
    }

    int hexField(String k, int fallback) {
      final v = decoded[k];
      if (v is int) return (v & 0x00FFFFFF) | 0xFF000000;
      return fallback;
    }

    int? optionalHexField(String k) {
      final v = decoded[k];
      if (v is int) return (v & 0x00FFFFFF) | 0xFF000000;
      return null;
    }

    bool boolField(String k, bool fallback) {
      final v = decoded[k];
      return v is bool ? v : fallback;
    }

    T enumField<T extends Enum>(String k, List<T> values, T fallback) {
      final v = decoded[k];
      if (v is String) {
        return values.firstWhere((e) => e.name == v, orElse: () => fallback);
      }
      return fallback;
    }

    final rawFont = decoded['fontFamily'];
    final safeFont = (rawFont is String &&
            const {'Georgia', 'monospace', 'sans-serif'}.contains(rawFont))
        ? rawFont
        : null;

    // Legacy v1 migration: infer preset cleanly from v1 brightness or explicit v2 preset
    final brightness = enumField('brightness', Brightness.values, Brightness.light);
    final preset = decoded.containsKey('preset')
        ? BuiltInThemePreset.fromId(decoded['preset'] as String?)
        : (version == 1
            ? (brightness == Brightness.dark
                ? BuiltInThemePreset.liquidGlass
                : BuiltInThemePreset.softLight)
            : BuiltInThemePreset.softLight);
    final baseDefaults = forBuiltInPreset(preset, systemBrightness: brightness);

    // Note: Legacy keys (`auroraEnabled`, `auroraBrightness`, `auroraSpeedSeconds`,
    // `auroraCornerOnly`) are intentionally ignored so legacy files migrate safely.
    final rawEffect = decoded['visualEffect'] as String? ??
        decoded['visualizerStyle'] as String?;
    final rawLayout = decoded['nowPlayingLayout'] as String? ??
        decoded['fullscreenLayout'] as String?;

    return SoundBloomThemeConfig(
      id: safeId,
      name: name.trim(),
      schemaVersion: 2,
      author: (decoded['author'] as String?)?.trim().isNotEmpty == true
          ? (decoded['author'] as String).trim()
          : 'Community Author',
      description: (decoded['description'] as String?)?.trim() ?? '',
      category: (decoded['category'] as String?)?.trim().isNotEmpty == true
          ? (decoded['category'] as String).trim()
          : baseDefaults.category,
      preset: preset,
      brightness: brightness,
      backgroundHex: hexField('backgroundHex', baseDefaults.backgroundHex),
      secondaryBackgroundHex:
          hexField('secondaryBackgroundHex', baseDefaults.secondaryBackgroundHex),
      surfaceHex: hexField('surfaceHex', baseDefaults.surfaceHex),
      primaryTextHex: hexField('primaryTextHex', baseDefaults.primaryTextHex),
      secondaryTextHex: hexField('secondaryTextHex', baseDefaults.secondaryTextHex),
      accentHex: hexField(
        'accentHex',
        hexField('iceBlueHex', baseDefaults.accentHex),
      ),
      secondaryAccentHex: hexField(
        'secondaryAccentHex',
        hexField('violetHex', baseDefaults.secondaryAccentHex),
      ),
      fontFamily: safeFont,
      fontSizeScale: numField('fontSizeScale', 1.0, 0.85, 1.35),
      compactDensity: boolField('compactDensity', false),
      glassBlurSigma:
          numField('glassBlurSigma', baseDefaults.glassBlurSigma, 0.0, 32.0),
      glassTintOpacity:
          numField('glassTintOpacity', baseDefaults.glassTintOpacity, 0.08, 1.0),
      panelRadius: numField('panelRadius', baseDefaults.panelRadius, 8.0, 32.0),
      artworkShape: ArtworkShape.fromSerialized(decoded['artworkShape'] as String?),
      nowPlayingLayout: NowPlayingLayout.fromSerialized(rawLayout),
      visualEffect: MusicReactiveEffect.fromSerialized(rawEffect),
      effectIntensity: numField('effectIntensity', 0.72, 0.15, 1.5),
      effectSpeed: numField('effectSpeed', 1.0, 0.2, 2.0),
      effectSensitivity: numField('effectSensitivity', 1.0, 0.3, 2.0),
      effectOpacity: numField('effectOpacity', 0.72, 0.1, 1.0),
      effectColorHex: optionalHexField('effectColorHex'),
      useArtworkColors: boolField('useArtworkColors', true),
      ringThickness: numField('ringThickness', 3.0, 1.5, 8.0),
      ringRadiusFactor: numField('ringRadiusFactor', 0.78, 0.55, 0.96),
      waveformThickness: numField('waveformThickness', 2.5, 1.5, 6.0),
      waveformMirrored: boolField('waveformMirrored', true),
      waveformFilled: boolField('waveformFilled', true),
      silkRibbonCount: intField('silkRibbonCount', 3, 2, 6),
      rippleMaxCount: intField('rippleMaxCount', 4, 2, 8),
      rippleThickness: numField('rippleThickness', 2.5, 1.5, 6.0),
      artworkEffect:
          ArtworkEffect.fromSerialized(decoded['artworkEffect'] as String?),
      artworkAnimationIntensity:
          numField('artworkAnimationIntensity', 0.65, 0.1, 1.4),
      artworkAnimationSpeed: numField('artworkAnimationSpeed', 1.0, 0.2, 2.0),
      artworkDiffusionBlur: numField('artworkDiffusionBlur', 32.0, 8.0, 56.0),
      artworkFloatingDistance:
          numField('artworkFloatingDistance', 7.0, 2.0, 14.0),
      lyricPreset:
          LyricStylePreset.fromSerialized(decoded['lyricPreset'] as String?),
      lyricFontScale: numField('lyricFontScale', 1.0, 0.75, 1.5),
      lyricLineSpacing: numField('lyricLineSpacing', 14.0, 6.0, 24.0),
      lyricAlignment:
          enumField('lyricAlignment', TextAlign.values, TextAlign.center),
      lyricHighlightHex: optionalHexField('lyricHighlightHex'),
      lyricSoftFocusBlur: boolField('lyricSoftFocusBlur', true),
      lyricAnimationIntensity:
          numField('lyricAnimationIntensity', 1.0, 0.2, 1.5),
      poetrySerif: boolField('poetrySerif', true),
    );
  }

  /// Safe fallback loader guaranteeing corrupted local settings never crash startup.
  static SoundBloomThemeConfig parseOrDefault(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return softLight;
    try {
      return parseSbThemeJson(rawJson);
    } catch (_) {
      return softLight;
    }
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
    String? description,
    String? category,
    BuiltInThemePreset? preset,
    Brightness? brightness,
    int? backgroundHex,
    int? secondaryBackgroundHex,
    int? surfaceHex,
    int? primaryTextHex,
    int? secondaryTextHex,
    int? accentHex,
    int? secondaryAccentHex,
    String? fontFamily,
    bool clearFontFamily = false,
    double? fontSizeScale,
    bool? compactDensity,
    double? glassBlurSigma,
    double? glassTintOpacity,
    double? panelRadius,
    ArtworkShape? artworkShape,
    NowPlayingLayout? nowPlayingLayout,
    MusicReactiveEffect? visualEffect,
    double? effectIntensity,
    double? effectSpeed,
    double? effectSensitivity,
    double? effectOpacity,
    int? effectColorHex,
    bool clearEffectColor = false,
    bool? useArtworkColors,
    double? ringThickness,
    double? ringRadiusFactor,
    double? waveformThickness,
    bool? waveformMirrored,
    bool? waveformFilled,
    int? silkRibbonCount,
    int? rippleMaxCount,
    double? rippleThickness,
    ArtworkEffect? artworkEffect,
    double? artworkAnimationIntensity,
    double? artworkAnimationSpeed,
    double? artworkDiffusionBlur,
    double? artworkFloatingDistance,
    LyricStylePreset? lyricPreset,
    double? lyricFontScale,
    double? lyricLineSpacing,
    TextAlign? lyricAlignment,
    int? lyricHighlightHex,
    bool clearLyricHighlight = false,
    bool? lyricSoftFocusBlur,
    double? lyricAnimationIntensity,
    bool? poetrySerif,
  }) {
    return SoundBloomThemeConfig(
      id: id ?? this.id,
      name: name ?? this.name,
      schemaVersion: 2,
      author: author ?? this.author,
      description: description ?? this.description,
      category: category ?? this.category,
      preset: preset ?? this.preset,
      brightness: brightness ?? this.brightness,
      backgroundHex: backgroundHex ?? this.backgroundHex,
      secondaryBackgroundHex:
          secondaryBackgroundHex ?? this.secondaryBackgroundHex,
      surfaceHex: surfaceHex ?? this.surfaceHex,
      primaryTextHex: primaryTextHex ?? this.primaryTextHex,
      secondaryTextHex: secondaryTextHex ?? this.secondaryTextHex,
      accentHex: accentHex ?? this.accentHex,
      secondaryAccentHex: secondaryAccentHex ?? this.secondaryAccentHex,
      fontFamily: clearFontFamily ? null : (fontFamily ?? this.fontFamily),
      fontSizeScale: fontSizeScale ?? this.fontSizeScale,
      compactDensity: compactDensity ?? this.compactDensity,
      glassBlurSigma: glassBlurSigma ?? this.glassBlurSigma,
      glassTintOpacity: glassTintOpacity ?? this.glassTintOpacity,
      panelRadius: panelRadius ?? this.panelRadius,
      artworkShape: artworkShape ?? this.artworkShape,
      nowPlayingLayout: nowPlayingLayout ?? this.nowPlayingLayout,
      visualEffect: visualEffect ?? this.visualEffect,
      effectIntensity: effectIntensity ?? this.effectIntensity,
      effectSpeed: effectSpeed ?? this.effectSpeed,
      effectSensitivity: effectSensitivity ?? this.effectSensitivity,
      effectOpacity: effectOpacity ?? this.effectOpacity,
      effectColorHex:
          clearEffectColor ? null : (effectColorHex ?? this.effectColorHex),
      useArtworkColors: useArtworkColors ?? this.useArtworkColors,
      ringThickness: ringThickness ?? this.ringThickness,
      ringRadiusFactor: ringRadiusFactor ?? this.ringRadiusFactor,
      waveformThickness: waveformThickness ?? this.waveformThickness,
      waveformMirrored: waveformMirrored ?? this.waveformMirrored,
      waveformFilled: waveformFilled ?? this.waveformFilled,
      silkRibbonCount: silkRibbonCount ?? this.silkRibbonCount,
      rippleMaxCount: rippleMaxCount ?? this.rippleMaxCount,
      rippleThickness: rippleThickness ?? this.rippleThickness,
      artworkEffect: artworkEffect ?? this.artworkEffect,
      artworkAnimationIntensity:
          artworkAnimationIntensity ?? this.artworkAnimationIntensity,
      artworkAnimationSpeed:
          artworkAnimationSpeed ?? this.artworkAnimationSpeed,
      artworkDiffusionBlur: artworkDiffusionBlur ?? this.artworkDiffusionBlur,
      artworkFloatingDistance:
          artworkFloatingDistance ?? this.artworkFloatingDistance,
      lyricPreset: lyricPreset ?? this.lyricPreset,
      lyricFontScale: lyricFontScale ?? this.lyricFontScale,
      lyricLineSpacing: lyricLineSpacing ?? this.lyricLineSpacing,
      lyricAlignment: lyricAlignment ?? this.lyricAlignment,
      lyricHighlightHex:
          clearLyricHighlight ? null : (lyricHighlightHex ?? this.lyricHighlightHex),
      lyricSoftFocusBlur: lyricSoftFocusBlur ?? this.lyricSoftFocusBlur,
      lyricAnimationIntensity:
          lyricAnimationIntensity ?? this.lyricAnimationIntensity,
      poetrySerif: poetrySerif ?? this.poetrySerif,
    );
  }
}
