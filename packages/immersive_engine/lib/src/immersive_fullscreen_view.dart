import 'dart:async';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

import 'audio_analyzer.dart';
import 'aurora_lighting.dart';
import 'lyrics_parser.dart';
import 'lyrics_presets.dart';
import 'visualizers.dart';

enum FullscreenLayout {
  lyricsOnly('Lyrics Only'),
  artworkAndLyrics('Artwork & Lyrics'),
  dynamicArtwork('Dynamic Artwork'),
  audioVisualizer('Audio Visualizer'),
  minimalNowPlaying('Minimal Now Playing'),
  cinematicFullscreen('Cinematic Fullscreen'),
  secondMonitor('Second-Monitor Lyrics');

  const FullscreenLayout(this.label);
  final String label;
}

/// Borderless immersive fullscreen experience combining Aurora lighting,
/// synchronized animated lyrics, visualizers, and auto-hiding controls.
class ImmersiveFullscreenView extends StatefulWidget {
  const ImmersiveFullscreenView({
    super.key,
    required this.track,
    required this.position,
    required this.isPlaying,
    required this.lyrics,
    required this.auroraSettings,
    required this.lyricPreset,
    required this.visualizerStyle,
    required this.layout,
    required this.analysis,
    required this.onTogglePlayPause,
    required this.onNext,
    required this.onPrevious,
    required this.onExitFullscreen,
    required this.onSelectPreset,
    required this.onSelectLayout,
    required this.onSelectVisualizer,
    this.palette = const [
      Color(0xFF38BDF8),
      Color(0xFF6366F1),
      Color(0xFFA855F7),
    ],
    this.reducedMotion = false,
    this.suspendVisuals = false,
  });

  final Track? track;
  final Duration position;
  final bool isPlaying;
  final ParsedLyrics lyrics;
  final AuroraSettings auroraSettings;
  final LyricStylePreset lyricPreset;
  final VisualizerStyle visualizerStyle;
  final FullscreenLayout layout;
  final AudioAnalysisFrame analysis;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onExitFullscreen;
  final ValueChanged<LyricStylePreset> onSelectPreset;
  final ValueChanged<FullscreenLayout> onSelectLayout;
  final ValueChanged<VisualizerStyle> onSelectVisualizer;
  final List<Color> palette;
  final bool reducedMotion;
  final bool suspendVisuals;

  @override
  State<ImmersiveFullscreenView> createState() =>
      _ImmersiveFullscreenViewState();
}

class _ImmersiveFullscreenViewState extends State<ImmersiveFullscreenView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _auroraController;
  bool _controlsVisible = true;
  Timer? _hideTimer;

  bool get _shouldAnimate =>
      !widget.suspendVisuals &&
      !widget.reducedMotion &&
      !widget.auroraSettings.staticLighting;

  @override
  void initState() {
    super.initState();
    _auroraController = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: (widget.auroraSettings.speedSeconds * 1000).round().clamp(3000, 30000),
      ),
    );
    if (_shouldAnimate) {
      _auroraController.repeat();
    }
    _scheduleAutoHide();
  }

  @override
  void didUpdateWidget(covariant ImmersiveFullscreenView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldAnimate) {
      if (!_auroraController.isAnimating) {
        _auroraController.repeat();
      }
    } else if (_auroraController.isAnimating) {
      _auroraController.stop();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _auroraController.dispose();
    super.dispose();
  }

  void _scheduleAutoHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _controlsVisible) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  void _revealControls() {
    if (!_controlsVisible) {
      setState(() => _controlsVisible = true);
    }
    _scheduleAutoHide();
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final artPath = track?.artworkUri;
    final hasArt = artPath != null && File(artPath).existsSync();
    final isMono = widget.lyricPreset == LyricStylePreset.monochrome;

    return MouseRegion(
      onHover: (_) => _revealControls(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _revealControls,
        child: Scaffold(
          backgroundColor: isMono ? Colors.black : const Color(0xFF060912),
          body: Stack(
            children: [
              if (hasArt &&
                  !isMono &&
                  widget.layout != FullscreenLayout.secondMonitor)
                Positioned.fill(
                  child: Opacity(
                    opacity: widget.layout == FullscreenLayout.dynamicArtwork
                        ? 0.42
                        : 0.24,
                    child: Image.file(File(artPath), fit: BoxFit.cover),
                  ),
                ),

              // Aurora Ambient Lighting (suspended when minimized/hidden or in Monochrome mode)
              if (!isMono && !widget.suspendVisuals)
                AnimatedBuilder(
                  animation: _auroraController,
                  builder: (context, _) {
                    return AuroraAmbientOverlay(
                      settings: widget.auroraSettings,
                      palette: widget.palette,
                      phase: _auroraController.value,
                      bassEnergy: widget.analysis.bassEnergy,
                      beatPulse: widget.analysis.beatPulse,
                    );
                  },
                ),

              // Main Layout Body
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 92),
                  child: _buildBody(hasArt ? artPath : null),
                ),
              ),

              // Auto-hiding Floating Pill Controls
              Positioned(
                left: 0,
                right: 0,
                bottom: 24,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: _controlsVisible ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: !_controlsVisible,
                    child: Center(
                      child: LiquidGlassSurface(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 8),
                        cornerRadius: 999,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Previous',
                              onPressed: widget.onPrevious,
                              icon: const TechnicalIcon(
                                  TechnicalIconName.prev, size: 18),
                            ),
                            IconButton(
                              tooltip: widget.isPlaying ? 'Pause' : 'Play',
                              onPressed: widget.onTogglePlayPause,
                              icon: AnimatedPlayPauseIcon(
                                  isPlaying: widget.isPlaying, size: 20),
                            ),
                            IconButton(
                              tooltip: 'Next',
                              onPressed: widget.onNext,
                              icon: const TechnicalIcon(
                                  TechnicalIconName.next, size: 18),
                            ),
                            const SizedBox(width: 8),
                            PopupMenuButton<LyricStylePreset>(
                              tooltip: 'Lyric Style',
                              icon: const TechnicalIcon(
                                  TechnicalIconName.lyrics, size: 18),
                              onSelected: widget.onSelectPreset,
                              itemBuilder: (_) => [
                                for (final p in LyricStylePreset.values)
                                  CheckedPopupMenuItem(
                                    value: p,
                                    checked: p == widget.lyricPreset,
                                    child: Text(p.label),
                                  ),
                              ],
                            ),
                            PopupMenuButton<VisualizerStyle>(
                              tooltip: 'Visualizer',
                              icon: const TechnicalIcon(
                                  TechnicalIconName.aurora, size: 18),
                              onSelected: widget.onSelectVisualizer,
                              itemBuilder: (_) => [
                                for (final v in VisualizerStyle.values)
                                  CheckedPopupMenuItem(
                                    value: v,
                                    checked: v == widget.visualizerStyle,
                                    child: Text(v.label),
                                  ),
                              ],
                            ),
                            PopupMenuButton<FullscreenLayout>(
                              tooltip: 'Fullscreen Layout',
                              icon: const TechnicalIcon(
                                  TechnicalIconName.more, size: 18),
                              onSelected: widget.onSelectLayout,
                              itemBuilder: (_) => [
                                for (final l in FullscreenLayout.values)
                                  CheckedPopupMenuItem(
                                    value: l,
                                    checked: l == widget.layout,
                                    child: Text(l.label),
                                  ),
                              ],
                            ),
                            IconButton(
                              tooltip: 'Exit Fullscreen (Esc)',
                              onPressed: widget.onExitFullscreen,
                              icon: const TechnicalIcon(
                                  TechnicalIconName.fullscreenExit, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(String? artPath) {
    final track = widget.track;
    final artWidget = artPath != null
        ? ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Image.file(File(artPath), fit: BoxFit.cover),
          )
        : const SoundBloomBrandMark(size: 160);

    final lyricsWidget = SynchronizedLyricsView(
      lyrics: widget.lyrics,
      position: widget.position,
      preset: widget.lyricPreset,
      bassEnergy: widget.suspendVisuals ? 0.0 : widget.analysis.bassEnergy,
      reducedMotion: widget.reducedMotion || widget.suspendVisuals,
    );

    return switch (widget.layout) {
      FullscreenLayout.lyricsOnly ||
      FullscreenLayout.secondMonitor =>
        lyricsWidget,
      FullscreenLayout.audioVisualizer => widget.suspendVisuals
          ? const SizedBox.shrink()
          : Column(
          children: [
            if (!widget.analysis.isLivePcmAvailable)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Visualizer awaiting live PCM stream',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Expanded(
              child: AnimatedBuilder(
                animation: _auroraController,
                builder: (context, _) => SoundBloomVisualizer(
                  style: widget.visualizerStyle,
                  analysis: widget.analysis,
                  phase: _auroraController.value,
                  artwork: artWidget,
                ),
              ),
            ),
          ],
        ),
      FullscreenLayout.minimalNowPlaying ||
      FullscreenLayout.dynamicArtwork =>
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 280, height: 280, child: artWidget),
              const SizedBox(height: 22),
              Text(
                track?.title ?? 'SoundBloom',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 6),
              Text(
                track != null
                    ? '${track.artist} — ${track.album}'
                    : 'Music in its purest form',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      FullscreenLayout.artworkAndLyrics ||
      FullscreenLayout.cinematicFullscreen =>
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 680) {
              return Column(
                children: [
                  Row(
                    children: [
                      SizedBox(width: 88, height: 88, child: artWidget),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track?.title ?? 'SoundBloom',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${track?.artist ?? 'Purest Form'} • ${widget.lyricPreset.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(child: lyricsWidget),
                ],
              );
            }
            return Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(width: 280, height: 280, child: artWidget),
                        const SizedBox(height: 18),
                        Text(
                          track?.title ?? 'SoundBloom',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          track?.artist ?? 'Purest Form',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(flex: 6, child: lyricsWidget),
              ],
            );
          },
        ),
    };
  }
}
