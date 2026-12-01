import 'dart:ui';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

import 'lyrics_parser.dart';

/// Five SoundBloom synchronized lyrics animation styles (plus Static).
enum LyricStylePreset {
  wordFlow('wordFlow', 'Word Flow'),
  inkFill('inkFill', 'Ink Fill'),
  softFocus('SoftFocus', 'Soft Focus'),
  poetry('poetry', 'Poetry'),
  cinematicFocus('cinematicFocus', 'Cinematic Focus'),
  staticLyrics('staticLyrics', 'Static');

  const LyricStylePreset(this.id, this.label);
  final String id;
  final String label;

  /// Safe migration mapping for legacy presets (`Kinetic`, `Cinematic`, `Fluid`, etc.).
  static LyricStylePreset fromSerialized(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'wordflow' || 'word_flow' || 'l1' || 'kinetic' || 'fluid' =>
        LyricStylePreset.wordFlow,
      'inkfill' || 'ink_fill' || 'l3' || 'experimental' =>
        LyricStylePreset.inkFill,
      'softfocus' || 'soft_focus' || 'l4' || 'monochrome' =>
        LyricStylePreset.softFocus,
      'poetry' || 'l6' => LyricStylePreset.poetry,
      'cinematicfocus' || 'cinematic_focus' || 'l2' || 'cinematic' =>
        LyricStylePreset.cinematicFocus,
      'static' || 'staticlyrics' || 'static_lyrics' || 'off' =>
        LyricStylePreset.staticLyrics,
      _ => LyricStylePreset.wordFlow,
    };
  }
}

/// Renders synchronized, line-synced, or plain-text lyrics with smooth auto-scrolling
/// driven strictly by the authoritative playback position.
class SynchronizedLyricsView extends StatefulWidget {
  const SynchronizedLyricsView({
    super.key,
    required this.lyrics,
    required this.position,
    required this.preset,
    this.manualOffset = Duration.zero,
    this.fontSizeScale = 1.0,
    this.lineSpacing = 14.0,
    this.alignment = TextAlign.center,
    this.highlightColorHex,
    this.animationIntensity = 1.0,
    this.softFocusBlur = true,
    this.softFocusOpacity = 0.34,
    this.poetrySerif = true,
    this.reducedMotion = false,
    this.onSeekToLine,
    this.emptyTitle = 'No lyrics available',
    this.emptyActions,
  });

  final ParsedLyrics lyrics;
  final Duration position;
  final LyricStylePreset preset;
  final Duration manualOffset;
  final double fontSizeScale;
  final double lineSpacing;
  final TextAlign alignment;
  final int? highlightColorHex;
  final double animationIntensity;
  final bool softFocusBlur;
  final double softFocusOpacity;
  final bool poetrySerif;
  final bool reducedMotion;
  final ValueChanged<Duration>? onSeekToLine;
  final String emptyTitle;
  final Widget? emptyActions;

  @override
  State<SynchronizedLyricsView> createState() => _SynchronizedLyricsViewState();
}

class _SynchronizedLyricsViewState extends State<SynchronizedLyricsView> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _lineKeys = <int, GlobalKey>{};
  int _lastScrolledLine = -1;

  @override
  void didUpdateWidget(covariant SynchronizedLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final active = widget.lyrics.activeLineIndexAt(
      widget.position,
      manualOffset: widget.manualOffset,
    );
    if (active >= 0 && active != _lastScrolledLine) {
      _lastScrolledLine = active;
      _scrollToActiveLine(active);
    }
    if (oldWidget.lyrics != widget.lyrics) {
      _lineKeys.clear();
      _lastScrolledLine = -1;
    }
  }

  void _scrollToActiveLine(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _lineKeys[index]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.38,
        duration: widget.reducedMotion || widget.preset == LyricStylePreset.staticLyrics
            ? Duration.zero
            : const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>() ??
        SoundBloomGlassTokens.softLight();

    if (widget.lyrics.lines.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.emptyTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: tokens.secondaryText,
                ),
              ),
              if (widget.emptyActions != null) ...[
                const SizedBox(height: 16),
                widget.emptyActions!,
              ],
            ],
          ),
        ),
      );
    }

    final activeLine = widget.lyrics.activeLineIndexAt(
      widget.position,
      manualOffset: widget.manualOffset,
    );
    final activeWord = widget.lyrics.activeWordIndexAt(
      activeLine,
      widget.position,
      manualOffset: widget.manualOffset,
    );
    final effectivePos =
        widget.position + widget.lyrics.offset + widget.manualOffset;
    final textDir = LyricsParser.textDirectionFor(widget.lyrics);
    final highlightColor = widget.highlightColorHex != null
        ? ensureAccessibleContrast(
            Color(widget.highlightColorHex!),
            tokens.mainBackground,
            minRatio: 3.2,
          )
        : tokens.primaryText;

    // L2 — Cinematic Focus uses a focused hero stage around the current line
    if (widget.preset == LyricStylePreset.cinematicFocus &&
        widget.lyrics.precision != LyricSyncPrecision.unsynced &&
        activeLine >= 0) {
      return Directionality(
        textDirection: textDir,
        child: _CinematicFocusStage(
          lyrics: widget.lyrics,
          activeLine: activeLine,
          fontSizeScale: widget.fontSizeScale,
          alignment: widget.alignment,
          highlightColor: highlightColor,
          secondaryColor: tokens.secondaryText,
          reducedMotion: widget.reducedMotion,
          onSeekToLine: widget.onSeekToLine,
        ),
      );
    }

    final baseSpacing = widget.preset == LyricStylePreset.poetry
        ? (widget.lineSpacing + 6).clamp(10.0, 28.0)
        : widget.lineSpacing.clamp(6.0, 24.0);

    return Directionality(
      textDirection: textDir,
      child: ListView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        itemCount: widget.lyrics.lines.length,
        itemBuilder: (context, index) {
          final key = _lineKeys.putIfAbsent(index, () => GlobalKey());
          final line = widget.lyrics.lines[index];
          final isUnsynced =
              widget.lyrics.precision == LyricSyncPrecision.unsynced;
          final isActive = !isUnsynced && index == activeLine;
          final isPast = !isUnsynced && activeLine >= 0 && index < activeLine;
          final nextLineStart = index + 1 < widget.lyrics.lines.length
              ? widget.lyrics.lines[index + 1].startTime
              : null;

          return KeyedSubtree(
            key: key,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onSeekToLine != null && !isUnsynced
                  ? () => widget.onSeekToLine!(line.startTime)
                  : null,
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: baseSpacing * 0.5),
                child: switch (widget.preset) {
                  LyricStylePreset.wordFlow => _WordFlowLine(
                      line: line,
                      isActive: isActive,
                      isPast: isPast,
                      isUnsynced: isUnsynced,
                      activeWordIndex: isActive ? activeWord : -1,
                      fontSizeScale: widget.fontSizeScale,
                      alignment: widget.alignment,
                      highlightColor: highlightColor,
                      mutedColor: tokens.secondaryText,
                      intensity: widget.animationIntensity,
                      reducedMotion: widget.reducedMotion,
                    ),
                  LyricStylePreset.inkFill => _InkFillLine(
                      line: line,
                      nextLineStart: nextLineStart,
                      effectivePosition: effectivePos,
                      isActive: isActive,
                      isPast: isPast,
                      isUnsynced: isUnsynced,
                      activeWordIndex: isActive ? activeWord : -1,
                      fontSizeScale: widget.fontSizeScale,
                      alignment: widget.alignment,
                      fillColor: highlightColor,
                      accentColor: tokens.accentColor,
                      mutedColor: tokens.secondaryText,
                      reducedMotion: widget.reducedMotion,
                    ),
                  LyricStylePreset.softFocus => _SoftFocusLine(
                      line: line,
                      isActive: isActive,
                      isUnsynced: isUnsynced,
                      distance: activeLine >= 0 ? (index - activeLine).abs() : 0,
                      fontSizeScale: widget.fontSizeScale,
                      alignment: widget.alignment,
                      activeColor: highlightColor,
                      mutedColor: tokens.secondaryText,
                      softFocusBlur: widget.softFocusBlur,
                      softFocusOpacity: widget.softFocusOpacity,
                      reducedMotion: widget.reducedMotion,
                    ),
                  LyricStylePreset.poetry => _PoetryLine(
                      line: line,
                      isActive: isActive,
                      isPast: isPast,
                      isUnsynced: isUnsynced,
                      fontSizeScale: widget.fontSizeScale,
                      alignment: widget.alignment,
                      activeColor: highlightColor,
                      mutedColor: tokens.secondaryText,
                      useSerif: widget.poetrySerif,
                      reducedMotion: widget.reducedMotion,
                    ),
                  LyricStylePreset.cinematicFocus ||
                  LyricStylePreset.staticLyrics =>
                    _StaticLine(
                      line: line,
                      isActive: isActive,
                      isUnsynced: isUnsynced,
                      fontSizeScale: widget.fontSizeScale,
                      alignment: widget.alignment,
                      activeColor: highlightColor,
                      mutedColor: tokens.secondaryText,
                    ),
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WordFlowLine extends StatelessWidget {
  const _WordFlowLine({
    required this.line,
    required this.isActive,
    required this.isPast,
    required this.isUnsynced,
    required this.activeWordIndex,
    required this.fontSizeScale,
    required this.alignment,
    required this.highlightColor,
    required this.mutedColor,
    required this.intensity,
    required this.reducedMotion,
  });

  final LyricLine line;
  final bool isActive;
  final bool isPast;
  final bool isUnsynced;
  final int activeWordIndex;
  final double fontSizeScale;
  final TextAlign alignment;
  final Color highlightColor;
  final Color mutedColor;
  final double intensity;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final baseSize = 20.0 * fontSizeScale;
    final alignWrap = switch (alignment) {
      TextAlign.left || TextAlign.start => WrapAlignment.start,
      TextAlign.right || TextAlign.end => WrapAlignment.end,
      _ => WrapAlignment.center,
    };

    if (isActive && line.hasWordTimings) {
      return AnimatedContainer(
        duration: reducedMotion ? Duration.zero : const Duration(milliseconds: 220),
        transform: Matrix4.translationValues(
          0,
          reducedMotion ? 0 : -2.0 * intensity,
          0,
        ),
        child: Wrap(
          alignment: alignWrap,
          spacing: 7,
          runSpacing: 5,
          children: [
            for (int i = 0; i < line.words.length; i++)
              AnimatedDefaultTextStyle(
                duration: reducedMotion ? Duration.zero : const Duration(milliseconds: 160),
                style: TextStyle(
                  fontSize: baseSize *
                      (i == activeWordIndex ? (1.0 + 0.1 * intensity) : 1.0),
                  fontWeight:
                      i <= activeWordIndex ? FontWeight.w700 : FontWeight.w500,
                  color: i <= activeWordIndex
                      ? highlightColor
                      : mutedColor.withValues(alpha: 0.65),
                  height: 1.32,
                ),
                child: Text(line.words[i].text),
              ),
          ],
        ),
      );
    }

    return AnimatedDefaultTextStyle(
      duration: reducedMotion ? Duration.zero : const Duration(milliseconds: 240),
      style: TextStyle(
        fontSize: isActive ? baseSize * (1.0 + 0.08 * intensity) : baseSize * 0.92,
        fontWeight: isActive || isUnsynced ? FontWeight.w700 : FontWeight.w500,
        color: isUnsynced
            ? highlightColor.withValues(alpha: 0.9)
            : (isActive
                ? highlightColor
                : mutedColor.withValues(alpha: isPast ? 0.55 : 0.48)),
        height: 1.35,
      ),
      child: Text(line.text, textAlign: alignment),
    );
  }
}

class _InkFillLine extends StatelessWidget {
  const _InkFillLine({
    required this.line,
    required this.nextLineStart,
    required this.effectivePosition,
    required this.isActive,
    required this.isPast,
    required this.isUnsynced,
    required this.activeWordIndex,
    required this.fontSizeScale,
    required this.alignment,
    required this.fillColor,
    required this.accentColor,
    required this.mutedColor,
    required this.reducedMotion,
  });

  final LyricLine line;
  final Duration? nextLineStart;
  final Duration effectivePosition;
  final bool isActive;
  final bool isPast;
  final bool isUnsynced;
  final int activeWordIndex;
  final double fontSizeScale;
  final TextAlign alignment;
  final Color fillColor;
  final Color accentColor;
  final Color mutedColor;
  final bool reducedMotion;

  double _fractionForWord(int i) {
    if (i < activeWordIndex) return 1.0;
    if (i > activeWordIndex) return 0.0;
    final word = line.words[i];
    final nextWordStart = i + 1 < line.words.length
        ? line.words[i + 1].startTime
        : (line.endTime ?? nextLineStart);
    final endMs = (word.endTime ?? nextWordStart ?? (word.startTime + const Duration(milliseconds: 450)))
        .inMilliseconds;
    final startMs = word.startTime.inMilliseconds;
    final span = (endMs - startMs).clamp(80, 8000);
    return ((effectivePosition.inMilliseconds - startMs) / span).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = 20.0 * fontSizeScale;
    final alignWrap = switch (alignment) {
      TextAlign.left || TextAlign.start => WrapAlignment.start,
      TextAlign.right || TextAlign.end => WrapAlignment.end,
      _ => WrapAlignment.center,
    };

    if (isActive && line.hasWordTimings && !reducedMotion) {
      return Wrap(
        alignment: alignWrap,
        spacing: 7,
        runSpacing: 5,
        children: [
          for (int i = 0; i < line.words.length; i++)
            _InkWordChip(
              text: line.words[i].text,
              progress: _fractionForWord(i),
              fontSize: fontSize * 1.06,
              fillColor: fillColor,
              accentColor: accentColor,
              baseColor: mutedColor.withValues(alpha: 0.45),
            ),
        ],
      );
    }

    if (isActive && !line.hasWordTimings && !reducedMotion) {
      // Accurate line-level timing fill without inventing word timings
      final startMs = line.startTime.inMilliseconds;
      final endMs = (line.endTime ?? nextLineStart ?? (line.startTime + const Duration(seconds: 4)))
          .inMilliseconds;
      final span = (endMs - startMs).clamp(300, 15000);
      final lineProgress =
          ((effectivePosition.inMilliseconds - startMs) / span).clamp(0.0, 1.0);
      return _InkWordChip(
        text: line.text,
        progress: lineProgress,
        fontSize: fontSize * 1.06,
        fillColor: fillColor,
        accentColor: accentColor,
        baseColor: mutedColor.withValues(alpha: 0.45),
        textAlign: alignment,
      );
    }

    return Text(
      line.text,
      textAlign: alignment,
      style: TextStyle(
        fontSize: fontSize * 0.94,
        fontWeight: isActive || isUnsynced ? FontWeight.w700 : FontWeight.w500,
        color: isUnsynced
            ? fillColor.withValues(alpha: 0.9)
            : (isActive
                ? fillColor
                : mutedColor.withValues(alpha: isPast ? 0.56 : 0.46)),
        height: 1.35,
      ),
    );
  }
}

class _InkWordChip extends StatelessWidget {
  const _InkWordChip({
    required this.text,
    required this.progress,
    required this.fontSize,
    required this.fillColor,
    required this.accentColor,
    required this.baseColor,
    this.textAlign,
  });

  final String text;
  final double progress;
  final double fontSize;
  final Color fillColor;
  final Color accentColor;
  final Color baseColor;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) {
        return LinearGradient(
          colors: [
            fillColor,
            Color.lerp(fillColor, accentColor, 0.35)!,
            baseColor,
          ],
          stops: [
            (p - 0.08).clamp(0.0, 1.0),
            p.clamp(0.0, 1.0),
            (p + 0.02).clamp(0.0, 1.0),
          ],
        ).createShader(bounds);
      },
      child: Text(
        text,
        textAlign: textAlign,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          height: 1.32,
        ),
      ),
    );
  }
}

class _SoftFocusLine extends StatelessWidget {
  const _SoftFocusLine({
    required this.line,
    required this.isActive,
    required this.isUnsynced,
    required this.distance,
    required this.fontSizeScale,
    required this.alignment,
    required this.activeColor,
    required this.mutedColor,
    required this.softFocusBlur,
    required this.softFocusOpacity,
    required this.reducedMotion,
  });

  final LyricLine line;
  final bool isActive;
  final bool isUnsynced;
  final int distance;
  final double fontSizeScale;
  final TextAlign alignment;
  final Color activeColor;
  final Color mutedColor;
  final bool softFocusBlur;
  final double softFocusOpacity;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    final blurSigma = (isActive || isUnsynced || !softFocusBlur)
        ? 0.0
        : (distance >= 2 ? 2.2 : 1.1);
    final opacity = isActive || isUnsynced
        ? 1.0
        : softFocusOpacity.clamp(0.22, 0.72);

    Widget text = AnimatedOpacity(
      duration: reducedMotion ? Duration.zero : const Duration(milliseconds: 260),
      opacity: opacity,
      child: Text(
        line.text,
        textAlign: alignment,
        style: TextStyle(
          fontSize: (isActive ? 22.0 : 18.0) * fontSizeScale,
          fontWeight: isActive || isUnsynced ? FontWeight.w700 : FontWeight.w500,
          color: isActive || isUnsynced ? activeColor : mutedColor,
          height: 1.38,
        ),
      ),
    );

    if (blurSigma > 0.1) {
      text = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: text,
      );
    }
    return text;
  }
}

class _PoetryLine extends StatelessWidget {
  const _PoetryLine({
    required this.line,
    required this.isActive,
    required this.isPast,
    required this.isUnsynced,
    required this.fontSizeScale,
    required this.alignment,
    required this.activeColor,
    required this.mutedColor,
    required this.useSerif,
    required this.reducedMotion,
  });

  final LyricLine line;
  final bool isActive;
  final bool isPast;
  final bool isUnsynced;
  final double fontSizeScale;
  final TextAlign alignment;
  final Color activeColor;
  final Color mutedColor;
  final bool useSerif;
  final bool reducedMotion;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: reducedMotion ? Duration.zero : const Duration(milliseconds: 350),
      opacity: isActive || isUnsynced ? 1.0 : (isPast ? 0.52 : 0.45),
      child: Text(
        line.text,
        textAlign: alignment,
        style: TextStyle(
          fontFamily: useSerif ? 'Georgia' : null,
          fontSize: (isActive ? 21.0 : 18.5) * fontSizeScale,
          fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
          letterSpacing: 0.25,
          height: 1.55,
          color: isActive || isUnsynced ? activeColor : mutedColor,
        ),
      ),
    );
  }
}

class _CinematicFocusStage extends StatelessWidget {
  const _CinematicFocusStage({
    required this.lyrics,
    required this.activeLine,
    required this.fontSizeScale,
    required this.alignment,
    required this.highlightColor,
    required this.secondaryColor,
    required this.reducedMotion,
    this.onSeekToLine,
  });

  final ParsedLyrics lyrics;
  final int activeLine;
  final double fontSizeScale;
  final TextAlign alignment;
  final Color highlightColor;
  final Color secondaryColor;
  final bool reducedMotion;
  final ValueChanged<Duration>? onSeekToLine;

  @override
  Widget build(BuildContext context) {
    final prevLine = activeLine > 0 ? lyrics.lines[activeLine - 1] : null;
    final currLine = lyrics.lines[activeLine];
    final nextLine =
        activeLine + 1 < lyrics.lines.length ? lyrics.lines[activeLine + 1] : null;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (prevLine != null)
              GestureDetector(
                onTap: onSeekToLine == null ? null : () => onSeekToLine!(prevLine.startTime),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Text(
                    prevLine.text,
                    textAlign: alignment,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17 * fontSizeScale,
                      color: secondaryColor.withValues(alpha: 0.55),
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            AnimatedSwitcher(
              duration: reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 360),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.08),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: Text(
                currLine.text,
                key: ValueKey<int>(activeLine),
                textAlign: alignment,
                style: TextStyle(
                  fontSize: 28 * fontSizeScale,
                  fontWeight: FontWeight.w700,
                  height: 1.28,
                  letterSpacing: -0.3,
                  color: highlightColor,
                ),
              ),
            ),
            if (nextLine != null)
              GestureDetector(
                onTap: onSeekToLine == null ? null : () => onSeekToLine!(nextLine.startTime),
                child: Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    nextLine.text,
                    textAlign: alignment,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17 * fontSizeScale,
                      color: secondaryColor.withValues(alpha: 0.6),
                      height: 1.35,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StaticLine extends StatelessWidget {
  const _StaticLine({
    required this.line,
    required this.isActive,
    required this.isUnsynced,
    required this.fontSizeScale,
    required this.alignment,
    required this.activeColor,
    required this.mutedColor,
  });

  final LyricLine line;
  final bool isActive;
  final bool isUnsynced;
  final double fontSizeScale;
  final TextAlign alignment;
  final Color activeColor;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    return Text(
      line.text,
      textAlign: alignment,
      style: TextStyle(
        fontSize: (isActive ? 20.5 : 18.0) * fontSizeScale,
        fontWeight: isActive || isUnsynced ? FontWeight.w700 : FontWeight.w400,
        color: isActive || isUnsynced ? activeColor : mutedColor.withValues(alpha: 0.6),
        height: 1.4,
      ),
    );
  }
}
