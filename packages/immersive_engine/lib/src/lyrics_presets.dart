import 'dart:ui';

import 'package:flutter/material.dart';

import 'lyrics_parser.dart';

enum LyricStylePreset {
  kinetic('Kinetic'),
  cinematic('Cinematic'),
  fluid('Fluid'),
  experimental('Experimental'),
  monochrome('Monochrome');

  const LyricStylePreset(this.label);
  final String label;
}

/// Renders synchronized or fallback lyrics using the selected approved SoundBloom preset.
class SynchronizedLyricsView extends StatelessWidget {
  const SynchronizedLyricsView({
    super.key,
    required this.lyrics,
    required this.position,
    required this.preset,
    this.manualOffset = Duration.zero,
    this.fontSizeScale = 1.0,
    this.alignment = TextAlign.center,
    this.bassEnergy = 0.0,
    this.monochromeInverted = false,
    this.reducedMotion = false,
    this.onSeekToLine,
  });

  final ParsedLyrics lyrics;
  final Duration position;
  final LyricStylePreset preset;
  final Duration manualOffset;
  final double fontSizeScale;
  final TextAlign alignment;
  final double bassEnergy;
  final bool monochromeInverted;
  final bool reducedMotion;
  final ValueChanged<Duration>? onSeekToLine;

  @override
  Widget build(BuildContext context) {
    if (lyrics.lines.isEmpty) {
      return Center(
        child: Text(
          'No Lyrics Available',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      );
    }

    final activeLine = lyrics.activeLineIndexAt(
      position,
      manualOffset: manualOffset,
    );
    final activeWord = lyrics.activeWordIndexAt(
      activeLine,
      position,
      manualOffset: manualOffset,
    );
    final textDir = LyricsParser.textDirectionFor(lyrics);

    return Directionality(
      textDirection: textDir,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
        itemCount: lyrics.lines.length,
        itemBuilder: (context, index) {
          final line = lyrics.lines[index];
          final isActive = index == activeLine;
          final isPast = activeLine >= 0 && index < activeLine;

          return GestureDetector(
            onTap: onSeekToLine != null &&
                    lyrics.precision != LyricSyncPrecision.unsynced
                ? () => onSeekToLine!(line.startTime)
                : null,
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: preset == LyricStylePreset.cinematic ? 18 : 12,
              ),
              child: switch (preset) {
                LyricStylePreset.kinetic => _KineticLine(
                    line: line,
                    isActive: isActive,
                    isPast: isPast,
                    activeWordIndex: isActive ? activeWord : -1,
                    fontSizeScale: fontSizeScale,
                    alignment: alignment,
                    bassEnergy: bassEnergy,
                    reducedMotion: reducedMotion,
                  ),
                LyricStylePreset.cinematic => _CinematicLine(
                    line: line,
                    isActive: isActive,
                    isPast: isPast,
                    fontSizeScale: fontSizeScale,
                    alignment: alignment,
                    reducedMotion: reducedMotion,
                  ),
                LyricStylePreset.fluid => _FluidLine(
                    line: line,
                    isActive: isActive,
                    isPast: isPast,
                    activeWordIndex: isActive ? activeWord : -1,
                    fontSizeScale: fontSizeScale,
                    alignment: alignment,
                    reducedMotion: reducedMotion,
                  ),
                LyricStylePreset.experimental => _ExperimentalLine(
                    index: index,
                    line: line,
                    isActive: isActive,
                    isPast: isPast,
                    activeWordIndex: isActive ? activeWord : -1,
                    fontSizeScale: fontSizeScale,
                    reducedMotion: reducedMotion,
                  ),
                LyricStylePreset.monochrome => _MonochromeLine(
                    line: line,
                    isActive: isActive,
                    activeWordIndex: isActive ? activeWord : -1,
                    fontSizeScale: fontSizeScale,
                    alignment: alignment,
                    inverted: monochromeInverted,
                  ),
              },
            ),
          );
        },
      ),
    );
  }
}

class _KineticLine extends StatelessWidget {
  const _KineticLine({
    required this.line,
    required this.isActive,
    required this.isPast,
    required this.activeWordIndex,
    required this.fontSizeScale,
    required this.alignment,
    required this.bassEnergy,
    required this.reducedMotion,
  });

  final LyricLine line;
  final bool isActive;
  final bool isPast;
  final int activeWordIndex;
  final double fontSizeScale;
  final TextAlign alignment;
  final double bassEnergy;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final baseSize = (isActive ? 34.0 : 22.0) * fontSizeScale;
    final beatBoost = (isActive && !reducedMotion) ? (bassEnergy.clamp(0.0, 1.0) * 0.05) : 0.0;

    if (line.hasWordTimings && isActive) {
      return Wrap(
        alignment: _wrapAlign(alignment),
        spacing: 10,
        runSpacing: 6,
        children: [
          for (int i = 0; i < line.words.length; i++)
            AnimatedScale(
              duration: reducedMotion
                  ? const Duration(milliseconds: 90)
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              scale: i == activeWordIndex ? (1.12 + beatBoost) : (i < activeWordIndex ? 1.0 : 0.94),
              child: Transform.rotate(
                angle: (i == activeWordIndex && !reducedMotion)
                    ? ((i.isEven ? 1 : -1) * 0.025)
                    : 0.0,
                child: Text(
                  line.words[i].text,
                  style: TextStyle(
                    fontSize: baseSize,
                    fontWeight: i <= activeWordIndex ? FontWeight.w800 : FontWeight.w500,
                    color: Colors.white.withValues(
                      alpha: i <= activeWordIndex ? 0.98 : 0.42,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return AnimatedScale(
      duration: reducedMotion
          ? const Duration(milliseconds: 90)
          : const Duration(milliseconds: 280),
      scale: isActive ? (1.03 + beatBoost) : 0.96,
      child: Text(
        line.text,
        textAlign: alignment,
        style: TextStyle(
          fontSize: baseSize,
          fontWeight: isActive ? FontWeight.w800 : FontWeight.w500,
          color: Colors.white.withValues(alpha: isActive ? 0.96 : (isPast ? 0.45 : 0.34)),
        ),
      ),
    );
  }
}

class _CinematicLine extends StatelessWidget {
  const _CinematicLine({
    required this.line,
    required this.isActive,
    required this.isPast,
    required this.fontSizeScale,
    required this.alignment,
    required this.reducedMotion,
  });

  final LyricLine line;
  final bool isActive;
  final bool isPast;
  final double fontSizeScale;
  final TextAlign alignment;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: reducedMotion
          ? const Duration(milliseconds: 100)
          : const Duration(milliseconds: 520),
      opacity: isActive ? 1.0 : (isPast ? 0.30 : 0.45),
      child: Text(
        line.text,
        textAlign: alignment,
        style: TextStyle(
          fontFamily: 'Georgia',
          fontFamilyFallback: const ['Noto Serif', 'Nirmala UI', 'Segoe UI'],
          fontSize: (isActive ? 30.0 : 21.0) * fontSizeScale,
          fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
          letterSpacing: 0.4,
          height: 1.45,
          color: const Color(0xFFF8FAFC),
        ),
      ),
    );
  }
}

class _FluidLine extends StatelessWidget {
  const _FluidLine({
    required this.line,
    required this.isActive,
    required this.isPast,
    required this.activeWordIndex,
    required this.fontSizeScale,
    required this.alignment,
    required this.reducedMotion,
  });

  final LyricLine line;
  final bool isActive;
  final bool isPast;
  final int activeWordIndex;
  final double fontSizeScale;
  final TextAlign alignment;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    Widget textWidget;
    if (line.hasWordTimings && isActive) {
      textWidget = Wrap(
        alignment: _wrapAlign(alignment),
        spacing: 8,
        runSpacing: 6,
        children: [
          for (int i = 0; i < line.words.length; i++)
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 180),
              style: TextStyle(
                fontSize: 30.0 * fontSizeScale,
                fontWeight: i <= activeWordIndex ? FontWeight.w700 : FontWeight.w500,
                color: i <= activeWordIndex
                    ? const Color(0xFFE0F2FE)
                    : Colors.white.withValues(alpha: 0.42),
              ),
              child: Text(line.words[i].text),
            ),
        ],
      );
    } else {
      textWidget = Text(
        line.text,
        textAlign: alignment,
        style: TextStyle(
          fontSize: (isActive ? 30.0 : 22.0) * fontSizeScale,
          fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
          color: Colors.white.withValues(alpha: isActive ? 0.96 : (isPast ? 0.35 : 0.48)),
        ),
      );
    }

    if (!isActive && !reducedMotion) {
      return ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 1.2, sigmaY: 1.2),
        child: textWidget,
      );
    }
    return textWidget;
  }
}

class _ExperimentalLine extends StatelessWidget {
  const _ExperimentalLine({
    required this.index,
    required this.line,
    required this.isActive,
    required this.isPast,
    required this.activeWordIndex,
    required this.fontSizeScale,
    required this.reducedMotion,
  });

  final int index;
  final LyricLine line;
  final bool isActive;
  final bool isPast;
  final int activeWordIndex;
  final double fontSizeScale;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    // Deterministic editorial offset seeded purely by line index so seeking is reproducible
    final alignMode = index % 3;
    final align = switch (alignMode) {
      0 => Alignment.centerLeft,
      1 => Alignment.centerRight,
      _ => Alignment.center,
    };
    final textAlign = switch (alignMode) {
      0 => TextAlign.left,
      1 => TextAlign.right,
      _ => TextAlign.center,
    };

    return Align(
      alignment: align,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: AnimatedSlide(
          duration: reducedMotion
              ? const Duration(milliseconds: 90)
              : const Duration(milliseconds: 300),
          offset: isActive ? Offset.zero : Offset(alignMode == 1 ? 0.04 : -0.04, 0),
          child: Text(
            line.text,
            textAlign: textAlign,
            style: TextStyle(
              fontFamily: index.isEven ? 'Segoe UI' : 'Georgia',
              fontSize: (isActive ? 36.0 : 20.0) * fontSizeScale,
              fontWeight: isActive ? FontWeight.w900 : FontWeight.w400,
              fontStyle: index % 2 == 1 ? FontStyle.italic : FontStyle.normal,
              height: 1.2,
              color: Colors.white.withValues(
                alpha: isActive ? 0.98 : (isPast ? 0.30 : 0.44),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonochromeLine extends StatelessWidget {
  const _MonochromeLine({
    required this.line,
    required this.isActive,
    required this.activeWordIndex,
    required this.fontSizeScale,
    required this.alignment,
    required this.inverted,
  });

  final LyricLine line;
  final bool isActive;
  final int activeWordIndex;
  final double fontSizeScale;
  final TextAlign alignment;
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final fg = inverted ? Colors.black : Colors.white;
    if (line.hasWordTimings && isActive) {
      return Wrap(
        alignment: _wrapAlign(alignment),
        spacing: 10,
        runSpacing: 6,
        children: [
          for (int i = 0; i < line.words.length; i++)
            Text(
              line.words[i].text,
              style: TextStyle(
                fontSize: 32.0 * fontSizeScale,
                fontWeight: i <= activeWordIndex ? FontWeight.w900 : FontWeight.w500,
                color: fg.withValues(alpha: i <= activeWordIndex ? 1.0 : 0.35),
              ),
            ),
        ],
      );
    }
    return Text(
      line.text,
      textAlign: alignment,
      style: TextStyle(
        fontSize: (isActive ? 32.0 : 21.0) * fontSizeScale,
        fontWeight: isActive ? FontWeight.w900 : FontWeight.w500,
        color: fg.withValues(alpha: isActive ? 1.0 : 0.35),
      ),
    );
  }
}

WrapAlignment _wrapAlign(TextAlign align) => switch (align) {
      TextAlign.left || TextAlign.start => WrapAlignment.start,
      TextAlign.right || TextAlign.end => WrapAlignment.end,
      _ => WrapAlignment.center,
    };
