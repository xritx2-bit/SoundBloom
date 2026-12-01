import 'dart:async';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

import 'audio_analyzer.dart';
import 'lyrics_parser.dart';
import 'lyrics_presets.dart';
import 'visual_effects.dart';

/// Fullscreen / Now Playing stage supporting both P1 (Immersive Artwork)
/// and P2 (Lyrics Focus), all 4 SoundBloom themes, 5 music-reactive effects,
/// 3 artwork effects, and 5 lyrics animation styles. Zero Aurora lighting.
class ImmersiveFullscreenView extends StatefulWidget {
  const ImmersiveFullscreenView({
    super.key,
    required this.track,
    required this.position,
    required this.isPlaying,
    required this.lyrics,
    required this.layout,
    required this.lyricPreset,
    required this.visualEffectConfig,
    required this.artworkEffectConfig,
    required this.analysis,
    required this.onTogglePlayPause,
    required this.onNext,
    required this.onPrevious,
    required this.onExitFullscreen,
    required this.onSelectPreset,
    required this.onSelectLayout,
    required this.onSelectEffect,
    this.duration = Duration.zero,
    this.isLiked = false,
    this.shuffleEnabled = false,
    this.repeatLabel,
    this.artworkPalette,
    this.lyricFontScale = 1.0,
    this.lyricLineSpacing = 14.0,
    this.lyricAlignment = TextAlign.center,
    this.lyricHighlightHex,
    this.lyricSoftFocusBlur = true,
    this.lyricManualOffset = Duration.zero,
    this.lyricsLoading = false,
    this.reducedMotion = false,
    this.lowPowerMode = false,
    this.suspendVisuals = false,
    this.onSeek,
    this.onToggleLike,
    this.onToggleShuffle,
    this.onCycleRepeat,
    this.onOpenQueue,
    this.onAddLocalLyrics,
    this.onFindOnlineLyrics,
    this.onRetryOnlineLyrics,
    this.onEditLocalLyrics,
    this.onReplaceLocalLyrics,
    this.onRemoveLocalLyrics,
    this.onAdjustLyricsTiming,
  });

  final Track? track;
  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final ParsedLyrics lyrics;
  final NowPlayingLayout layout;
  final LyricStylePreset lyricPreset;
  final VisualEffectConfig visualEffectConfig;
  final ArtworkEffectConfig artworkEffectConfig;
  final AudioAnalysisFrame analysis;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onExitFullscreen;
  final ValueChanged<LyricStylePreset> onSelectPreset;
  final ValueChanged<NowPlayingLayout> onSelectLayout;
  final ValueChanged<MusicReactiveEffect> onSelectEffect;
  final bool isLiked;
  final bool shuffleEnabled;
  final String? repeatLabel;
  final ArtworkPalette? artworkPalette;
  final double lyricFontScale;
  final double lyricLineSpacing;
  final TextAlign lyricAlignment;
  final int? lyricHighlightHex;
  final bool lyricSoftFocusBlur;
  final Duration lyricManualOffset;
  final bool lyricsLoading;
  final bool reducedMotion;
  final bool lowPowerMode;
  final bool suspendVisuals;
  final ValueChanged<Duration>? onSeek;
  final VoidCallback? onToggleLike;
  final VoidCallback? onToggleShuffle;
  final VoidCallback? onCycleRepeat;
  final VoidCallback? onOpenQueue;
  final VoidCallback? onAddLocalLyrics;
  final VoidCallback? onFindOnlineLyrics;
  final VoidCallback? onRetryOnlineLyrics;
  final VoidCallback? onEditLocalLyrics;
  final VoidCallback? onReplaceLocalLyrics;
  final VoidCallback? onRemoveLocalLyrics;
  final VoidCallback? onAdjustLyricsTiming;

  @override
  State<ImmersiveFullscreenView> createState() =>
      _ImmersiveFullscreenViewState();
}

class _ImmersiveFullscreenViewState extends State<ImmersiveFullscreenView> {
  bool _controlsVisible = true;
  Timer? _hideTimer;
  ArtworkPalette? _resolvedPalette;
  String? _paletteArtPath;

  @override
  void initState() {
    super.initState();
    _scheduleHide();
    _maybeExtractPalette();
  }

  @override
  void didUpdateWidget(covariant ImmersiveFullscreenView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.track?.artworkUri != oldWidget.track?.artworkUri) {
      _maybeExtractPalette();
    }
  }

  Future<void> _maybeExtractPalette() async {
    final path = widget.track?.artworkUri;
    if (path == _paletteArtPath) return;
    _paletteArtPath = path;
    if (path == null || path.isEmpty || path.startsWith('http')) {
      if (mounted) setState(() => _resolvedPalette = null);
      return;
    }
    final extracted = await ArtworkColorExtractor.extractFromPath(path);
    if (mounted && _paletteArtPath == path) {
      setState(() => _resolvedPalette = extracted);
    }
  }

  void _revealControls() {
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _scheduleHide();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && widget.isPlaying) {
        setState(() => _controlsVisible = false);
      }
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  bool get _isLocalTrack =>
      widget.track != null &&
      (widget.track!.providerId == 'local' ||
          !(widget.track!.sourceUri ?? '').startsWith('http'));

  Widget _buildArtworkImage(String? artPath, double size) {
    if (artPath != null && artPath.isNotEmpty) {
      if (artPath.startsWith('http')) {
        return Image.network(
          artPath,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _artworkFallback(size),
        );
      }
      if (File(artPath).existsSync()) {
        return Image.file(
          File(artPath),
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _artworkFallback(size),
        );
      }
    }
    return _artworkFallback(size);
  }

  Widget _artworkFallback(double size) {
    final tokens = Theme.of(context).extension<SoundBloomGlassTokens>() ??
        SoundBloomGlassTokens.softLight();
    return Container(
      width: size,
      height: size,
      color: tokens.secondaryBackground,
      child: Center(
        child: SoundBloomBrandMark(size: (size * 0.36).clamp(32.0, 96.0)),
      ),
    );
  }

  Widget _buildLyricsWidget() {
    final track = widget.track;
    if (widget.lyricsLoading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    final isOnline = track != null && !_isLocalTrack;
    final emptyMsg = isOnline
        ? 'Lyrics unavailable for this song.'
        : 'No lyrics available';

    Widget? emptyActions;
    if (track != null) {
      if (isOnline && widget.onRetryOnlineLyrics != null) {
        emptyActions = OutlinedButton.icon(
          onPressed: widget.onRetryOnlineLyrics,
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('Retry'),
        );
      } else if (!isOnline) {
        emptyActions = Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            if (widget.onAddLocalLyrics != null)
              FilledButton.tonal(
                onPressed: widget.onAddLocalLyrics,
                child: const Text('Add Lyrics'),
              ),
            if (widget.onFindOnlineLyrics != null)
              OutlinedButton(
                onPressed: widget.onFindOnlineLyrics,
                child: const Text('Find Lyrics Online'),
              ),
          ],
        );
      }
    }

    return SynchronizedLyricsView(
      lyrics: widget.lyrics,
      position: widget.position,
      preset: widget.lyricPreset,
      manualOffset: widget.lyricManualOffset,
      fontSizeScale: widget.lyricFontScale,
      lineSpacing: widget.lyricLineSpacing,
      alignment: widget.lyricAlignment,
      highlightColorHex: widget.lyricHighlightHex,
      softFocusBlur: widget.lyricSoftFocusBlur,
      reducedMotion: widget.reducedMotion,
      onSeekToLine: widget.onSeek,
      emptyTitle: emptyMsg,
      emptyActions: emptyActions,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>() ??
        SoundBloomGlassTokens.softLight();
    final activePalette = widget.artworkPalette ?? _resolvedPalette;
    final track = widget.track;
    final artPath = track?.artworkUri;

    final totalMs = mathMax(1, widget.duration.inMilliseconds);
    final posMs = widget.position.inMilliseconds.clamp(0, totalMs);

    return MouseRegion(
      onHover: (_) => _revealControls(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _revealControls,
        child: Scaffold(
          backgroundColor: tokens.mainBackground,
          body: Stack(
            children: [
              // Music-reactive visual effects behind content
              if (!widget.suspendVisuals &&
                  widget.visualEffectConfig.effect != MusicReactiveEffect.off)
                Positioned.fill(
                  child: Opacity(
                    opacity: widget.layout == NowPlayingLayout.lyricsFocus
                        ? 0.48
                        : 0.85,
                    child: SoundBloomVisualEffectCanvas(
                      config: widget.visualEffectConfig,
                      analysis: widget.analysis,
                      isPlaying: widget.isPlaying,
                      artworkPalette: activePalette,
                      suspended: widget.suspendVisuals,
                      reducedMotion: widget.reducedMotion,
                      lowPowerMode: widget.lowPowerMode,
                    ),
                  ),
                ),

              SafeArea(
                child: Column(
                  children: [
                    // Minimal top bar: layout toggle + local lyrics 3-dot + close
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Exit Fullscreen',
                            onPressed: widget.onExitFullscreen,
                            icon: const TechnicalIcon(
                              TechnicalIconName.fullscreenExit,
                              size: 20,
                            ),
                          ),
                          const Spacer(),
                          SegmentedButton<NowPlayingLayout>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: NowPlayingLayout.immersiveArtwork,
                                label: Text('Artwork'),
                              ),
                              ButtonSegment(
                                value: NowPlayingLayout.lyricsFocus,
                                label: Text('Lyrics'),
                              ),
                            ],
                            selected: {widget.layout},
                            onSelectionChanged: (s) {
                              if (s.isNotEmpty) widget.onSelectLayout(s.first);
                            },
                          ),
                          if (_isLocalTrack &&
                              (widget.onEditLocalLyrics != null ||
                                  widget.onReplaceLocalLyrics != null ||
                                  widget.onRemoveLocalLyrics != null ||
                                  widget.onAdjustLyricsTiming != null))
                            PopupMenuButton<String>(
                              tooltip: 'Lyrics options',
                              icon: const TechnicalIcon(
                                TechnicalIconName.more,
                                size: 20,
                              ),
                              onSelected: (action) {
                                switch (action) {
                                  case 'edit':
                                    widget.onEditLocalLyrics?.call();
                                  case 'replace':
                                    widget.onReplaceLocalLyrics?.call();
                                  case 'timing':
                                    widget.onAdjustLyricsTiming?.call();
                                  case 'remove':
                                    widget.onRemoveLocalLyrics?.call();
                                }
                              },
                              itemBuilder: (_) => [
                                if (widget.onEditLocalLyrics != null)
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Edit Lyrics'),
                                  ),
                                if (widget.onReplaceLocalLyrics != null)
                                  const PopupMenuItem(
                                    value: 'replace',
                                    child: Text('Replace Lyrics'),
                                  ),
                                if (widget.onAdjustLyricsTiming != null)
                                  const PopupMenuItem(
                                    value: 'timing',
                                    child: Text('Adjust Timing'),
                                  ),
                                if (widget.onRemoveLocalLyrics != null)
                                  const PopupMenuItem(
                                    value: 'remove',
                                    child: Text('Remove Lyrics'),
                                  ),
                              ],
                            ),
                        ],
                      ),
                    ),

                    // Main Stage: P1 Immersive Artwork OR P2 Lyrics Focus
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: widget.layout == NowPlayingLayout.immersiveArtwork
                            ? _buildArtworkLayout(
                                theme, tokens, track, artPath, activePalette)
                            : _buildLyricsFocusLayout(
                                theme, tokens, track, artPath, activePalette),
                      ),
                    ),

                    // Progress & Controls Bar
                    AnimatedOpacity(
                      duration: widget.reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      opacity: _controlsVisible || !widget.isPlaying ? 1.0 : 0.35,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 6, 24, 20),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    _fmtDuration(Duration(milliseconds: posMs)),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  Expanded(
                                    child: Slider(
                                      value: posMs.toDouble(),
                                      max: totalMs.toDouble(),
                                      onChanged: widget.onSeek == null
                                          ? null
                                          : (v) => widget.onSeek!(
                                              Duration(milliseconds: v.round())),
                                    ),
                                  ),
                                  Text(
                                    _fmtDuration(Duration(milliseconds: totalMs)),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (widget.onToggleShuffle != null)
                                    IconButton(
                                      tooltip: 'Shuffle',
                                      onPressed: widget.onToggleShuffle,
                                      icon: TechnicalIcon(
                                        TechnicalIconName.shuffle,
                                        size: 18,
                                        color: widget.shuffleEnabled
                                            ? tokens.accentColor
                                            : tokens.secondaryText,
                                      ),
                                    ),
                                  if (widget.onToggleLike != null)
                                    IconButton(
                                      tooltip: 'Favorite',
                                      onPressed: widget.onToggleLike,
                                      icon: Icon(
                                        widget.isLiked
                                            ? Icons.favorite
                                            : Icons.favorite_border,
                                        size: 20,
                                        color: widget.isLiked
                                            ? tokens.accentColor
                                            : tokens.secondaryText,
                                      ),
                                    ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    tooltip: 'Previous',
                                    onPressed: widget.onPrevious,
                                    icon: const TechnicalIcon(
                                      TechnicalIconName.prev,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  FilledButton(
                                    onPressed: widget.onTogglePlayPause,
                                    style: FilledButton.styleFrom(
                                      shape: const CircleBorder(),
                                      padding: const EdgeInsets.all(16),
                                    ),
                                    child: AnimatedPlayPauseIcon(
                                      isPlaying: widget.isPlaying,
                                      size: 24,
                                      color: theme.colorScheme.onPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  IconButton(
                                    tooltip: 'Next',
                                    onPressed: widget.onNext,
                                    icon: const TechnicalIcon(
                                      TechnicalIconName.next,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  PopupMenuButton<LyricStylePreset>(
                                    tooltip: 'Lyrics Style',
                                    icon: const TechnicalIcon(
                                      TechnicalIconName.lyrics,
                                      size: 19,
                                    ),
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
                                  PopupMenuButton<MusicReactiveEffect>(
                                    tooltip: 'Visual Effects',
                                    icon: const TechnicalIcon(
                                      TechnicalIconName.effects,
                                      size: 19,
                                    ),
                                    onSelected: widget.onSelectEffect,
                                    itemBuilder: (_) => [
                                      for (final e in MusicReactiveEffect.values)
                                        CheckedPopupMenuItem(
                                          value: e,
                                          checked: e == widget.visualEffectConfig.effect,
                                          child: Text(e.label),
                                        ),
                                    ],
                                  ),
                                  if (widget.onOpenQueue != null)
                                    IconButton(
                                      tooltip: 'Queue',
                                      onPressed: widget.onOpenQueue,
                                      icon: const TechnicalIcon(
                                        TechnicalIconName.queue,
                                        size: 19,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArtworkLayout(
    ThemeData theme,
    SoundBloomGlassTokens tokens,
    Track? track,
    String? artPath,
    ArtworkPalette? palette,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 780;
        final artSize = wide
            ? (constraints.maxHeight * 0.62).clamp(200.0, 340.0)
            : (constraints.maxWidth * 0.68).clamp(180.0, 290.0);

        final artworkWidget = SoundBloomArtworkPresenter(
          size: artSize,
          config: widget.artworkEffectConfig,
          artworkPalette: palette,
          energy: widget.analysis.bassEnergy,
          isPlaying: widget.isPlaying,
          reducedMotion: widget.reducedMotion,
          lowPowerMode: widget.lowPowerMode,
          child: _buildArtworkImage(artPath, artSize),
        );

        final metaWidget = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            Text(
              track?.title ?? 'No Track Playing',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: wide ? TextAlign.start : TextAlign.center,
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 6),
            Text(
              track?.artist ?? 'Select any song to start listening',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                color: tokens.secondaryText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        );

        if (wide && widget.lyrics.lines.isNotEmpty) {
          return Row(
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    artworkWidget,
                    const SizedBox(height: 22),
                    metaWidget,
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(flex: 6, child: _buildLyricsWidget()),
            ],
          );
        }

        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            artworkWidget,
            const SizedBox(height: 22),
            metaWidget,
          ],
        );
      },
    );
  }

  Widget _buildLyricsFocusLayout(
    ThemeData theme,
    SoundBloomGlassTokens tokens,
    Track? track,
    String? artPath,
    ArtworkPalette? palette,
  ) {
    return Column(
      children: [
        Row(
          children: [
            SoundBloomArtworkPresenter(
              size: 56,
              config: widget.artworkEffectConfig.copyWith(
                effect: ArtworkEffect.off,
              ),
              artworkPalette: palette,
              isPlaying: widget.isPlaying,
              reducedMotion: true,
              lowPowerMode: true,
              child: _buildArtworkImage(artPath, 56),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track?.title ?? 'No Track Playing',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge,
                  ),
                  Text(
                    track?.artist ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(child: _buildLyricsWidget()),
      ],
    );
  }

  int mathMax(int a, int b) => a > b ? a : b;

  String _fmtDuration(Duration d) {
    final total = d.inSeconds;
    final m = total ~/ 60;
    final s = total % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
