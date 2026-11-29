import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('LiquidGlassSurface renders child and supports opaque fallback',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(brightness: Brightness.dark),
        home: const Scaffold(
          body: LiquidGlassSurface(
            child: Text('Glass Panel'),
          ),
        ),
      ),
    );
    expect(find.text('Glass Panel'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(
          brightness: Brightness.dark,
          tokens: SoundBloomGlassTokens.dark(lowPowerOpaqueMode: true),
        ),
        home: const Scaffold(
          body: LiquidGlassSurface(
            child: Text('Opaque Panel'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Opaque Panel'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('AnimatedPlayPauseIcon toggles semantics and morphs',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(brightness: Brightness.dark),
        home: const Scaffold(
          body: AnimatedPlayPauseIcon(isPlaying: false),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Play'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(brightness: Brightness.dark),
        home: const Scaffold(
          body: AnimatedPlayPauseIcon(isPlaying: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Pause'), findsOneWidget);
  });

  testWidgets('SoundBloomBrandMark renders approved logo semantics',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(brightness: Brightness.light),
        home: const Scaffold(
          body: SoundBloomBrandMark(size: 40),
        ),
      ),
    );
    expect(find.bySemanticsLabel('SoundBloom logo'), findsOneWidget);
  });
}
