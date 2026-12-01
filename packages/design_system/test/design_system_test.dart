import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('All 4 built-in themes and Liquid Glass blur/opaque fallback work',
      (tester) async {
    final softLight = SoundBloomGlassTokens.softLight();
    expect(softLight.mainBackground, const Color(0xFFF7F6F2));
    expect(softLight.isGlassSurface, isFalse);

    final midnight = SoundBloomGlassTokens.midnightMinimal();
    expect(midnight.mainBackground, const Color(0xFF121212));

    final amoled = SoundBloomGlassTokens.amoled();
    expect(amoled.mainBackground, const Color(0xFF000000));
    expect(amoled.shadowAlpha, 0.0);

    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(
          brightness: Brightness.dark,
          tokens: SoundBloomGlassTokens.liquidGlass(),
        ),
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
          tokens: SoundBloomGlassTokens.liquidGlass(lowPowerOpaqueMode: true),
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
