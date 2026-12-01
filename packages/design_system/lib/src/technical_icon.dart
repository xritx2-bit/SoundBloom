import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'motion_tokens.dart';

/// Identifiers for SoundBloom's geometric 1.5px stroke Technical icon set.
enum TechnicalIconName {
  effects('effects'),
  bitPerfect('bit_perfect'),
  dac('dac'),
  discover('discover'),
  download('download'),
  eq('eq'),
  fullscreen('fullscreen'),
  fullscreenExit('fullscreen_exit'),
  headphones('headphones'),
  heart('heart'),
  history('history'),
  home('home'),
  iem('iem'),
  library('library'),
  lyrics('lyrics'),
  more('more'),
  next('next'),
  palette('palette'),
  pause('pause'),
  play('play'),
  playlist('playlist'),
  prev('prev'),
  queue('queue'),
  repeat('repeat'),
  repeatOne('repeat_one'),
  search('search'),
  settings('settings'),
  shuffle('shuffle'),
  signalPath('signal_path'),
  volumeHigh('volume_high'),
  volumeMute('volume_mute');

  const TechnicalIconName(this.assetStem);
  final String assetStem;
}

/// Renders an original SoundBloom Technical SVG icon with uniform color tinting.
class TechnicalIcon extends StatelessWidget {
  const TechnicalIcon(
    this.icon, {
    super.key,
    this.size = 20,
    this.color,
    this.semanticLabel,
  });

  final TechnicalIconName icon;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ?? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.9);
    return SvgPicture.asset(
      'packages/design_system/assets/icons/${icon.assetStem}.svg',
      width: size,
      height: size,
      semanticsLabel: semanticLabel,
      colorFilter: ColorFilter.mode(effectiveColor, BlendMode.srcIn),
    );
  }
}

/// Animated Play/Pause morphing control adhering to the 220ms motion target.
class AnimatedPlayPauseIcon extends StatelessWidget {
  const AnimatedPlayPauseIcon({
    super.key,
    required this.isPlaying,
    this.size = 22,
    this.color,
  });

  final bool isPlaying;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: SoundBloomMotion.playPauseMorph,
      switchInCurve: SoundBloomMotion.smoothOut,
      switchOutCurve: SoundBloomMotion.smoothOut,
      transitionBuilder: (child, animation) {
        return ScaleTransition(
          scale: Tween<double>(begin: 0.78, end: 1.0).animate(animation),
          child: FadeTransition(opacity: animation, child: child),
        );
      },
      child: TechnicalIcon(
        isPlaying ? TechnicalIconName.pause : TechnicalIconName.play,
        key: ValueKey<bool>(isPlaying),
        size: size,
        color: color,
        semanticLabel: isPlaying ? 'Pause' : 'Play',
      ),
    );
  }
}
