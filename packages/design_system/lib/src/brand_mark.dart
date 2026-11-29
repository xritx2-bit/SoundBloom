import 'package:flutter/material.dart';

/// Displays the approved three-petal Liquid Glass SoundBloom logo.
class SoundBloomBrandMark extends StatelessWidget {
  const SoundBloomBrandMark({
    super.key,
    this.size = 32,
    this.monochrome = false,
  });

  final double size;
  final bool monochrome;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final asset = monochrome
        ? (isDark
            ? 'packages/design_system/assets/branding/soundbloom_mono_white_256.png'
            : 'packages/design_system/assets/branding/soundbloom_mono_dark_256.png')
        : 'packages/design_system/assets/branding/soundbloom_logo_256.png';

    return Image.asset(
      asset,
      width: size,
      height: size,
      filterQuality: FilterQuality.high,
      semanticLabel: 'SoundBloom logo',
    );
  }
}
