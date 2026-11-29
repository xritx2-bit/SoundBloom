import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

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
                    RightPanelTab.nowPlaying => _NowPlayingPanel(tokens: tokens),
                    RightPanelTab.queue => const _EmptyInspectorState(
                        icon: TechnicalIconName.queue,
                        title: 'Playback Queue Empty',
                        subtitle:
                            'Tracks queued from your local library or authorized providers will appear here.',
                      ),
                    RightPanelTab.lyrics => const _EmptyInspectorState(
                        icon: TechnicalIconName.lyrics,
                        title: 'No Synchronized Lyrics',
                        subtitle:
                            'LRC, Enhanced LRC, and TTML lyrics sync here when a track is playing.',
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
  const _NowPlayingPanel({required this.tokens});
  final SoundBloomGlassTokens tokens;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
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
            child: const Center(
              child: SoundBloomBrandMark(size: 72),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text('Ready to Listen', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          'SoundBloom Desktop Shell (Phase 3)',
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
              Text(
                'Source: None\n'
                'Output Mode: WASAPI (Phase 5)\n'
                'Bit-Perfect Status: Inactive (no active stream)',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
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
