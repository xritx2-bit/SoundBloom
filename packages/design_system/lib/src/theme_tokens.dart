import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Four official built-in SoundBloom application themes.
enum BuiltInThemePreset {
  softLight('softLight', 'Soft Light', 'Warm ivory, soft shadows, clean clarity'),
  liquidGlass('liquidGlass', 'Liquid Glass', 'Frosted glass depth & adaptive color'),
  midnightMinimal('midnightMinimal', 'Midnight Minimal', 'Deep charcoal, clean hierarchy'),
  amoled('amoled', 'AMOLED', 'Pure #000000 black with crisp contrast');

  const BuiltInThemePreset(this.id, this.label, this.tagline);
  final String id;
  final String label;
  final String tagline;

  static BuiltInThemePreset fromId(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'softlight' || 'soft_light' || 't7' => BuiltInThemePreset.softLight,
      'liquidglass' || 'liquid_glass' || 't1' => BuiltInThemePreset.liquidGlass,
      'midnightminimal' || 'midnight_minimal' || 't2' => BuiltInThemePreset.midnightMinimal,
      'amoled' || 't8' => BuiltInThemePreset.amoled,
      _ => BuiltInThemePreset.softLight,
    };
  }
}

/// Ensures foreground text maintains readable WCAG contrast against [background].
Color ensureAccessibleContrast(Color foreground, Color background, {double minRatio = 4.5}) {
  final bgLum = background.computeLuminance();
  double ratio(Color fg) {
    final l1 = fg.computeLuminance();
    final hi = l1 > bgLum ? l1 : bgLum;
    final lo = l1 > bgLum ? bgLum : l1;
    return (hi + 0.05) / (lo + 0.05);
  }

  if (ratio(foreground) >= minRatio) return foreground;
  final fallback = bgLum > 0.5 ? const Color(0xFF1C1E21) : const Color(0xFFF8FAFC);
  return ratio(fallback) >= ratio(foreground) ? fallback : foreground;
}

/// Theme extension carrying centralized palette, surface, glass, and motion tokens.
class SoundBloomGlassTokens extends ThemeExtension<SoundBloomGlassTokens> {
  const SoundBloomGlassTokens({
    required this.preset,
    required this.mainBackground,
    required this.secondaryBackground,
    required this.surfaceColor,
    required this.primaryText,
    required this.secondaryText,
    required this.accentColor,
    required this.secondaryAccent,
    required this.blurSigma,
    required this.panelTintOpacity,
    required this.panelRadius,
    required this.isGlassSurface,
    required this.shadowAlpha,
    required this.lowPowerOpaqueMode,
    required this.reducedMotion,
    required this.highContrast,
    required this.glassTintColor,
    required this.borderColor,
    required this.canvasGradientStart,
    required this.canvasGradientEnd,
    this.fontFamily,
  });

  final BuiltInThemePreset preset;
  final Color mainBackground;
  final Color secondaryBackground;
  final Color surfaceColor;
  final Color primaryText;
  final Color secondaryText;
  final Color accentColor;
  final Color secondaryAccent;
  final double blurSigma;
  final double panelTintOpacity;
  final double panelRadius;
  final bool isGlassSurface;
  final double shadowAlpha;
  final bool lowPowerOpaqueMode;
  final bool reducedMotion;
  final bool highContrast;
  final Color glassTintColor;
  final Color borderColor;
  final Color canvasGradientStart;
  final Color canvasGradientEnd;
  final String? fontFamily;

  /// Legacy convenience getters preserved for shared visualizer/component compatibility.
  Color get iceBlueAccent => accentColor;
  Color get violetAccent => secondaryAccent;

  /// T7 — Soft Light (default for new installations).
  factory SoundBloomGlassTokens.softLight({
    Color mainBackground = const Color(0xFFF7F6F2),
    Color secondaryBackground = const Color(0xFFEFEDE7),
    Color surfaceColor = const Color(0xFFFFFFFF),
    Color primaryText = const Color(0xFF202124),
    Color secondaryText = const Color(0xFF5F615C),
    Color accentColor = const Color(0xFF789A88),
    Color secondaryAccent = const Color(0xFF5E7E6E),
    double panelRadius = 18.0,
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
    bool highContrast = false,
    String? fontFamily,
  }) {
    final safePrimary = ensureAccessibleContrast(primaryText, surfaceColor);
    final safeSecondary = ensureAccessibleContrast(
      highContrast ? safePrimary : secondaryText,
      mainBackground,
      minRatio: 4.5,
    );
    return SoundBloomGlassTokens(
      preset: BuiltInThemePreset.softLight,
      mainBackground: mainBackground,
      secondaryBackground: secondaryBackground,
      surfaceColor: surfaceColor,
      primaryText: safePrimary,
      secondaryText: safeSecondary,
      accentColor: accentColor,
      secondaryAccent: secondaryAccent,
      blurSigma: 0.0,
      panelTintOpacity: 1.0,
      panelRadius: panelRadius,
      isGlassSurface: false,
      shadowAlpha: highContrast ? 0.12 : 0.06,
      lowPowerOpaqueMode: lowPowerOpaqueMode,
      reducedMotion: reducedMotion,
      highContrast: highContrast,
      glassTintColor: surfaceColor,
      borderColor: highContrast ? const Color(0xFF202124) : const Color(0x14202124),
      canvasGradientStart: mainBackground,
      canvasGradientEnd: secondaryBackground,
      fontFamily: fontFamily,
    );
  }

  /// T1 — Liquid Glass (frosted translucent cards, controlled blur & contrast).
  factory SoundBloomGlassTokens.liquidGlass({
    Brightness brightness = Brightness.dark,
    double blurSigma = 20.0,
    double panelTintOpacity = 0.14,
    double panelRadius = 20.0,
    Color accentColor = const Color(0xFF38BDF8),
    Color secondaryAccent = const Color(0xFF8B5CF6),
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
    bool highContrast = false,
    String? fontFamily,
  }) {
    final isDark = brightness == Brightness.dark;
    final mainBg = isDark ? const Color(0xFF0B111E) : const Color(0xFFEAF1FA);
    final secBg = isDark ? const Color(0xFF111B2E) : const Color(0xFFDDE7F5);
    final surf = isDark ? const Color(0xFF172236) : const Color(0xFFFDFEFF);
    final rawText = isDark ? const Color(0xFFF3F6FA) : const Color(0xFF151B26);
    final rawSecText = isDark ? const Color(0xFFAAB4C4) : const Color(0xFF4F5969);
    return SoundBloomGlassTokens(
      preset: BuiltInThemePreset.liquidGlass,
      mainBackground: mainBg,
      secondaryBackground: secBg,
      surfaceColor: surf,
      primaryText: ensureAccessibleContrast(rawText, surf),
      secondaryText: ensureAccessibleContrast(
        highContrast ? rawText : rawSecText,
        mainBg,
      ),
      accentColor: accentColor,
      secondaryAccent: secondaryAccent,
      blurSigma: lowPowerOpaqueMode ? 0.0 : blurSigma.clamp(0.0, 32.0),
      panelTintOpacity: lowPowerOpaqueMode
          ? 1.0
          : panelTintOpacity.clamp(0.08, isDark ? 0.34 : 0.82),
      panelRadius: panelRadius,
      isGlassSurface: !lowPowerOpaqueMode,
      shadowAlpha: isDark ? 0.24 : 0.07,
      lowPowerOpaqueMode: lowPowerOpaqueMode,
      reducedMotion: reducedMotion,
      highContrast: highContrast,
      glassTintColor: isDark ? const Color(0xFFFFFFFF) : const Color(0xFFFFFFFF),
      borderColor: isDark
          ? (highContrast ? const Color(0x75FFFFFF) : const Color(0x28FFFFFF))
          : (highContrast ? const Color(0xFF1E293B) : const Color(0x99FFFFFF)),
      canvasGradientStart: mainBg,
      canvasGradientEnd: secBg,
      fontFamily: fontFamily,
    );
  }

  /// T2 — Midnight Minimal (charcoal dark mode with restrained accents).
  factory SoundBloomGlassTokens.midnightMinimal({
    Color mainBackground = const Color(0xFF121212),
    Color secondaryBackground = const Color(0xFF181818),
    Color surfaceColor = const Color(0xFF222222),
    Color primaryText = const Color(0xFFF5F5F5),
    Color secondaryText = const Color(0xFFA7A7A7),
    Color accentColor = const Color(0xFF7CA7D9),
    Color secondaryAccent = const Color(0xFF5D89BC),
    double panelRadius = 16.0,
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
    bool highContrast = false,
    String? fontFamily,
  }) {
    return SoundBloomGlassTokens(
      preset: BuiltInThemePreset.midnightMinimal,
      mainBackground: mainBackground,
      secondaryBackground: secondaryBackground,
      surfaceColor: surfaceColor,
      primaryText: ensureAccessibleContrast(primaryText, surfaceColor),
      secondaryText: ensureAccessibleContrast(
        highContrast ? primaryText : secondaryText,
        mainBackground,
      ),
      accentColor: accentColor,
      secondaryAccent: secondaryAccent,
      blurSigma: 0.0,
      panelTintOpacity: 1.0,
      panelRadius: panelRadius,
      isGlassSurface: false,
      shadowAlpha: 0.20,
      lowPowerOpaqueMode: lowPowerOpaqueMode,
      reducedMotion: reducedMotion,
      highContrast: highContrast,
      glassTintColor: surfaceColor,
      borderColor: highContrast ? const Color(0x99FFFFFF) : const Color(0x16FFFFFF),
      canvasGradientStart: mainBackground,
      canvasGradientEnd: mainBackground,
      fontFamily: fontFamily,
    );
  }

  /// T8 — AMOLED (pure #000000 main background, zero transparency, crisp borders).
  factory SoundBloomGlassTokens.amoled({
    Color accentColor = const Color(0xFF5CC8FF),
    Color secondaryAccent = const Color(0xFF8AA8FF),
    double panelRadius = 16.0,
    bool reducedMotion = false,
    bool highContrast = false,
    String? fontFamily,
  }) {
    const mainBg = Color(0xFF000000);
    const secBg = Color(0xFF0B0B0D);
    const surf = Color(0xFF141417);
    const fg = Color(0xFFFFFFFF);
    const secFg = Color(0xFFB0B4BC);
    return SoundBloomGlassTokens(
      preset: BuiltInThemePreset.amoled,
      mainBackground: mainBg,
      secondaryBackground: secBg,
      surfaceColor: surf,
      primaryText: fg,
      secondaryText: highContrast ? fg : secFg,
      accentColor: accentColor,
      secondaryAccent: secondaryAccent,
      blurSigma: 0.0,
      panelTintOpacity: 1.0,
      panelRadius: panelRadius,
      isGlassSurface: false,
      shadowAlpha: 0.0,
      lowPowerOpaqueMode: true,
      reducedMotion: reducedMotion,
      highContrast: highContrast,
      glassTintColor: surf,
      borderColor: highContrast ? const Color(0xB3FFFFFF) : const Color(0xFF26262C),
      canvasGradientStart: mainBg,
      canvasGradientEnd: mainBg,
      fontFamily: fontFamily,
    );
  }

  /// Legacy aliases kept so existing package code compiles cleanly during migration.
  factory SoundBloomGlassTokens.dark({
    double blurSigma = 20.0,
    double panelTintOpacity = 0.14,
    double panelRadius = 20.0,
    Color iceBlueAccent = const Color(0xFF38BDF8),
    Color violetAccent = const Color(0xFF8B5CF6),
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
  }) =>
      SoundBloomGlassTokens.liquidGlass(
        brightness: Brightness.dark,
        blurSigma: blurSigma,
        panelTintOpacity: panelTintOpacity,
        panelRadius: panelRadius,
        accentColor: iceBlueAccent,
        secondaryAccent: violetAccent,
        lowPowerOpaqueMode: lowPowerOpaqueMode,
        reducedMotion: reducedMotion,
      );

  factory SoundBloomGlassTokens.light({
    double blurSigma = 0.0,
    double panelTintOpacity = 1.0,
    double panelRadius = 18.0,
    Color iceBlueAccent = const Color(0xFF789A88),
    Color violetAccent = const Color(0xFF5E7E6E),
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
  }) =>
      SoundBloomGlassTokens.softLight(
        accentColor: iceBlueAccent,
        secondaryAccent: violetAccent,
        panelRadius: panelRadius,
        lowPowerOpaqueMode: lowPowerOpaqueMode,
        reducedMotion: reducedMotion,
      );

  @override
  SoundBloomGlassTokens copyWith({
    BuiltInThemePreset? preset,
    Color? mainBackground,
    Color? secondaryBackground,
    Color? surfaceColor,
    Color? primaryText,
    Color? secondaryText,
    Color? accentColor,
    Color? secondaryAccent,
    double? blurSigma,
    double? panelTintOpacity,
    double? panelRadius,
    bool? isGlassSurface,
    double? shadowAlpha,
    bool? lowPowerOpaqueMode,
    bool? reducedMotion,
    bool? highContrast,
    Color? glassTintColor,
    Color? borderColor,
    Color? canvasGradientStart,
    Color? canvasGradientEnd,
    String? fontFamily,
  }) {
    return SoundBloomGlassTokens(
      preset: preset ?? this.preset,
      mainBackground: mainBackground ?? this.mainBackground,
      secondaryBackground: secondaryBackground ?? this.secondaryBackground,
      surfaceColor: surfaceColor ?? this.surfaceColor,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      accentColor: accentColor ?? this.accentColor,
      secondaryAccent: secondaryAccent ?? this.secondaryAccent,
      blurSigma: blurSigma ?? this.blurSigma,
      panelTintOpacity: panelTintOpacity ?? this.panelTintOpacity,
      panelRadius: panelRadius ?? this.panelRadius,
      isGlassSurface: isGlassSurface ?? this.isGlassSurface,
      shadowAlpha: shadowAlpha ?? this.shadowAlpha,
      lowPowerOpaqueMode: lowPowerOpaqueMode ?? this.lowPowerOpaqueMode,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      highContrast: highContrast ?? this.highContrast,
      glassTintColor: glassTintColor ?? this.glassTintColor,
      borderColor: borderColor ?? this.borderColor,
      canvasGradientStart: canvasGradientStart ?? this.canvasGradientStart,
      canvasGradientEnd: canvasGradientEnd ?? this.canvasGradientEnd,
      fontFamily: fontFamily ?? this.fontFamily,
    );
  }

  @override
  SoundBloomGlassTokens lerp(
    covariant ThemeExtension<SoundBloomGlassTokens>? other,
    double t,
  ) {
    if (other is! SoundBloomGlassTokens) return this;
    return SoundBloomGlassTokens(
      preset: t < 0.5 ? preset : other.preset,
      mainBackground: Color.lerp(mainBackground, other.mainBackground, t)!,
      secondaryBackground: Color.lerp(secondaryBackground, other.secondaryBackground, t)!,
      surfaceColor: Color.lerp(surfaceColor, other.surfaceColor, t)!,
      primaryText: Color.lerp(primaryText, other.primaryText, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      accentColor: Color.lerp(accentColor, other.accentColor, t)!,
      secondaryAccent: Color.lerp(secondaryAccent, other.secondaryAccent, t)!,
      blurSigma: lerpDouble(blurSigma, other.blurSigma, t),
      panelTintOpacity: lerpDouble(panelTintOpacity, other.panelTintOpacity, t),
      panelRadius: lerpDouble(panelRadius, other.panelRadius, t),
      isGlassSurface: t < 0.5 ? isGlassSurface : other.isGlassSurface,
      shadowAlpha: lerpDouble(shadowAlpha, other.shadowAlpha, t),
      lowPowerOpaqueMode: t < 0.5 ? lowPowerOpaqueMode : other.lowPowerOpaqueMode,
      reducedMotion: t < 0.5 ? reducedMotion : other.reducedMotion,
      highContrast: t < 0.5 ? highContrast : other.highContrast,
      glassTintColor: Color.lerp(glassTintColor, other.glassTintColor, t)!,
      borderColor: Color.lerp(borderColor, other.borderColor, t)!,
      canvasGradientStart: Color.lerp(canvasGradientStart, other.canvasGradientStart, t)!,
      canvasGradientEnd: Color.lerp(canvasGradientEnd, other.canvasGradientEnd, t)!,
      fontFamily: t < 0.5 ? fontFamily : other.fontFamily,
    );
  }

  static double lerpDouble(double a, double b, double t) => a + (b - a) * t;
}

/// Centralized SoundBloom [ThemeData] builder responding across all 4 built-in themes.
abstract final class SoundBloomTheme {
  static ThemeData build({
    required Brightness brightness,
    SoundBloomGlassTokens? tokens,
  }) {
    final active = tokens ??
        (brightness == Brightness.dark
            ? SoundBloomGlassTokens.midnightMinimal()
            : SoundBloomGlassTokens.softLight());
    final resolvedBrightness = active.mainBackground.computeLuminance() > 0.5
        ? Brightness.light
        : Brightness.dark;
    final onAccent = ensureAccessibleContrast(
      Colors.white,
      active.accentColor,
      minRatio: 4.5,
    );

    final colorScheme = ColorScheme(
      brightness: resolvedBrightness,
      primary: active.accentColor,
      onPrimary: onAccent,
      primaryContainer: active.accentColor.withValues(alpha: resolvedBrightness == Brightness.light ? 0.16 : 0.24),
      onPrimaryContainer: active.primaryText,
      secondary: active.secondaryAccent,
      onSecondary: onAccent,
      surface: active.surfaceColor,
      onSurface: active.primaryText,
      surfaceContainerHighest: active.secondaryBackground,
      onSurfaceVariant: active.secondaryText,
      outline: active.borderColor,
      error: const Color(0xFFD93848),
      onError: Colors.white,
    );

    final baseTextTheme = TextTheme(
      headlineMedium: TextStyle(
        fontFamily: active.fontFamily,
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: active.primaryText,
      ),
      titleLarge: TextStyle(
        fontFamily: active.fontFamily,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        color: active.primaryText,
      ),
      titleMedium: TextStyle(
        fontFamily: active.fontFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: active.primaryText,
      ),
      bodyLarge: TextStyle(
        fontFamily: active.fontFamily,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        color: active.primaryText,
      ),
      bodyMedium: TextStyle(
        fontFamily: active.fontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
        color: active.primaryText,
      ),
      bodySmall: TextStyle(
        fontFamily: active.fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w400,
        color: active.secondaryText,
      ),
      labelLarge: TextStyle(
        fontFamily: active.fontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: active.primaryText,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: active.fontFamily,
      brightness: resolvedBrightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: active.mainBackground,
      cardColor: active.surfaceColor,
      dividerColor: active.borderColor,
      extensions: [active],
      textTheme: baseTextTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: active.primaryText,
        systemOverlayStyle: resolvedBrightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: active.secondaryBackground,
        indicatorColor: active.accentColor.withValues(
          alpha: resolvedBrightness == Brightness.light ? 0.20 : 0.25,
        ),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? active.accentColor : active.secondaryText,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: active.fontFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? active.primaryText : active.secondaryText,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: active.secondaryBackground,
        selectedColor: active.accentColor.withValues(
          alpha: resolvedBrightness == Brightness.light ? 0.20 : 0.26,
        ),
        labelStyle: TextStyle(
          fontFamily: active.fontFamily,
          color: active.primaryText,
          fontSize: 13,
        ),
        side: BorderSide(color: active.borderColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: active.accentColor,
        inactiveTrackColor: active.borderColor,
        thumbColor: active.accentColor,
        overlayColor: active.accentColor.withValues(alpha: 0.14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: active.accentColor,
          foregroundColor: onAccent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: active.primaryText,
          side: BorderSide(color: active.borderColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: active.surfaceColor,
        titleTextStyle: baseTextTheme.titleLarge,
        contentTextStyle: baseTextTheme.bodyMedium,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(active.panelRadius),
        ),
      ),
    );
  }
}
