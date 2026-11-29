import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:soundbloom_desktop/main.dart';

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
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('HiRes Sine 96k'), findsOneWidget);

    // Navigate to Settings and toggle Low-Power Opaque mode
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    expect(find.text('Low-Power Opaque Fallback'), findsOneWidget);
    expect(find.text('WASAPI Exclusive Mode'), findsOneWidget);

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
    expect(find.text('No Synchronized Lyrics'), findsOneWidget);

    // Navigate to Audio Studio & Theme Studio
    await tester.tap(find.text('Audio Studio').first);
    await tester.pumpAndSettle();
    expect(find.text('10-Band GEQ'), findsOneWidget);

    await tester.tap(find.text('Theme Studio').first);
    await tester.pumpAndSettle();
    expect(find.text('Export .sbtheme JSON'), findsOneWidget);

    // Toggle fullscreen with F11 (Aurora animation runs continuously) and exit with Escape
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('No Lyrics Available'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('No Lyrics Available'), findsNothing);
  });
}
