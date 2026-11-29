import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'bottom_player_bar.dart';
import 'right_inspector_panel.dart';
import 'shell_state.dart';
import 'sidebar.dart';

/// Main responsive Windows desktop shell implementing Liquid Glass panels,
/// collapsible sidebars, keyboard shortcuts, and non-interrupting navigation.
class SoundBloomDesktopShell extends StatefulWidget {
  const SoundBloomDesktopShell({
    super.key,
    required this.controller,
  });

  final SoundBloomShellController controller;

  @override
  State<SoundBloomDesktopShell> createState() => _SoundBloomDesktopShellState();
}

class _SoundBloomDesktopShellState extends State<SoundBloomDesktopShell> {
  final FocusNode _searchFocusNode = FocusNode();

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool get _isTyping {
    final primaryFocus = FocusManager.instance.primaryFocus;
    final ctx = primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final hardware = HardwareKeyboard.instance;
    final ctrl = hardware.isControlPressed;
    final key = event.logicalKey;

    if (ctrl && key == LogicalKeyboardKey.keyF) {
      widget.controller.selectDestination(NavDestination.search);
      _searchFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyL) {
      widget.controller.toggleRightPanel(RightPanelTab.lyrics);
      return KeyEventResult.handled;
    }
    if (ctrl && key == LogicalKeyboardKey.keyQ) {
      widget.controller.toggleRightPanel(RightPanelTab.queue);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f11) {
      widget.controller.toggleFullscreen();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && widget.controller.isFullscreen) {
      widget.controller.exitFullscreen();
      return KeyEventResult.handled;
    }

    if (_isTyping) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.space) {
      widget.controller.togglePlayPause();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      widget.controller.adjustVolume(0.05);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      widget.controller.adjustVolume(-0.05);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tokens.canvasGradientStart,
                tokens.canvasGradientEnd,
              ],
            ),
          ),
          child: Stack(
            children: [
              // Subtle ambient ice-blue and violet glass backdrop blobs
              if (!tokens.lowPowerOpaqueMode) ...[
                Positioned(
                  top: -120,
                  left: -80,
                  child: _AmbientGlowOrb(
                    size: 420,
                    color: tokens.iceBlueAccent.withValues(alpha: 0.14),
                  ),
                ),
                Positioned(
                  bottom: -140,
                  right: -60,
                  child: _AmbientGlowOrb(
                    size: 460,
                    color: tokens.violetAccent.withValues(alpha: 0.14),
                  ),
                ),
              ],
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: widget.controller.isFullscreen
                      ? _FullscreenShellView(controller: widget.controller)
                      : Column(
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  SoundBloomSidebar(
                                      controller: widget.controller),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      children: [
                                        _TopUtilityBar(
                                          controller: widget.controller,
                                          searchFocusNode: _searchFocusNode,
                                        ),
                                        const SizedBox(height: 14),
                                        Expanded(
                                          child: _MainContentSurface(
                                            controller: widget.controller,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (widget.controller.rightPanelVisible)
                                    SoundBloomRightPanel(
                                      controller: widget.controller,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            SoundBloomBottomPlayerBar(
                              controller: widget.controller,
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AmbientGlowOrb extends StatelessWidget {
  const _AmbientGlowOrb({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0.0)],
          ),
        ),
      ),
    );
  }
}

class _TopUtilityBar extends StatelessWidget {
  const _TopUtilityBar({
    required this.controller,
    required this.searchFocusNode,
  });

  final SoundBloomShellController controller;
  final FocusNode searchFocusNode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;

    return LiquidGlassSurface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      cornerRadius: 999,
      child: Row(
        children: [
          TechnicalIcon(
            TechnicalIconName.search,
            size: 17,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              focusNode: searchFocusNode,
              onChanged: controller.updateSearchQuery,
              onTap: () => controller.selectDestination(NavDestination.search),
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: 'Search tracks, albums, artists (Ctrl+F)',
                hintStyle: theme.textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            tooltip: controller.brightness == Brightness.dark
                ? 'Switch to Light Mode'
                : 'Switch to Dark Mode',
            onPressed: controller.toggleBrightness,
            icon: TechnicalIcon(
              TechnicalIconName.palette,
              size: 18,
              color: tokens.iceBlueAccent,
            ),
          ),
          IconButton(
            tooltip: controller.rightPanelVisible
                ? 'Hide Inspector Panel'
                : 'Show Inspector Panel',
            onPressed: () => controller.toggleRightPanel(),
            icon: const TechnicalIcon(TechnicalIconName.signalPath, size: 18),
          ),
        ],
      ),
    );
  }
}

class _MainContentSurface extends StatelessWidget {
  const _MainContentSurface({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    final dest = controller.destination;

    return LiquidGlassSurface(
      padding: const EdgeInsets.all(24),
      child: dest == NavDestination.settings
          ? _SettingsView(controller: controller)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(dest.label, style: theme.textTheme.headlineMedium),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: tokens.borderColor),
                      ),
                      child: Text(
                        'Phase 3 Desktop Shell',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  _subtitleFor(dest, controller.searchQuery),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 22),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 760
                          ? 3
                          : (constraints.maxWidth >= 460 ? 2 : 1);
                      return GridView.count(
                        crossAxisCount: cols,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: 1.35,
                        children: [
                          LiquidGlassSurface(
                            enableHoverLift: true,
                            onTap: () => controller
                                .selectDestination(NavDestination.library),
                            child: const _FeatureStatusCard(
                              icon: TechnicalIconName.library,
                              title: 'Local Music Library',
                              description:
                                  'Background FLAC/ALAC/WAV scanning & indexing arrives in Phase 4.',
                            ),
                          ),
                          LiquidGlassSurface(
                            enableHoverLift: true,
                            onTap: () => controller
                                .selectDestination(NavDestination.audioStudio),
                            child: const _FeatureStatusCard(
                              icon: TechnicalIconName.dac,
                              title: 'WASAPI & USB DAC',
                              description:
                                  'Native Windows WASAPI Exclusive & bit-perfect path verification arrives in Phase 5.',
                            ),
                          ),
                          LiquidGlassSurface(
                            enableHoverLift: true,
                            onTap: controller.toggleFullscreen,
                            child: const _FeatureStatusCard(
                              icon: TechnicalIconName.aurora,
                              title: 'Immersive Fullscreen',
                              description:
                                  'Press F11 or click here to preview the borderless immersive mode.',
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }

  String _subtitleFor(NavDestination dest, String query) {
    if (dest == NavDestination.search && query.isNotEmpty) {
      return 'Query: "$query" — Local and authorized provider search indexes connect in Phase 4 and Phase 10.';
    }
    return switch (dest) {
      NavDestination.home =>
        'Music in its purest form. Import local music in Phase 4 or explore Audio Studio & Theme settings.',
      NavDestination.discover =>
        'Authorized global catalogs, regional charts, and live lossless internet radio connect in Phase 10–11.',
      NavDestination.search =>
        'Type above to search local metadata and authorized music catalogs.',
      NavDestination.library =>
        'Recursive folder scanning and FLAC/ALAC/WAV metadata indexing will populate this view.',
      NavDestination.likedSongs => 'Your favorited tracks appear here.',
      NavDestination.playlists =>
        'Create, import, and export playlists across local and authorized sources.',
      NavDestination.downloads => 'Offline cached tracks appear here.',
      NavDestination.history => 'Playback history will be recorded here.',
      NavDestination.audioStudio =>
        '10-band Graphic EQ, Parametric EQ, AutoEQ IEM profiles, and clipping-safe preamp arrive in Phase 6.',
      NavDestination.themeStudio =>
        'Live glass blur, opacity, radius, Aurora palette, and lyric preset studio arrives in Phase 9.',
      NavDestination.settings => 'Configure appearance, performance, and accessibility.',
    };
  }
}

class _FeatureStatusCard extends StatelessWidget {
  const _FeatureStatusCard({
    required this.icon,
    required this.title,
    required this.description,
  });

  final TechnicalIconName icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: tokens.iceBlueAccent.withValues(alpha: 0.16),
          ),
          child: Center(
            child: TechnicalIcon(icon, size: 18, color: tokens.iceBlueAccent),
          ),
        ),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                description,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsView extends StatelessWidget {
  const _SettingsView({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      children: [
        Text('Settings', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 16),
        SwitchListTile(
          title: const Text('Dark Mode'),
          subtitle: const Text('Switch between Dark Midnight and Pure Frost Light'),
          value: controller.brightness == Brightness.dark,
          onChanged: (_) => controller.toggleBrightness(),
        ),
        SwitchListTile(
          title: const Text('Low-Power Opaque Fallback'),
          subtitle: const Text(
            'Disables blur shaders and renders solid high-contrast surfaces',
          ),
          value: controller.lowPowerMode,
          onChanged: controller.setLowPowerMode,
        ),
        SwitchListTile(
          title: const Text('Reduced Motion'),
          subtitle: const Text('Minimizes interface transitions and hover motion'),
          value: controller.reducedMotion,
          onChanged: controller.setReducedMotion,
        ),
      ],
    );
  }
}

class _FullscreenShellView extends StatelessWidget {
  const _FullscreenShellView({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SoundBloomBrandMark(size: 96),
              const SizedBox(height: 20),
              Text(
                'Immersive Mode Preview',
                style: theme.textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Press Escape or F11 to exit fullscreen. Synchronized lyrics and Aurora shaders connect in Phase 7–8.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: IconButton(
            tooltip: 'Exit Fullscreen (Esc)',
            onPressed: controller.exitFullscreen,
            icon: const TechnicalIcon(TechnicalIconName.fullscreenExit, size: 22),
          ),
        ),
      ],
    );
  }
}
