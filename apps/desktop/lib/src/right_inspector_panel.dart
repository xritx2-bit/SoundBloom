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
                    RightPanelTab.lyrics => controller.currentLyrics.lines.isEmpty
                        ? const _EmptyInspectorState(
                            icon: TechnicalIconName.lyrics,
                            title: 'No Synchronized Lyrics',
                            subtitle:
                                'Place a matching .lrc or .ttml file alongside a track to view synced lyrics.',
                          )
                        : SynchronizedLyricsView(
                            lyrics: controller.currentLyrics,
                            position: controller.position,
                            preset: controller.lyricPreset,
                            bassEnergy: controller.analysisFrame.bassEnergy,
                            reducedMotion: controller.reducedMotion,
                            onSeekToLine: controller.seek,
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
    final signalPath = controller.currentSignalPath;
    final artUri = track?.artworkUri;

    return ListView(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tokens.iceBlueAccent.withValues(alpha: 0.16),
                  tokens.violetAccent.withValues(alpha: 0.16),
                ],
              ),
              border: Border.all(color: tokens.borderColor),
            ),
            child: (artUri != null && File(artUri).existsSync())
                ? Image.file(File(artUri), fit: BoxFit.cover)
                : const Center(child: SoundBloomBrandMark(size: 72)),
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
              : 'Import local music in Library to begin playback',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        LiquidGlassSurface(
          padding: const EdgeInsets.all(12),
          cornerRadius: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TechnicalIcon(
                    TechnicalIconName.signalPath,
                    size: 16,
                    color: tokens.iceBlueAccent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Audio Signal Path',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (signalPath != null)
                Text(
                  'Source: ${signalPath.sourceFormat.formattedSummary} '
                  '(${signalPath.sourceFormat.isLossless ? "Lossless" : "Lossy"})\n'
                  'Decoder: ${signalPath.decoderOutputDescription}\n'
                  'DSP: ${signalPath.dspBypassed ? "Bypassed" : signalPath.activeDspStages.join(", ")}\n'
                  'Resampler: ${signalPath.resamplingActive ? (signalPath.resamplerDescription ?? "Active") : "Native Rate"}\n'
                  'Output: ${signalPath.modeLabel} -> ${signalPath.outputDeviceName}\n'
                  'Status: ${signalPath.statusLabel}',
                  style: theme.textTheme.bodySmall,
                )
              else
                Text(
                  controller.isNativeAudioLoaded
                      ? 'Engine ready (WASAPI loaded).\nSelect a track to inspect live signal path.'
                      : 'Native soundbloom_audio.dll is not compiled yet.\n'
                          'Install Visual Studio 2022 Build Tools and run flutter build windows.',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ],
    );
  }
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
