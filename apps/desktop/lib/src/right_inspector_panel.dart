import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:immersive_engine/immersive_engine.dart';

import 'shell_state.dart';

/// Optional, resizable right inspector panel for Now Playing, Queue, and Lyrics.
class SoundBloomRightPanel extends StatelessWidget {
  const SoundBloomRightPanel({
    super.key,
    required this.controller,
  });

  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;

    return Row(
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragUpdate: (details) {
              controller.resizeRightPanel(details.delta.dx);
            },
            child: const SizedBox(width: 10, height: double.infinity),
          ),
        ),
        SizedBox(
          width: controller.rightPanelWidth,
          child: LiquidGlassSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    for (final tab in RightPanelTab.values)
                      Expanded(
                        child: GestureDetector(
                          onTap: () => controller.selectRightTab(tab),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: controller.rightTab == tab
                                  ? tokens.iceBlueAccent.withValues(alpha: 0.22)
                                  : Colors.transparent,
                            ),
                            child: Text(
                              tab.label,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: controller.rightTab == tab
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: controller.rightTab == tab
                                    ? theme.colorScheme.onSurface
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: switch (controller.rightTab) {
                    RightPanelTab.nowPlaying => _NowPlayingPanel(
                        controller: controller,
                        tokens: tokens,
                      ),
                    RightPanelTab.queue => _QueuePanel(controller: controller),
                    RightPanelTab.lyrics => _LyricsPanel(
                        controller: controller,
                        tokens: tokens,
                      ),
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _NowPlayingPanel extends StatelessWidget {
  const _NowPlayingPanel({
    required this.controller,
    required this.tokens,
  });

  final SoundBloomShellController controller;
  final SoundBloomGlassTokens tokens;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final track = controller.currentTrack;
    final artUri = track?.artworkUri;
    final cfg = controller.activeTheme;

    return ListView(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (controller.visualEffect != MusicReactiveEffect.off)
                  SoundBloomVisualEffectCanvas(
                    config: cfg.toVisualEffectConfig(),
                    analysis: controller.analysisFrame,
                    isPlaying: controller.isPlaying,
                    reducedMotion: controller.reducedMotion,
                    lowPowerMode: controller.effectiveLowPowerMode,
                    suspended: controller.isVisualRenderingSuspended,
                  ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: SoundBloomArtworkPresenter(
                      config: cfg.toArtworkEffectConfig(),
                      size: 210,
                      energy: controller.analysisFrame.bassEnergy,
                      reducedMotion: controller.reducedMotion,
                      lowPowerMode: controller.effectiveLowPowerMode,
                      isPlaying: controller.isPlaying,
                      child: (artUri != null && File(artUri).existsSync())
                          ? Image.file(File(artUri), fit: BoxFit.cover)
                          : const Center(child: SoundBloomBrandMark(size: 72)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          track?.title ?? 'Ready to Listen',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          track != null
              ? '${track.artist} — ${track.album}'
              : 'Pick a local song or search global music to start listening',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        LiquidGlassSurface(
          padding: const EdgeInsets.all(12),
          cornerRadius: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: controller.toggleFullscreen,
                      icon: const TechnicalIcon(TechnicalIconName.fullscreen, size: 15),
                      label: const Text('Now Playing View'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Open Lyrics',
                    onPressed: () =>
                        controller.selectRightTab(RightPanelTab.lyrics),
                    icon: const TechnicalIcon(TechnicalIconName.lyrics, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Chip(
                    label: Text(controller.visualEffect.label),
                    visualDensity: VisualDensity.compact,
                  ),
                  Chip(
                    label: Text(controller.artworkEffect.label),
                    visualDensity: VisualDensity.compact,
                  ),
                  Chip(
                    label: Text(controller.lyricPreset.label),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LyricsPanel extends StatelessWidget {
  const _LyricsPanel({
    required this.controller,
    required this.tokens,
  });

  final SoundBloomShellController controller;
  final SoundBloomGlassTokens tokens;

  @override
  Widget build(BuildContext context) {
    final track = controller.currentTrack;
    final isLocal = SoundBloomShellController.isTrackLocal(track);
    final lyrics = controller.currentLyrics;
    final theme = Theme.of(context);
    final cfg = controller.activeTheme;

    if (track == null) {
      return const _EmptyInspectorState(
        icon: TechnicalIconName.lyrics,
        title: 'No Track Playing',
        subtitle: 'Start playing a song to view synchronized lyrics.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(fontSize: 13),
              ),
            ),
            if (lyrics.lines.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'Lyrics Options',
                icon: const Icon(Icons.more_horiz, size: 18),
                onSelected: (value) async {
                  switch (value) {
                    case 'edit':
                      await _showManualLyricsDialog(context, controller);
                    case 'replace':
                      await controller.pickAndImportLyricsFile();
                    case 'timing':
                      await _showTimingOffsetDialog(context, controller);
                    case 'find':
                      await controller.findLyricsOnlineForCurrentTrack();
                    case 'remove':
                      controller.removeCurrentTrackLyrics();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit Lyrics')),
                  const PopupMenuItem(
                    value: 'replace',
                    child: Text('Replace from File (.lrc / .txt)'),
                  ),
                  const PopupMenuItem(
                    value: 'timing',
                    child: Text('Adjust Timing'),
                  ),
                  const PopupMenuItem(
                    value: 'find',
                    child: Text('Find Lyrics Online'),
                  ),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Text('Remove Lyrics'),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: controller.lyricsLoading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : lyrics.lines.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const TechnicalIcon(TechnicalIconName.lyrics, size: 32),
                            const SizedBox(height: 12),
                            Text(
                              isLocal
                                  ? 'No lyrics available'
                                  : 'Lyrics unavailable for this song.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 12),
                            if (isLocal)
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  FilledButton(
                                    onPressed: () =>
                                        _showManualLyricsDialog(context, controller),
                                    child: const Text('Add Lyrics'),
                                  ),
                                  OutlinedButton(
                                    onPressed:
                                        controller.findLyricsOnlineForCurrentTrack,
                                    child: const Text('Find Lyrics Online'),
                                  ),
                                ],
                              )
                            else
                              OutlinedButton(
                                onPressed: controller.retryOnlineLyricsLookup,
                                child: const Text('Retry'),
                              ),
                          ],
                        ),
                      ),
                    )
                  : SynchronizedLyricsView(
                      lyrics: lyrics,
                      position: controller.position,
                      manualOffset: controller.lyricManualOffset,
                      preset: controller.lyricPreset,
                      fontSizeScale: cfg.lyricFontScale,
                      lineSpacing: cfg.lyricLineSpacing,
                      alignment: cfg.lyricAlignment,
                      highlightColorHex: cfg.lyricHighlightHex,
                      animationIntensity: cfg.lyricAnimationIntensity,
                      softFocusBlur: cfg.lyricSoftFocusBlur,
                      poetrySerif: cfg.poetrySerif,
                      reducedMotion: controller.reducedMotion,
                      onSeekToLine: controller.seek,
                    ),
        ),
      ],
    );
  }
}

Future<void> _showManualLyricsDialog(
  BuildContext context,
  SoundBloomShellController controller,
) async {
  final trackId = controller.currentTrack?.id;
  if (trackId == null) return;
  final textCtrl = TextEditingController(text: controller.currentLyricsRaw);
  try {
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Manage Track Lyrics'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextButton.icon(
                onPressed: () async {
                  final imported = await controller.pickAndImportLyricsFile(
                    applyToCurrent: false,
                  );
                  if (ctx.mounted && imported != null && imported.isNotEmpty) {
                    textCtrl.text = imported;
                  }
                },
                icon: const Icon(Icons.upload_file),
                label: const Text('Import .lrc or .txt file'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: textCtrl,
                maxLines: 12,
                decoration: const InputDecoration(
                  hintText:
                      '[00:12.40] Paste synchronized LRC or plain lyrics...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(textCtrl.text),
            child: const Text('Save Lyrics'),
          ),
        ],
      ),
    );
    if (result != null && controller.currentTrack?.id == trackId) {
      controller.saveManualLyrics(result, expectedTrackId: trackId);
    }
  } finally {
    textCtrl.dispose();
  }
}

Future<void> _showTimingOffsetDialog(
  BuildContext context,
  SoundBloomShellController controller,
) async {
  final trackId = controller.currentTrack?.id;
  if (trackId == null) return;
  var offsetMs = controller.lyricManualOffset.inMilliseconds.toDouble();
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('Adjust Lyrics Timing'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Offset: ${(offsetMs / 1000).toStringAsFixed(2)}s',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            Slider(
              value: offsetMs.clamp(-10000, 10000),
              min: -10000,
              max: 10000,
              divisions: 200,
              onChanged: (v) {
                setState(() => offsetMs = v);
                if (controller.currentTrack?.id != trackId) return;
                controller.setLyricTimingOffset(
                  Duration(milliseconds: v.round()),
                  expectedTrackId: trackId,
                );
              },
            ),
            TextButton(
              onPressed: () {
                setState(() => offsetMs = 0);
                if (controller.currentTrack?.id != trackId) return;
                controller.setLyricTimingOffset(
                  Duration.zero,
                  expectedTrackId: trackId,
                );
              },
              child: const Text('Reset to 0.00s'),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    ),
  );
}

class _QueuePanel extends StatelessWidget {
  const _QueuePanel({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final queue = controller.queue;
    if (queue.isEmpty) {
      return const _EmptyInspectorState(
        icon: TechnicalIconName.queue,
        title: 'Playback Queue Empty',
        subtitle:
            'Play a track or use Add to Queue from your local music library.',
      );
    }

    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    return ListView.builder(
      itemCount: queue.length,
      itemBuilder: (context, index) {
        final track = queue[index];
        final isActive = index == controller.queueIndex;
        return ListTile(
          dense: true,
          selected: isActive,
          selectedColor: tokens.iceBlueAccent,
          title: Text(
            track.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${track.artist} • ${track.format.formattedSummary}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () => controller.playFromList(queue, index),
        );
      },
    );
  }
}

class _EmptyInspectorState extends StatelessWidget {
  const _EmptyInspectorState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final TechnicalIconName icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TechnicalIcon(icon, size: 32),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
