import 'package:flutter/material.dart';

/// Theme extension carrying adjustable Liquid Glass and performance parameters.
class SoundBloomGlassTokens extends ThemeExtension<SoundBloomGlassTokens> {
  const SoundBloomGlassTokens({
    required this.blurSigma,
    required this.panelTintOpacity,
    required this.panelRadius,
    required this.iceBlueAccent,
    required this.violetAccent,
    required this.lowPowerOpaqueMode,
    required this.reducedMotion,
    required this.glassTintColor,
    required this.borderColor,
    required this.canvasGradientStart,
    required this.canvasGradientEnd,
  });

  final double blurSigma;
  final double panelTintOpacity;
  final double panelRadius;
  final Color iceBlueAccent;
  final Color violetAccent;
  final bool lowPowerOpaqueMode;
  final bool reducedMotion;
  final Color glassTintColor;
  final Color borderColor;
  final Color canvasGradientStart;
  final Color canvasGradientEnd;

  factory SoundBloomGlassTokens.dark({
    double blurSigma = 24.0,
    double panelTintOpacity = 0.11,
    double panelRadius = 20.0,
    Color iceBlueAccent = const Color(0xFF38BDF8),
    Color violetAccent = const Color(0xFF8B5CF6),
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
  }) {
    return SoundBloomGlassTokens(
      blurSigma: blurSigma,
      panelTintOpacity: panelTintOpacity,
      panelRadius: panelRadius,
      iceBlueAccent: iceBlueAccent,
      violetAccent: violetAccent,
      lowPowerOpaqueMode: lowPowerOpaqueMode,
      reducedMotion: reducedMotion,
      glassTintColor: const Color(0xFFFFFFFF),
      borderColor: const Color(0x2EFFFFFF),
      canvasGradientStart: const Color(0xFF070C17),
      canvasGradientEnd: const Color(0xFF0C1A2E),
    );
  }

  factory SoundBloomGlassTokens.light({
    double blurSigma = 24.0,
    double panelTintOpacity = 0.62,
    double panelRadius = 20.0,
    Color iceBlueAccent = const Color(0xFF0284C7),
    Color violetAccent = const Color(0xFF7C3AED),
    bool lowPowerOpaqueMode = false,
    bool reducedMotion = false,
  }) {
    return SoundBloomGlassTokens(
      blurSigma: blurSigma,
      panelTintOpacity: panelTintOpacity,
      panelRadius: panelRadius,
      iceBlueAccent: iceBlueAccent,
      violetAccent: violetAccent,
      lowPowerOpaqueMode: lowPowerOpaqueMode,
      reducedMotion: reducedMotion,
      glassTintColor: const Color(0xFFFFFFFF),
      borderColor: const Color(0xB8FFFFFF),
      canvasGradientStart: const Color(0xFFEAF2FC),
      canvasGradientEnd: const Color(0xFFDCE7F7),
    );
  }

  @override
  SoundBloomGlassTokens copyWith({
    double? blurSigma,
    double? panelTintOpacity,
    double? panelRadius,
    Color? iceBlueAccent,
    Color? violetAccent,
    bool? lowPowerOpaqueMode,
    bool? reducedMotion,
    Color? glassTintColor,
    Color? borderColor,
    Color? canvasGradientStart,
    Color? canvasGradientEnd,
  }) {
    return SoundBloomGlassTokens(
      blurSigma: blurSigma ?? this.blurSigma,
      panelTintOpacity: panelTintOpacity ?? this.panelTintOpacity,
      panelRadius: panelRadius ?? this.panelRadius,
      iceBlueAccent: iceBlueAccent ?? this.iceBlueAccent,
      violetAccent: violetAccent ?? this.violetAccent,
      lowPowerOpaqueMode: lowPowerOpaqueMode ?? this.lowPowerOpaqueMode,
      reducedMotion: reducedMotion ?? this.reducedMotion,
      glassTintColor: glassTintColor ?? this.glassTintColor,
      borderColor: borderColor ?? this.borderColor,
      canvasGradientStart: canvasGradientStart ?? this.canvasGradientStart,
      canvasGradientEnd: canvasGradientEnd ?? this.canvasGradientEnd,
    );
  }

  @override
  SoundBloomGlassTokens lerp(
    covariant ThemeExtension<SoundBloomGlassTokens>? other,
    double t,
  ) {
    if (other is! SoundBloomGlassTokens) return this;
    return SoundBloomGlassTokens(
      blurSigma: lerpDouble(blurSigma, other.blurSigma, t),
      panelTintOpacity: lerpDouble(panelTintOpacity, other.panelTintOpacity, t),
      panelRadius: lerpDouble(panelRadius, other.panelRadius, t),
      iceBlueAccent: Color.lerp(iceBlueAccent, other.iceBlueAccent, t)!,
      violetAccent: Color.lerp(violetAccent, other.violetAccent, t)!,
      lowPowerOpaqueMode: t < 0.5 ? lowPowerOpaqueMode : other.lowPowerOpaqueMode,
      reducedMotion: t < 0.5 ? reducedMotion : other.reducedMotion,
      glassTintColor: Color.lerp(glassTintColor, other.glassTintColor, t)!,
      borderColor: Color.lerp(borderColor, other.borderColor, t)!,
      canvasGradientStart:
          Color.lerp(canvasGradientStart, other.canvasGradientStart, t)!,
      canvasGradientEnd:
          Color.lerp(canvasGradientEnd, other.canvasGradientEnd, t)!,
    );
  }

  static double lerpDouble(double a, double b, double t) => a + (b - a) * t;
}

/// Builds light and dark SoundBloom [ThemeData] without generic Material defaults.
abstract final class SoundBloomTheme {
  static ThemeData build({
    required Brightness brightness,
    SoundBloomGlassTokens? tokens,
  }) {
    final isDark = brightness == Brightness.dark;
    final glass = tokens ??
        (isDark
            ? SoundBloomGlassTokens.dark()
            : SoundBloomGlassTokens.light());

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: glass.iceBlueAccent,
      onPrimary: isDark ? const Color(0xFF04101D) : Colors.white,
      secondary: glass.violetAccent,
      onSecondary: Colors.white,
      error: const Color(0xFFF43F5E),
      onError: Colors.white,
      surface: isDark ? const Color(0xFF0E1626) : const Color(0xFFF6F9FE),
      onSurface: isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: glass.canvasGradientStart,
      extensions: [glass],
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: colorScheme.onSurface,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: colorScheme.onSurface,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
        bodyMedium: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: colorScheme.onSurface.withValues(alpha: 0.86),
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: colorScheme.onSurface.withValues(alpha: 0.64),
        ),
      ),
    );
  }
}
