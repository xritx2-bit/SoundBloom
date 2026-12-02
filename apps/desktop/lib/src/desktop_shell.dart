import 'dart:io';

import 'package:app_core/app_core.dart';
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
    final dest = controller.destination;

    return LiquidGlassSurface(
      padding: const EdgeInsets.all(24),
      child: switch (dest) {
        NavDestination.settings => _SettingsView(controller: controller),
        NavDestination.equalizer => AudioStudioView(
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
            initialDraft: controller.themeDraft,
            onSaveDraft: controller.saveThemeDraft,
            onApplyTheme: controller.applyTheme,
            onSaveTheme: controller.saveTheme,
            onDeleteTheme: controller.deleteTheme,
            onResetDefaults: controller.resetDefaultTheme,
            workshopListings: controller.workshopListings,
            workshopBusy: controller.workshopBusy,
            workshopAuthEmail: controller.workshopAuthEmail,
            workshopBackendUrl: controller.workshopBackendUrl,
            workshopStatusMessage: controller.workshopStatusMessage,
            favoriteThemeIds: controller.favoriteThemeIds,
            followedCreatorIds: controller.followedCreatorIds,
            onToggleFavoriteTheme: controller.toggleFavoriteWorkshopTheme,
            onToggleFollowCreator: controller.toggleFollowCreator,
            onRefreshWorkshop: controller.refreshWorkshop,
            onPublishToWorkshop: controller.publishActiveThemeToWorkshop,
            onDownloadWorkshopTheme: controller.downloadWorkshopTheme,
            onSubmitReview: controller.submitWorkshopReview,
            onReportTheme: controller.reportWorkshopTheme,
            onWorkshopLogin: controller.workshopLogin,
            onWorkshopRegister: controller.workshopRegister,
            onWorkshopLogout: controller.workshopLogout,
            onImportThemeFile: controller.pickAndImportThemeFile,
            onExportThemeFile: controller.exportThemeToFile,
          ),
        NavDestination.home => _HomeView(controller: controller),
        NavDestination.discover => _DiscoverView(controller: controller),
        NavDestination.playlists => _PlaylistsView(controller: controller),
        NavDestination.downloads => _DownloadsView(controller: controller),
        NavDestination.history => _HistoryView(controller: controller),
        NavDestination.search => _GlobalSearchView(
            controller: controller,
          ),
        NavDestination.library ||
        NavDestination.likedSongs =>
          _LibraryTracksView(
            controller: controller,
            folderController: _folderController,
            likedOnly: dest == NavDestination.likedSongs,
          ),
      },
    );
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

class _SettingsView extends StatelessWidget {
  const _SettingsView({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    return ListView(
      key: const Key('settings_list_view'),
      children: [
        Text('Settings', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 16),
        Text('Appearance', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final presetTheme in SoundBloomThemeConfig.builtInThemes)
              ChoiceChip(
                label: Text(presetTheme.name),
                selected: controller.activeTheme.preset == presetTheme.preset &&
                    !controller.matchSystemAppearance,
                onSelected: (_) {
                  controller.setMatchSystemAppearance(false);
                  controller.applyTheme(presetTheme);
                },
              ),
          ],
        ),
        SwitchListTile(
          title: const Text('Match System Theme (Light / Dark)'),
          subtitle: const Text(
            'Automatically switches between Soft Light and Midnight Minimal with Windows theme',
          ),
          value: controller.matchSystemAppearance,
          onChanged: (val) => controller.setMatchSystemAppearance(
            val,
            systemBrightness:
                WidgetsBinding.instance.platformDispatcher.platformBrightness,
          ),
        ),
        ListTile(
          title: const Text('Customize Look & Feel'),
          subtitle: Text(
            'Active theme: ${controller.activeTheme.name} • Open Theme Studio to customize colors, effects, and lyrics',
          ),
          trailing: FilledButton.tonal(
            onPressed: () =>
                controller.selectDestination(NavDestination.themeStudio),
            child: const Text('Theme Studio'),
          ),
        ),
        const Divider(height: 28),
        Text('Visual Effects & Lyrics', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        ListTile(
          title: const Text('Now Playing Layout'),
          trailing: DropdownButton<NowPlayingLayout>(
            value: controller.nowPlayingLayout,
            items: [
              for (final layout in NowPlayingLayout.values)
                DropdownMenuItem(value: layout, child: Text(layout.label)),
            ],
            onChanged: (v) {
              if (v != null) controller.selectNowPlayingLayout(v);
            },
          ),
        ),
        ListTile(
          title: const Text('Music-Reactive Effect'),
          trailing: DropdownButton<MusicReactiveEffect>(
            value: controller.visualEffect,
            items: [
              for (final eff in MusicReactiveEffect.values)
                DropdownMenuItem(value: eff, child: Text(eff.label)),
            ],
            onChanged: (v) {
              if (v != null) controller.selectVisualEffect(v);
            },
          ),
        ),
        ListTile(
          title: const Text('Album Artwork Effect'),
          trailing: DropdownButton<ArtworkEffect>(
            value: controller.artworkEffect,
            items: [
              for (final artEff in ArtworkEffect.values)
                DropdownMenuItem(value: artEff, child: Text(artEff.label)),
            ],
            onChanged: (v) {
              if (v != null) controller.selectArtworkEffect(v);
            },
          ),
        ),
        ListTile(
          title: const Text('Lyrics Animation Style'),
          trailing: DropdownButton<LyricStylePreset>(
            value: controller.lyricPreset,
            items: [
              for (final lp in LyricStylePreset.values)
                DropdownMenuItem(value: lp, child: Text(lp.label)),
            ],
            onChanged: (v) {
              if (v != null) controller.selectLyricPreset(v);
            },
          ),
        ),
        const Divider(height: 28),
        Text('Audio Output', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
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
        ListTile(
          title: const Text('Audio Devices'),
          subtitle: Text(
            controller.isNativeAudioLoaded
                ? 'High-resolution WASAPI audio engine active'
                : 'Standard audio output mode',
          ),
          trailing: TextButton(
            onPressed: controller.refreshOutputDevices,
            child: const Text('Refresh Devices'),
          ),
        ),
        ExpansionTile(
          title: const Text('Advanced audio output'),
          subtitle: Text(
            'Optional exclusive hardware & bit-perfect playback settings',
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.secondaryText),
          ),
          children: [
            SwitchListTile(
              title: const Text('WASAPI Exclusive Mode'),
              subtitle: const Text(
                'Requests exclusive hardware control; other apps may be muted on the selected device.',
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
                'Bypasses equalizer, digital volume, and resampling when supported by the output device.',
              ),
              value: controller.bitPerfectRequested,
              onChanged: (val) => controller.setOutputMode(
                exclusive: val ? true : controller.exclusiveRequested,
                bitPerfect: val,
              ),
            ),
          ],
        ),
        const Divider(height: 28),
        Text('Accessibility & Performance', style: theme.textTheme.titleLarge),
        SwitchListTile(
          title: const Text('Low-Power Opaque Fallback'),
          subtitle: const Text(
            'Reduces visual blur shaders for maximum battery efficiency',
          ),
          value: controller.lowPowerMode,
          onChanged: controller.setLowPowerMode,
        ),
        SwitchListTile(
          title: const Text('Reduced Motion'),
          subtitle: const Text('Minimizes interface transitions and animated motion'),
          value: controller.reducedMotion,
          onChanged: controller.setReducedMotion,
        ),
        SwitchListTile(
          title: const Text('High Contrast Mode'),
          subtitle: const Text(
            'Increases surface contrast and disables translucent glass overlays',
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
            'Hides window to the notification area while music continues playing uninterrupted',
          ),
          value: controller.backgroundConfig.minimizeToTray,
          onChanged: controller.setMinimizeToTray,
        ),
        SwitchListTile(
          title: const Text('Close Button Minimizes to Tray'),
          subtitle: const Text(
            'Clicking close hides SoundBloom to the tray instead of stopping music',
          ),
          value: controller.backgroundConfig.closeToTray,
          onChanged: controller.setCloseToTray,
        ),
        SwitchListTile(
          title: const Text('Suspend Visual Effects in Background'),
          subtitle: const Text(
            'Pauses background visual effects and shaders when minimized while playback continues cleanly',
          ),
          value: controller.backgroundConfig.suspendVisualsWhenHidden,
          onChanged: controller.setSuspendVisualsWhenHidden,
        ),
        SwitchListTile(
          title: const Text('Pause When Headphones Disconnect'),
          subtitle: const Text(
            'Automatically pauses playback when wired headphones or audio output disconnect',
          ),
          value: controller.backgroundConfig.pauseOnHeadphonesDisconnected,
          onChanged: controller.setPauseOnHeadphonesDisconnected,
        ),
        ListTile(
          title: const Text('Window & Tray Controls'),
          subtitle: Text(
            controller.isVisualRenderingSuspended
                ? 'Background visuals paused (audio playback active)'
                : 'Foreground rendering active • System media controls enabled',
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
        const Divider(height: 28),
        ListTile(
          title: const Text('Personal Media Server (OpenSubsonic / Navidrome)'),
          subtitle: Text(
            controller.openSubsonicUrl.isEmpty
                ? 'Not configured'
                : 'Connected: ${controller.openSubsonicUrl}',
          ),
          trailing: FilledButton.tonal(
            onPressed: () {
              showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Configure OpenSubsonic'),
                  content: _OpenSubsonicSettingsSection(controller: controller),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              );
            },
            child: const Text('Configure'),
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
    final cfg = controller.activeTheme;
    final track = controller.currentTrack;
    return ImmersiveFullscreenView(
      track: track,
      position: controller.position,
      duration: controller.duration,
      isPlaying: controller.isPlaying,
      lyrics: controller.currentLyrics,
      layout: controller.nowPlayingLayout,
      lyricPreset: controller.lyricPreset,
      visualEffectConfig: cfg.toVisualEffectConfig(),
      artworkEffectConfig: cfg.toArtworkEffectConfig(),
      analysis: controller.analysisFrame,
      isLiked: track?.isLiked ?? false,
      shuffleEnabled: controller.shuffle,
      repeatLabel: controller.repeat.name,
      lyricFontScale: cfg.lyricFontScale,
      lyricLineSpacing: cfg.lyricLineSpacing,
      lyricAlignment: cfg.lyricAlignment,
      lyricHighlightHex: cfg.lyricHighlightHex,
      lyricSoftFocusBlur: cfg.lyricSoftFocusBlur,
      lyricManualOffset: controller.lyricManualOffset,
      lyricsLoading: controller.lyricsLoading,
      onTogglePlayPause: controller.togglePlayPause,
      onNext: controller.nextTrack,
      onPrevious: controller.previousTrack,
      onExitFullscreen: controller.exitFullscreen,
      onSelectPreset: controller.selectLyricPreset,
      onSelectLayout: controller.selectNowPlayingLayout,
      onSelectEffect: controller.selectVisualEffect,
      onSeek: controller.seek,
      onToggleLike: track == null ? null : () => controller.toggleLike(track),
      onToggleShuffle: controller.toggleShuffle,
      onCycleRepeat: controller.cycleRepeat,
      onOpenQueue: () {
        controller.exitFullscreen();
        controller.selectRightTab(RightPanelTab.queue);
      },
      onAddLocalLyrics: () => _showFullscreenLyricsEditor(context, controller),
      onFindOnlineLyrics: controller.findLyricsOnlineForCurrentTrack,
      onRetryOnlineLyrics: controller.retryOnlineLyricsLookup,
      onEditLocalLyrics: () => _showFullscreenLyricsEditor(context, controller),
      onReplaceLocalLyrics: controller.pickAndImportLyricsFile,
      onRemoveLocalLyrics: controller.removeCurrentTrackLyrics,
      onAdjustLyricsTiming: () => _showFullscreenTimingDialog(context, controller),
      reducedMotion: controller.reducedMotion,
      lowPowerMode: controller.effectiveLowPowerMode,
      suspendVisuals: controller.isVisualRenderingSuspended,
    );
  }
}

Future<void> _showFullscreenLyricsEditor(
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
        title: const Text('Edit Track Lyrics'),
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

Future<void> _showFullscreenTimingDialog(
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
            Text('Offset: ${(offsetMs / 1000).toStringAsFixed(2)}s'),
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

class _GlobalSearchView extends StatefulWidget {
  const _GlobalSearchView({
    required this.controller,
  });

  final SoundBloomShellController controller;

  @override
  State<_GlobalSearchView> createState() => _GlobalSearchViewState();
}

class _GlobalSearchViewState extends State<_GlobalSearchView> {
  late final TextEditingController _queryController;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController(
      text: widget.controller.searchQuery,
    );
  }

  @override
  void dispose() {
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submitSearch() {
    final q = _queryController.text.trim();
    widget.controller.updateSearchQuery(q);
    widget.controller.runGlobalSearch(q);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    final localItems = widget.controller.filteredTracks;
    final remoteItems =
        widget.controller.remoteSearchResult?.tracks ?? const [];
    final errors = widget.controller.remoteSearchResult?.providerErrors ??
        const <String, String>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Global Search', style: theme.textTheme.headlineMedium),
            ),
            if (widget.controller.isSearchingRemote)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _queryController,
                focusNode: _focusNode,
                onChanged: widget.controller.updateSearchQuery,
                onSubmitted: (_) => _submitSearch(),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Search tracks, artists, radio stations, or OpenSubsonic...',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: widget.controller.isSearchingRemote ? null : _submitSearch,
              child: const Text('Search Global'),
            ),
          ],
        ),
        if (widget.controller.statusMessage != null) ...[
          const SizedBox(height: 8),
          Text(widget.controller.statusMessage!, style: theme.textTheme.bodySmall),
        ],
        if (errors.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Provider notes: ${errors.entries.map((e) => '${e.key}: ${e.value}').join(' | ')}',
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 14),
        Expanded(
          child: ListView(
            children: [
              Text(
                'Local Library Matches (${localItems.length})',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              if (localItems.isEmpty)
                Text('No matching local tracks.', style: theme.textTheme.bodySmall)
              else
                for (int i = 0; i < localItems.take(20).length; i++)
                  ListTile(
                    dense: true,
                    title: Text(localItems[i].title),
                    subtitle: Text(
                      '${localItems[i].artist} • ${localItems[i].format.formattedSummary}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Add to queue',
                      onPressed: () =>
                          widget.controller.addToQueue(localItems[i]),
                      icon: const TechnicalIcon(TechnicalIconName.queue, size: 16),
                    ),
                    onTap: () => widget.controller.playFromList(localItems, i),
                  ),
              const Divider(height: 24),
              Text(
                'Global Streaming & Radio (${remoteItems.length})',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              if (remoteItems.isEmpty)
                Text(
                  'Enter a query and press "Search Global" to search Audius, Radio Browser, and OpenSubsonic.',
                  style: theme.textTheme.bodySmall,
                )
              else
                for (int i = 0; i < remoteItems.length; i++)
                  ListTile(
                    dense: true,
                    leading: TechnicalIcon(
                      TechnicalIconName.play,
                      size: 16,
                      color: widget.controller.currentTrack?.id ==
                              remoteItems[i].id
                          ? tokens.iceBlueAccent
                          : null,
                    ),
                    title: Text(remoteItems[i].title),
                    subtitle: Text(
                      '${remoteItems[i].artist} • ${remoteItems[i].providerId} • ${remoteItems[i].format.formattedSummary}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.controller.canDownloadOffline(remoteItems[i]))
                          IconButton(
                            tooltip: 'Download for offline listening',
                            onPressed: () => widget.controller
                                .downloadTrackForOffline(remoteItems[i]),
                            icon: const TechnicalIcon(
                              TechnicalIconName.download,
                              size: 16,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Add to queue',
                          onPressed: () =>
                              widget.controller.addToQueue(remoteItems[i]),
                          icon: const TechnicalIcon(
                            TechnicalIconName.queue,
                            size: 16,
                          ),
                        ),
                      ],
                    ),
                    onTap: () => widget.controller.playFromList(remoteItems, i),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OpenSubsonicSettingsSection extends StatefulWidget {
  const _OpenSubsonicSettingsSection({required this.controller});
  final SoundBloomShellController controller;

  @override
  State<_OpenSubsonicSettingsSection> createState() =>
      _OpenSubsonicSettingsSectionState();
}

class _OpenSubsonicSettingsSectionState
    extends State<_OpenSubsonicSettingsSection> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _userCtrl;
  final TextEditingController _passCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.controller.openSubsonicUrl);
    _userCtrl = TextEditingController(text: widget.controller.openSubsonicUser);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Personal Media Server (OpenSubsonic / Navidrome)',
            style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SizedBox(
              width: 260,
              child: TextField(
                controller: _urlCtrl,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Server URL',
                  hintText: 'https://music.example.com',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            SizedBox(
              width: 160,
              child: TextField(
                controller: _userCtrl,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Username',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            SizedBox(
              width: 160,
              child: TextField(
                controller: _passCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            FilledButton.tonal(
              onPressed: () => widget.controller.configureOpenSubsonic(
                _urlCtrl.text,
                _userCtrl.text,
                _passCtrl.text,
              ),
              child: const Text('Save & Connect'),
            ),
          ],
        ),
      ],
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    final tracks = controller.tracks;
    final mixes = controller.mixes;
    final historyById = {for (final t in tracks) t.id: t};
    final recentTracks = controller.historyEntries
        .map((e) => historyById[e.trackId])
        .whereType<Track>()
        .toList(growable: false);

    // Group distinct artists and albums from library + trending
    final pool = <Track>[...tracks, ...controller.trendingTracks];
    final artists = <String, List<Track>>{};
    final albums = <String, List<Track>>{};
    for (final t in pool) {
      if (t.artist.trim().isNotEmpty && t.artist != 'Unknown Artist') {
        artists.putIfAbsent(t.artist, () => <Track>[]).add(t);
      }
      if (t.album.trim().isNotEmpty && t.album != 'Unknown Album') {
        albums.putIfAbsent('${t.album}::${t.artist}', () => <Track>[]).add(t);
      }
    }
    final recentlyAdded = tracks.reversed.take(10).toList(growable: false);
    final playlists = controller.playlists;

    return ListView(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Home', style: theme.textTheme.headlineMedium),
                  Text(
                    'Music in its purest form — your library, mixes, and global discovery.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: () =>
                      controller.selectDestination(NavDestination.search),
                  child: const Text('Search Music'),
                ),
                OutlinedButton(
                  onPressed: controller.toggleFullscreen,
                  child: const Text('Now Playing'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),

        if (recentTracks.isNotEmpty) ...[
          Text('Recently Played', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          _ArtworkTrackStrip(
            tracks: recentTracks.take(12).toList(growable: false),
            controller: controller,
          ),
          const SizedBox(height: 18),
        ],

        if (mixes.isNotEmpty) ...[
          Text('Made For You', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final mix in mixes)
                SizedBox(
                  width: 240,
                  child: LiquidGlassSurface(
                    enableHoverLift: true,
                    padding: const EdgeInsets.all(14),
                    onTap: mix.tracks.isEmpty
                        ? null
                        : () => controller.playFromList(mix.tracks, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mix.title, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          '${mix.tracks.length} songs • ${mix.subtitle}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],

        Row(
          children: [
            Expanded(
              child: Text('Trending Music', style: theme.textTheme.titleLarge),
            ),
            if (controller.isLoadingTrending)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in const [
              'Global',
              'Hindi',
              'Punjabi',
              'Tamil',
              'Telugu',
              'Spanish',
              'Arabic',
              'Japanese',
              'Korean',
              'French',
              'Lo-Fi',
              'Classical',
            ])
              ChoiceChip(
                label: Text(tag),
                selected: controller.trendingTag == tag,
                onSelected: (_) => controller.loadGlobalTrending(tag: tag),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (controller.trendingTracks.isEmpty)
          Text(
            'Select a region or genre chip above to load live trending tracks and stations.',
            style: theme.textTheme.bodySmall,
          )
        else
          _ArtworkTrackStrip(
            tracks: controller.trendingTracks.take(12).toList(growable: false),
            controller: controller,
          ),
        const SizedBox(height: 18),

        if (recentlyAdded.isNotEmpty) ...[
          Text('Recently Added', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          _ArtworkTrackStrip(tracks: recentlyAdded, controller: controller),
          const SizedBox(height: 18),
        ],

        if (artists.isNotEmpty) ...[
          Text('Favorite Artists', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final entry in artists.entries.take(12))
                ActionChip(
                  avatar: const Icon(Icons.person_outline, size: 16),
                  label: Text('${entry.key} (${entry.value.length})'),
                  onPressed: () =>
                      _showArtistDialog(context, controller, entry.key, entry.value),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],

        if (albums.isNotEmpty) ...[
          Text('Recommended Albums', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final entry in albums.entries.take(10))
                _AlbumCard(
                  albumName: entry.value.first.album,
                  artistName: entry.value.first.artist,
                  artworkUri: entry.value.first.artworkUri,
                  trackCount: entry.value.length,
                  borderColor: tokens.borderColor,
                  onTap: () => _showAlbumDialog(
                    context,
                    controller,
                    entry.value.first.album,
                    entry.value.first.artist,
                    entry.value,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
        ],

        if (playlists.isNotEmpty) ...[
          Text('Your Playlists', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final pl in playlists)
                ActionChip(
                  label: Text('${pl.name} (${pl.trackIds.length})'),
                  onPressed: () =>
                      controller.selectDestination(NavDestination.playlists),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ArtworkTrackStrip extends StatelessWidget {
  const _ArtworkTrackStrip({
    required this.tracks,
    required this.controller,
  });

  final List<Track> tracks;
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    return SizedBox(
      height: 168,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: tracks.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final t = tracks[i];
          final art = t.artworkUri;
          return SizedBox(
            width: 152,
            child: LiquidGlassSurface(
              enableHoverLift: true,
              padding: const EdgeInsets.all(10),
              onTap: () => controller.playFromList(tracks, i),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tokens.borderColor),
                      ),
                      child: _TrackArtworkImage(artworkUri: art),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontSize: 13),
                  ),
                  Text(
                    t.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({
    required this.albumName,
    required this.artistName,
    required this.artworkUri,
    required this.trackCount,
    required this.borderColor,
    required this.onTap,
  });

  final String albumName;
  final String artistName;
  final String? artworkUri;
  final int trackCount;
  final Color borderColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 170,
      height: 186,
      child: LiquidGlassSurface(
        enableHoverLift: true,
        padding: const EdgeInsets.all(10),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor),
                ),
                child: _TrackArtworkImage(artworkUri: artworkUri),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              albumName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(fontSize: 13),
            ),
            Text(
              '$artistName • $trackCount tracks',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackArtworkImage extends StatelessWidget {
  const _TrackArtworkImage({required this.artworkUri});
  final String? artworkUri;

  @override
  Widget build(BuildContext context) {
    final art = artworkUri;
    if (art != null && art.startsWith('https://')) {
      return Image.network(
        art,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Center(child: SoundBloomBrandMark(size: 36)),
      );
    }
    if (art != null && File(art).existsSync()) {
      return Image.file(File(art), fit: BoxFit.cover);
    }
    return const Center(child: SoundBloomBrandMark(size: 36));
  }
}

void _showArtistDialog(
  BuildContext context,
  SoundBloomShellController controller,
  String artist,
  List<Track> artistTracks,
) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(artist),
      content: SizedBox(
        width: 480,
        height: 360,
        child: ListView.builder(
          itemCount: artistTracks.length,
          itemBuilder: (_, i) {
            final t = artistTracks[i];
            return ListTile(
              title: Text(t.title),
              subtitle: Text('${t.album} • ${t.format.formattedSummary}'),
              onTap: () {
                Navigator.of(ctx).pop();
                controller.playFromList(artistTracks, i);
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            controller.playFromList(artistTracks, 0);
          },
          child: const Text('Play All'),
        ),
      ],
    ),
  );
}

void _showAlbumDialog(
  BuildContext context,
  SoundBloomShellController controller,
  String album,
  String artist,
  List<Track> albumTracks,
) {
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('$album — $artist'),
      content: SizedBox(
        width: 480,
        height: 360,
        child: ListView.builder(
          itemCount: albumTracks.length,
          itemBuilder: (_, i) {
            final t = albumTracks[i];
            return ListTile(
              leading: Text('${t.trackNumber ?? i + 1}'),
              title: Text(t.title),
              subtitle: Text(t.format.formattedSummary),
              onTap: () {
                Navigator.of(ctx).pop();
                controller.playFromList(albumTracks, i);
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            controller.playFromList(albumTracks, 0);
          },
          child: const Text('Play Album'),
        ),
      ],
    ),
  );
}

class _DownloadsView extends StatelessWidget {
  const _DownloadsView({required this.controller});
  final SoundBloomShellController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = controller.offlineTracks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Downloads', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text(
          'Authorized tracks saved for offline listening without an internet connection.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        Expanded(
          child: items.isEmpty
              ? const Center(
                  child: Text(
                    'No offline downloads yet. Search global tracks and click Download.',
                  ),
                )
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final t = items[i];
                    return ListTile(
                      leading: const TechnicalIcon(TechnicalIconName.play, size: 18),
                      title: Text(t.title),
                      subtitle: Text('${t.artist} • ${t.format.formattedSummary}'),
                      trailing: IconButton(
                        tooltip: 'Remove download',
                        onPressed: () => controller.removeOfflineTrack(t),
                        icon: const Icon(Icons.delete_outline, size: 18),
                      ),
                      onTap: () => controller.playFromList(items, i),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
