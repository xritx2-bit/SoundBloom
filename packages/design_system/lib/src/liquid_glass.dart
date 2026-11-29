import 'dart:ui';

import 'package:flutter/material.dart';

import 'motion_tokens.dart';
import 'theme_tokens.dart';

/// Reusable Liquid Glass surface with specular rim, subtle lift on hover,
/// and an opaque low-power fallback mode.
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
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? cornerRadius;
  final double? tintOpacity;
  final double? blurSigma;
  final bool enableHoverLift;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final tokens = theme.extension<SoundBloomGlassTokens>() ??
        (isDark
            ? SoundBloomGlassTokens.dark()
            : SoundBloomGlassTokens.light());

    final radius = widget.cornerRadius ?? tokens.panelRadius;
    final tintOpacity = widget.tintOpacity ?? tokens.panelTintOpacity;
    final blurSigma = widget.blurSigma ?? tokens.blurSigma;
    final duration = tokens.reducedMotion
        ? SoundBloomMotion.reducedMotion
        : SoundBloomMotion.hover;

    final effectiveOpacity = _hovered
        ? (tintOpacity + (isDark ? 0.04 : 0.08)).clamp(0.0, 0.95)
        : tintOpacity;

    final borderColor = _focused
        ? tokens.iceBlueAccent
        : (_hovered
            ? tokens.borderColor.withValues(alpha: isDark ? 0.32 : 0.95)
            : tokens.borderColor);

    final decoration = BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      color: tokens.lowPowerOpaqueMode
          ? (isDark ? const Color(0xFF111A2B) : const Color(0xFFF5F8FD))
          : tokens.glassTintColor.withValues(alpha: effectiveOpacity),
      border: Border.all(
        color: borderColor,
        width: _focused ? 1.5 : 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08),
          blurRadius: _hovered ? 26 : 18,
          offset: Offset(0, _hovered ? 10 : 6),
        ),
      ],
    );

    Widget content = Container(
      padding: widget.padding,
      decoration: decoration,
      child: Material(
        type: MaterialType.transparency,
        child: widget.child,
      ),
    );

    if (!tokens.lowPowerOpaqueMode && blurSigma > 0.5) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: content,
        ),
      );
    }

    final liftY = (widget.enableHoverLift && _hovered && !tokens.reducedMotion)
        ? -4.0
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
