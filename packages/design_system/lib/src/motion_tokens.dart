import 'package:flutter/material.dart';

/// Coordinated motion durations and curves from DESIGN_SYSTEM.md.
abstract final class SoundBloomMotion {
  static const Duration hover = Duration(milliseconds: 150);
  static const Duration playPauseMorph = Duration(milliseconds: 220);
  static const Duration pageTransition = Duration(milliseconds: 300);
  static const Duration glassExpand = Duration(milliseconds: 400);
  static const Duration artworkCrossfade = Duration(milliseconds: 600);
  static const Duration immersiveTransition = Duration(milliseconds: 700);
  static const Duration auroraCycleDefault = Duration(seconds: 10);
  static const Duration reducedMotion = Duration(milliseconds: 100);

  static const Curve smoothOut = Curves.easeOutCubic;
  static const Curve smoothInOut = Curves.easeInOutCubic;
}
