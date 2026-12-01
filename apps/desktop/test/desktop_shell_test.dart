import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_engine/immersive_engine.dart';
import 'package:path/path.dart' as p;
import 'package:playback_state/playback_state.dart';
import 'package:soundbloom_desktop/main.dart';
import 'package:soundbloom_desktop/src/shell_state.dart';

class _TestBackgroundAdapter implements PlatformBackgroundAdapter {
  void Function(MediaRemoteEvent event)? onRemoteCommand;
  void Function(BackgroundWindowState state)? onWindowStateChanged;
  Future<void> Function()? onExitRequested;
  MediaSessionSnapshot? lastSnapshot;
  int hideCount = 0;

  @override
  Future<void> initialize({
    required BackgroundPlaybackConfig config,
    required void Function(MediaRemoteEvent event) onRemoteCommand,
    required void Function(BackgroundWindowState state) onWindowStateChanged,
    required Future<void> Function() onExitRequested,
  }) async {
    this.onRemoteCommand = onRemoteCommand;
    this.onWindowStateChanged = onWindowStateChanged;
    this.onExitRequested = onExitRequested;
  }

  @override
  Future<void> updateConfig(BackgroundPlaybackConfig config) async {}

  @override
  Future<void> publishMediaSession(MediaSessionSnapshot? snapshot) async {
    lastSnapshot = snapshot;
  }

  @override
  Future<void> showMainWindow() async {
    onWindowStateChanged?.call(const BackgroundWindowState());
  }

  @override
  Future<void> hideToTray() async {
    hideCount++;
    onWindowStateChanged?.call(
      const BackgroundWindowState(
        isWindowVisible: false,
        isMinimized: true,
        isHiddenToTray: true,
      ),
    );
  }

  @override
  Future<void> requestCleanQuit() async {
    await onExitRequested?.call();
  }

  @override
  void dispose() {}
}

void main() {
  testWidgets(
      'Desktop shell renders navigation, player bar, scans real test-media, and switches views',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SoundBloomApp(inMemoryStorage: true));
    await tester.pumpAndSettle();

    expect(find.text('SoundBloom'), findsOneWidget);
    expect(find.text('No Track Loaded'), findsOneWidget);
    expect(find.text('Home'), findsWidgets);

    // Navigate to Library and scan real test-media directory
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    final testMediaPath =
        p.normalize(p.join(Directory.current.path, '..', '..', 'test-media'));
    await tester.enterText(find.byType(TextField).last, testMediaPath);
    await tester.tap(find.text('Scan Folder'));
    await tester.pump();
    await tester.runAsync(() async {
      for (int i = 0; i < 40; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (find.textContaining('Imported ').evaluate().isNotEmpty) break;
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Imported '), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('HiRes Sine 96k'),
      120,
      scrollable: find.descendant(
        of: find.byKey(const Key('library_track_list')),
        matching: find.byWidgetPredicate((widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down),
      ).first,
    );
    expect(find.text('HiRes Sine 96k'), findsOneWidget);

    // Navigate to Settings and verify redesigned sections + Low-Power Opaque mode
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Low-Power Opaque Fallback'),
      180,
      scrollable: find.descendant(
        of: find.byKey(const Key('settings_list_view')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Low-Power Opaque Fallback'), findsOneWidget);
    expect(find.text('Advanced audio output'), findsOneWidget);

    await tester.tap(find.text('Low-Power Opaque Fallback'));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);

    // Switch right inspector panel tabs via shortcuts (Ctrl+Q, Ctrl+L)
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('Playback Queue Empty'), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('No Track Playing'), findsOneWidget);

    // Navigate to Equalizer & Theme Studio
    await tester.tap(find.text('Equalizer').first);
    await tester.pumpAndSettle();
    expect(find.text('Equalizer'), findsWidgets);
    expect(find.text('Flat'), findsOneWidget);

    await tester.tap(find.text('Theme Studio').first);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Theme Studio'), findsWidgets);

    // Toggle fullscreen Now Playing with F11, switch to Lyrics Focus, and exit with Escape
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Artwork'), findsOneWidget);
    await tester.tap(find.text('Lyrics').last);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('No lyrics available'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('No lyrics available'), findsNothing);
  });

  testWidgets(
      'Background playback suspends Liquid Glass & visual effects when hidden/minimized and restores immediately',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _TestBackgroundAdapter();
    await tester.pumpWidget(
      SoundBloomApp(inMemoryStorage: true, backgroundAdapter: adapter),
    );
    await tester.pumpAndSettle();

    // Soft Light is default; switch to Liquid Glass so translucent BackdropFilter is active
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liquid Glass').first);
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsWidgets);

    // Verify Background Playback settings controls render cleanly (zero Aurora mentions)
    await tester.scrollUntilVisible(
      find.text('Close Button Minimizes to Tray'),
      180,
      scrollable: find.descendant(
        of: find.byKey(const Key('settings_list_view')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('Minimize to System Tray'), findsOneWidget);
    expect(find.text('Close Button Minimizes to Tray'), findsOneWidget);
    expect(find.text('Suspend Visual Effects in Background'), findsOneWidget);

    // Hide to tray in shell -> BackdropFilter suspends; showMainWindow -> restores
    await adapter.hideToTray();
    await tester.pump();
    expect(adapter.hideCount, 1);
    expect(find.byType(BackdropFilter), findsNothing);

    await adapter.showMainWindow();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(BackdropFilter), findsWidgets);

    // Open fullscreen Now Playing -> SoundBloomVisualEffectCanvas suspends & restores cleanly
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(SoundBloomVisualEffectCanvas), findsOneWidget);

    await adapter.hideToTray();
    await tester.pump();
    expect(find.byType(SoundBloomVisualEffectCanvas), findsNothing);

    await adapter.showMainWindow();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(SoundBloomVisualEffectCanvas), findsOneWidget);
  });

  test('ShellController remote media commands control seek, config, and preserve DSP in background', () async {
    final adapter = _TestBackgroundAdapter();
    final controller = SoundBloomShellController(
      inMemoryStorage: true,
      backgroundAdapter: adapter,
    );
    addTearDown(controller.dispose);

    controller.setOutputMode(exclusive: true, bitPerfect: true);
    await controller.setCloseToTray(true);
    expect(controller.backgroundConfig.closeToTray, isTrue);

    controller.updateBackgroundWindowState(
      const BackgroundWindowState(
        isWindowVisible: false,
        isMinimized: true,
        isHiddenToTray: true,
      ),
    );
    expect(controller.isVisualRenderingSuspended, isTrue);
    expect(controller.exclusiveRequested, isTrue);
    expect(controller.bitPerfectRequested, isTrue);

    await controller.handleMediaCommand(
      const MediaRemoteEvent(
        command: MediaRemoteCommand.seek,
        seekPosition: Duration(seconds: 12),
      ),
    );
    expect(controller.position, const Duration(seconds: 12));
  });
}
