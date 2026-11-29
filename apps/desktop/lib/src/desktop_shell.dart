import 'package:audio_studio/audio_studio.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:immersive_engine/immersive_engine.dart';
import 'package:theme_studio/theme_studio.dart';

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
              onSubmitted: (q) {
                controller.selectDestination(NavDestination.search);
                controller.runGlobalSearch(q);
              },
              onTap: () => controller.selectDestination(NavDestination.search),
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: 'Search tracks, albums, artists, radio (Ctrl+F)',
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

class _MainContentSurface extends StatefulWidget {
  const _MainContentSurface({required this.controller});
  final SoundBloomShellController controller;

  @override
  State<_MainContentSurface> createState() => _MainContentSurfaceState();
}

class _MainContentSurfaceState extends State<_MainContentSurface> {
  final TextEditingController _folderController = TextEditingController();

  @override
  void dispose() {
    _folderController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    final dest = controller.destination;

    return LiquidGlassSurface(
      padding: const EdgeInsets.all(24),
      child: switch (dest) {
        NavDestination.settings => _SettingsView(controller: controller),
        NavDestination.audioStudio => AudioStudioView(
            config: controller.dspConfig,
            bitPerfectActive: controller.bitPerfectRequested,
            onDisableBitPerfect: () => controller.setOutputMode(
              exclusive: controller.exclusiveRequested,
              bitPerfect: false,
            ),
            onConfigChanged: controller.updateDspConfig,
            customProfiles: controller.customEqProfiles,
            onSaveProfile: controller.saveCustomEqProfile,
            sampleRateHz: controller.currentTrack?.format.sampleRateHz ?? 48000,
          ),
        NavDestination.themeStudio => ThemeStudioView(
            activeTheme: controller.activeTheme,
            savedThemes: controller.savedThemes,
            onApplyTheme: controller.applyTheme,
            onSaveTheme: controller.saveTheme,
            onDeleteTheme: controller.deleteTheme,
            onResetDefaults: controller.resetDefaultTheme,
          ),
        NavDestination.discover => _DiscoverView(controller: controller),
        NavDestination.playlists => _PlaylistsView(controller: controller),
        NavDestination.history => _HistoryView(controller: controller),
        NavDestination.library ||
        NavDestination.search ||
        NavDestination.likedSongs =>
          _LibraryTracksView(
            controller: controller,
            folderController: _folderController,
            likedOnly: dest == NavDestination.likedSongs,
          ),
        _ => Column(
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
                      '${controller.tracks.length} tracks indexed',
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
                          child: _FeatureStatusCard(
                            icon: TechnicalIconName.library,
                            title: 'Local Music Library',
                            description:
                                '${controller.tracks.length} tracks in SQLite. Click to scan folders and play FLAC/ALAC/WAV.',
                          ),
                        ),
                        LiquidGlassSurface(
                          enableHoverLift: true,
                          onTap: () => controller
                              .selectDestination(NavDestination.settings),
                          child: _FeatureStatusCard(
                            icon: TechnicalIconName.dac,
                            title: 'WASAPI & USB DAC',
                            description: controller.isNativeAudioLoaded
                                ? '${controller.outputDevices.length} Windows audio endpoints detected.'
                                : 'Native WASAPI DLL ready to compile once VS Build Tools is installed.',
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
      },
    );
  }

  String _subtitleFor(NavDestination dest, String query) {
    if (dest == NavDestination.search && query.isNotEmpty) {
      return 'Searching indexed library for "$query".';
    }
    return switch (dest) {
      NavDestination.home =>
        'Music in its purest form. Scan local FLAC/ALAC/WAV folders in Library or configure WASAPI in Settings.',
      NavDestination.discover =>
        'Authorized global catalogs and live lossless radio connect in Phase 10–11.',
      NavDestination.search =>
        'Type above to search local metadata across title, artist, album, and genre.',
      NavDestination.library =>
        'Background folder scanner and local SQLite index.',
      NavDestination.likedSongs => 'Your favorited tracks.',
      NavDestination.playlists =>
        'Create, import, and export playlists across local sources.',
      NavDestination.downloads => 'Offline cached tracks appear here.',
      NavDestination.history => 'Listening history recorded in SQLite.',
      NavDestination.audioStudio =>
        '10-band Graphic EQ, Parametric EQ, AutoEQ IEM profiles, and frequency graph arrive in Phase 6.',
      NavDestination.themeStudio =>
        'Live glass blur, opacity, radius, Aurora palette, and lyric preset studio arrives in Phase 9.',
      NavDestination.settings =>
        'Configure WASAPI output, bit-perfect mode, appearance, and accessibility.',
    };
  }
}

class _LibraryTracksView extends StatelessWidget {
  const _LibraryTracksView({
    required this.controller,
    required this.folderController,
    required this.likedOnly,
  });

  final SoundBloomShellController controller;
  final TextEditingController folderController;
  final bool likedOnly;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    final items = likedOnly ? controller.likedTracks : controller.filteredTracks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                likedOnly ? 'Liked Songs' : 'Music Library',
                style: theme.textTheme.headlineMedium,
              ),
            ),
            if (controller.isScanning)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (!likedOnly)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: folderController,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: r'Enter folder path (e.g. C:\Users\...\Music)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: controller.isScanning
                    ? null
                    : () => controller.scanFolder(folderController.text),
                child: const Text('Scan Folder'),
              ),
            ],
          ),
        if (controller.statusMessage != null) ...[
          const SizedBox(height: 8),
          Text(controller.statusMessage!, style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: 14),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(
                    likedOnly
                        ? 'No liked tracks yet.'
                        : 'No tracks indexed yet. Enter a music folder path above and click Scan Folder.',
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              : ListView.separated(
                  key: const Key('library_track_list'),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    color: tokens.borderColor.withValues(alpha: 0.4),
                  ),
                  itemBuilder: (context, index) {
                    final track = items[index];
                    final isCurrent = controller.currentTrack?.id == track.id;
                    return ListTile(
                      selected: isCurrent,
                      selectedColor: tokens.iceBlueAccent,
                      leading: IconButton(
                        tooltip: 'Play track',
                        onPressed: () => controller.playFromList(items, index),
                        icon: TechnicalIcon(
                          isCurrent && controller.isPlaying
                              ? TechnicalIconName.pause
                              : TechnicalIconName.play,
                          size: 18,
                          color: isCurrent ? tokens.iceBlueAccent : null,
                        ),
                      ),
                      title: Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${track.artist} • ${track.album} • ${track.format.formattedSummary}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (track.format.isHiRes)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: tokens.iceBlueAccent),
                              ),
                              child: Text(
                                'Hi-Res',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: tokens.iceBlueAccent,
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'Add to queue',
                            onPressed: () => controller.addToQueue(track),
                            icon: const TechnicalIcon(
                              TechnicalIconName.queue,
                              size: 16,
                            ),
                          ),
                          IconButton(
                            tooltip: track.isLiked ? 'Unlike' : 'Like',
                            onPressed: () => controller.toggleLike(track),
                            icon: TechnicalIcon(
                              TechnicalIconName.heart,
                              size: 16,
                              color: track.isLiked ? tokens.violetAccent : null,
                            ),
                          ),
                        ],
                      ),
                      onTap: () => controller.playFromList(items, index),
                    );
                  },
                ),
        ),
      ],
    );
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
      key: const Key('settings_list_view'),
      children: [
        Text('Settings', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 16),
        Text('Audio Output (WASAPI)', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        ListTile(
          title: const Text('Native Engine Status'),
          subtitle: Text(
            controller.isNativeAudioLoaded
                ? 'soundbloom_audio.dll loaded'
                : 'Not compiled yet (Visual Studio 2022 Build Tools required)',
          ),
          trailing: TextButton(
            onPressed: controller.refreshOutputDevices,
            child: const Text('Refresh Devices'),
          ),
        ),
        if (controller.outputDevices.isNotEmpty)
          DropdownButtonFormField<String?>(
            value: controller.selectedDeviceId,
            decoration: const InputDecoration(
              labelText: 'Output Device',
              border: OutlineInputBorder(),
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('System Default Audio Device'),
              ),
              for (final dev in controller.outputDevices)
                DropdownMenuItem<String?>(
                  value: dev.id,
                  child: Text('${dev.name} (${dev.transport.name})'),
                ),
            ],
            onChanged: controller.selectOutputDevice,
          ),
        SwitchListTile(
          title: const Text('WASAPI Exclusive Mode'),
          subtitle: const Text(
            'Requests exclusive hardware control; other apps may be muted on the selected DAC. Falls back to Shared Mode if unsupported.',
          ),
          value: controller.exclusiveRequested,
          onChanged: (val) => controller.setOutputMode(
            exclusive: val,
            bitPerfect: controller.bitPerfectRequested && val,
          ),
        ),
        SwitchListTile(
          title: const Text('Bit-Perfect Playback Mode'),
          subtitle: const Text(
            'Bypasses EQ, digital volume, and resampling when lossless + WASAPI Exclusive are confirmed.',
          ),
          value: controller.bitPerfectRequested,
          onChanged: (val) => controller.setOutputMode(
            exclusive: val ? true : controller.exclusiveRequested,
            bitPerfect: val,
          ),
        ),
        const Divider(height: 28),
        Text('Appearance & Accessibility', style: theme.textTheme.titleLarge),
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
        SwitchListTile(
          title: const Text('High Contrast Mode'),
          subtitle: const Text(
            'Forces opaque high-contrast surfaces and disables glass translucency',
          ),
          value: controller.highContrast,
          onChanged: controller.setHighContrast,
        ),
        ListTile(
          title: Text('Text Size (${(controller.textScale * 100).round()}%)'),
          subtitle: Slider(
            value: controller.textScale,
            min: 0.85,
            max: 1.35,
            divisions: 10,
            onChanged: controller.setTextScale,
          ),
        ),
        ListTile(
          title: const Text('Performance / Refresh Mode'),
          trailing: DropdownButton<int>(
            value: controller.targetFps,
            items: const [
              DropdownMenuItem(value: 30, child: Text('30 FPS (Battery Saver)')),
              DropdownMenuItem(value: 60, child: Text('60 FPS (Standard)')),
              DropdownMenuItem(value: 120, child: Text('120 FPS')),
              DropdownMenuItem(value: 144, child: Text('144 FPS')),
            ],
            onChanged: (v) {
              if (v != null) controller.setTargetFps(v);
            },
          ),
        ),
        const Divider(height: 28),
        Text('Background Playback & System Tray', style: theme.textTheme.titleLarge),
        SwitchListTile(
          title: const Text('Minimize to System Tray'),
          subtitle: const Text(
            'Hides window to the notification area while native WASAPI playback continues uninterrupted',
          ),
          value: controller.backgroundConfig.minimizeToTray,
          onChanged: controller.setMinimizeToTray,
        ),
        SwitchListTile(
          title: const Text('Close Button Minimizes to Tray'),
          subtitle: const Text(
            'Clicking close hides SoundBloom to the tray instead of exiting the audio engine',
          ),
          value: controller.backgroundConfig.closeToTray,
          onChanged: controller.setCloseToTray,
        ),
        SwitchListTile(
          title: const Text('Suspend Glass, Aurora & Visualizers in Background'),
          subtitle: const Text(
            'Suspends GPU shaders and animations when minimized or screen-off while preserving playback clock and bit-perfect DSP',
          ),
          value: controller.backgroundConfig.suspendVisualsWhenHidden,
          onChanged: controller.setSuspendVisualsWhenHidden,
        ),
        SwitchListTile(
          title: const Text('Pause When Headphones / USB DAC Disconnects'),
          subtitle: const Text(
            'Controls portable audio interruption behavior (Windows & Phase 14 Android Media3)',
          ),
          value: controller.backgroundConfig.pauseOnHeadphonesDisconnected,
          onChanged: controller.setPauseOnHeadphonesDisconnected,
        ),
        ListTile(
          title: const Text('Background Visual State'),
          subtitle: Text(
            controller.isVisualRenderingSuspended
                ? 'Visual shaders suspended (Audio & Clock active)'
                : 'Foreground rendering active • Windows SMTC enabled',
          ),
          trailing: Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: controller.hideToTray,
                child: const Text('Hide to Tray'),
              ),
              TextButton(
                onPressed: controller.quitApplication,
                child: const Text('Quit Cleanly'),
              ),
            ],
          ),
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
    return ImmersiveFullscreenView(
      track: controller.currentTrack,
      position: controller.position,
      isPlaying: controller.isPlaying,
      lyrics: controller.currentLyrics,
      auroraSettings: controller.auroraSettings,
      lyricPreset: controller.lyricPreset,
      visualizerStyle: controller.visualizerStyle,
      layout: controller.fullscreenLayout,
      analysis: controller.analysisFrame,
      onTogglePlayPause: controller.togglePlayPause,
      onNext: controller.nextTrack,
      onPrevious: controller.previousTrack,
      onExitFullscreen: controller.exitFullscreen,
      onSelectPreset: controller.selectLyricPreset,
      onSelectLayout: controller.selectFullscreenLayout,
      onSelectVisualizer: controller.selectVisualizerStyle,
      reducedMotion: controller.reducedMotion,
      suspendVisuals: controller.isVisualRenderingSuspended,
    );
  }
}

class _DiscoverView extends StatelessWidget {
  const _DiscoverView({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mixes = controller.mixes;
    final remote = controller.remoteSearchResult;

    return ListView(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Discover', style: theme.textTheme.headlineMedium),
            if (controller.isSearchingRemote)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Conventional mixes from your library plus authorized global Radio Browser & Audius search.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        if (mixes.isEmpty)
          const Text('Scan a music folder in Library to generate Daily Mix, On Repeat, and Rediscover.')
        else
          for (final mix in mixes) ...[
            Text(mix.title, style: theme.textTheme.titleLarge),
            Text(mix.subtitle, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (int i = 0; i < mix.tracks.take(6).length; i++)
                  ActionChip(
                    label: Text('${mix.tracks[i].title} — ${mix.tracks[i].artist}'),
                    onPressed: () => controller.playFromList(mix.tracks, i),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        if (remote != null && remote.tracks.isNotEmpty) ...[
          Text('Global Search Results (${remote.tracks.length})',
              style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          for (int i = 0; i < remote.tracks.take(15).length; i++)
            ListTile(
              title: Text(remote.tracks[i].title),
              subtitle: Text(
                '${remote.tracks[i].artist} • ${remote.tracks[i].providerId} • ${remote.tracks[i].format.formattedSummary}',
              ),
              onTap: () => controller.playFromList(remote.tracks, i),
            ),
        ],
      ],
    );
  }
}

class _PlaylistsView extends StatefulWidget {
  const _PlaylistsView({required this.controller});
  final SoundBloomShellController controller;

  @override
  State<_PlaylistsView> createState() => _PlaylistsViewState();
}

class _PlaylistsViewState extends State<_PlaylistsView> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playlists = widget.controller.playlists;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Playlists', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'New playlist name',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () {
                widget.controller.createPlaylist(_nameController.text, const []);
                _nameController.clear();
              },
              child: const Text('Create'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Expanded(
          child: playlists.isEmpty
              ? const Center(child: Text('No playlists created yet.'))
              : ListView.builder(
                  itemCount: playlists.length,
                  itemBuilder: (context, idx) {
                    final pl = playlists[idx];
                    return ListTile(
                      title: Text(pl.name),
                      subtitle: Text('${pl.trackIds.length} tracks'),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _HistoryView extends StatelessWidget {
  const _HistoryView({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final entries = controller.historyEntries;
    final byId = {for (final t in controller.tracks) t.id: t};
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Listening History', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 14),
        Expanded(
          child: entries.isEmpty
              ? const Center(child: Text('No listening history recorded yet.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, idx) {
                    final e = entries[idx];
                    final track = byId[e.trackId];
                    return ListTile(
                      title: Text(track?.title ?? e.trackId),
                      subtitle: Text(track?.artist ?? 'Played track'),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
