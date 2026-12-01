import 'dart:ui';

import 'package:flutter/material.dart';

import 'motion_tokens.dart';
import 'theme_tokens.dart';

/// Theme-adaptive SoundBloom surface container.
///
/// Renders frosted blur exclusively under [BuiltInThemePreset.liquidGlass] when
/// [lowPowerOpaqueMode] is false; under Soft Light, Midnight Minimal, and AMOLED,
/// renders a crisp, minimal theme surface with restrained shadow and zero blur waste.
class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.cornerRadius,
    this.tintOpacity,
    this.blurSigma,
    this.enableHoverLift = false,
    this.onTap,
    this.semanticLabel,
    this.backgroundColorOverride,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? cornerRadius;
  final double? tintOpacity;
  final double? blurSigma;
  final bool enableHoverLift;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final Color? backgroundColorOverride;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>() ??
        (theme.brightness == Brightness.dark
            ? SoundBloomGlassTokens.midnightMinimal()
            : SoundBloomGlassTokens.softLight());

    final radius = widget.cornerRadius ?? tokens.panelRadius;
    final useGlass = tokens.isGlassSurface && !tokens.lowPowerOpaqueMode;
    final effectiveOpacity = widget.tintOpacity ?? tokens.panelTintOpacity;
    final blurSigma = useGlass ? (widget.blurSigma ?? tokens.blurSigma) : 0.0;
    final duration = tokens.reducedMotion
        ? SoundBloomMotion.reducedMotion
        : SoundBloomMotion.hover;

    final isDark = tokens.mainBackground.computeLuminance() <= 0.5;
    final baseColor = widget.backgroundColorOverride ??
        (useGlass
            ? tokens.glassTintColor.withValues(
                alpha: (_hovered
                        ? effectiveOpacity + (isDark ? 0.04 : 0.08)
                        : effectiveOpacity)
                    .clamp(0.06, 0.96),
              )
            : tokens.surfaceColor);

    final borderColor = _focused
        ? tokens.accentColor
        : (_hovered && tokens.preset != BuiltInThemePreset.amoled
            ? tokens.accentColor.withValues(alpha: 0.35)
            : tokens.borderColor);

    final shadows = tokens.shadowAlpha <= 0.005 || tokens.preset == BuiltInThemePreset.amoled
        ? const <BoxShadow>[]
        : <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(
                alpha: _hovered ? (tokens.shadowAlpha + 0.04).clamp(0.0, 0.45) : tokens.shadowAlpha,
              ),
              blurRadius: _hovered ? 24 : 16,
              offset: Offset(0, _hovered ? 8 : 4),
            ),
          ];

    Widget content = Container(
      padding: widget.padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: baseColor,
        border: Border.all(
          color: borderColor,
          width: _focused ? 1.5 : 1.0,
        ),
        boxShadow: shadows,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: widget.child,
      ),
    );

    if (useGlass && blurSigma > 0.5) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: content,
        ),
      );
    }

    final liftY = (widget.enableHoverLift && _hovered && !tokens.reducedMotion)
        ? -3.0
        : 0.0;

    Widget interactive = AnimatedContainer(
      duration: duration,
      curve: SoundBloomMotion.smoothOut,
      transform: Matrix4.translationValues(0, liftY, 0),
      child: content,
    );

    if (widget.onTap != null || widget.enableHoverLift) {
      interactive = FocusableActionDetector(
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        mouseCursor: widget.onTap != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: widget.onTap != null
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTap,
                  child: interactive,
                )
              : interactive,
        ),
      );
    }

    if (widget.semanticLabel != null) {
      return Semantics(
        label: widget.semanticLabel,
        button: widget.onTap != null,
        child: interactive,
      );
    }
    return interactive;
  }
}
