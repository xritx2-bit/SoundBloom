import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soundbloom_desktop/main.dart';

void main() {
  testWidgets('Desktop shell renders navigation, player bar, and switches views',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const SoundBloomApp());
    await tester.pumpAndSettle();

    expect(find.text('SoundBloom'), findsOneWidget);
    expect(find.text('No Track Loaded'), findsOneWidget);
    expect(find.text('Home'), findsWidgets);

    // Navigate to Settings and toggle Low-Power Opaque mode
    await tester.tap(find.text('Settings').first);
    await tester.pumpAndSettle();
    expect(find.text('Low-Power Opaque Fallback'), findsOneWidget);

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

    // Toggle fullscreen with F11 and exit with Escape
    await tester.sendKeyEvent(LogicalKeyboardKey.f11);
    await tester.pumpAndSettle();
    expect(find.text('Immersive Mode Preview'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Immersive Mode Preview'), findsNothing);
  });
}
