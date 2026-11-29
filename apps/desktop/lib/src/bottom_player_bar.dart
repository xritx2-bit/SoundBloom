import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

import 'shell_state.dart';

/// Persistent translucent bottom playback control bar.
class SoundBloomBottomPlayerBar extends StatelessWidget {
  const SoundBloomBottomPlayerBar({
    super.key,
    required this.controller,
  });

  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;

    return LiquidGlassSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      cornerRadius: 22,
      child: Row(
        children: [
          // Left: Current Track Status
          SizedBox(
            width: 250,
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: LinearGradient(
                      colors: [
                        tokens.iceBlueAccent.withValues(alpha: 0.25),
                        tokens.violetAccent.withValues(alpha: 0.25),
                      ],
                    ),
                    border: Border.all(color: tokens.borderColor),
                  ),
                  child: const Center(
                    child: SoundBloomBrandMark(size: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'No Track Loaded',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(fontSize: 13.5),
                      ),
                      Text(
                        'Audio engine pending Phase 4',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Center: Transport Controls + Progress
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Shuffle',
                      onPressed: controller.toggleShuffle,
                      icon: TechnicalIcon(
                        TechnicalIconName.shuffle,
                        size: 17,
                        color: controller.shuffle
                            ? tokens.iceBlueAccent
                            : theme.colorScheme.onSurface.withValues(alpha: 0.65),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Previous',
                      onPressed: null,
                      icon: TechnicalIcon(
                        TechnicalIconName.prev,
                        size: 18,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: controller.togglePlayPause,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              tokens.iceBlueAccent,
                              tokens.violetAccent,
                            ],
                          ),
                        ),
                        child: Center(
                          child: AnimatedPlayPauseIcon(
                            isPlaying: controller.isPlaying,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Next',
                      onPressed: null,
                      icon: TechnicalIcon(
                        TechnicalIconName.next,
                        size: 18,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Repeat (${controller.repeat.name})',
                      onPressed: controller.cycleRepeat,
                      icon: TechnicalIcon(
                        controller.repeat == PlaybackRepeatMode.track
                            ? TechnicalIconName.repeatOne
                            : TechnicalIconName.repeat,
                        size: 17,
                        color: controller.repeat == PlaybackRepeatMode.off
                            ? theme.colorScheme.onSurface.withValues(alpha: 0.65)
                            : tokens.iceBlueAccent,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text('0:00', style: theme.textTheme.bodySmall),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 5,
                          ),
                        ),
                        child: const Slider(
                          value: 0,
                          onChanged: null,
                        ),
                      ),
                    ),
                    Text('0:00', style: theme.textTheme.bodySmall),
                  ],
                ),
              ],
            ),
          ),

          // Right: Utility Toggles & Volume
          SizedBox(
            width: 300,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Queue (Ctrl+Q)',
                  onPressed: () => controller.toggleRightPanel(RightPanelTab.queue),
                  icon: TechnicalIcon(
                    TechnicalIconName.queue,
                    size: 18,
                    color: controller.rightPanelVisible &&
                            controller.rightTab == RightPanelTab.queue
                        ? tokens.iceBlueAccent
                        : null,
                  ),
                ),
                IconButton(
                  tooltip: 'Lyrics (Ctrl+L)',
                  onPressed: () =>
                      controller.toggleRightPanel(RightPanelTab.lyrics),
                  icon: TechnicalIcon(
                    TechnicalIconName.lyrics,
                    size: 18,
                    color: controller.rightPanelVisible &&
                            controller.rightTab == RightPanelTab.lyrics
                        ? tokens.iceBlueAccent
                        : null,
                  ),
                ),
                IconButton(
                  tooltip: controller.muted ? 'Unmute' : 'Mute',
                  onPressed: controller.toggleMute,
                  icon: TechnicalIcon(
                    controller.muted || controller.volume == 0
                        ? TechnicalIconName.volumeMute
                        : TechnicalIconName.volumeHigh,
                    size: 18,
                  ),
                ),
                SizedBox(
                  width: 90,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 5),
                    ),
                    child: Slider(
                      value: controller.volume,
                      onChanged: controller.setVolume,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Fullscreen (F11)',
                  onPressed: controller.toggleFullscreen,
                  icon: TechnicalIcon(
                    controller.isFullscreen
                        ? TechnicalIconName.fullscreenExit
                        : TechnicalIconName.fullscreen,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
