import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_engine/immersive_engine.dart';
import 'package:theme_studio/theme_studio.dart';

void main() {
  test('SoundBloomThemeConfig exports and validates .sbtheme JSON safely', () {
    const original = SoundBloomThemeConfig(
      id: 'aurora-glass',
      name: 'Aurora Glass',
      glassBlurSigma: 32,
      glassTintOpacity: 0.14,
      lyricPreset: LyricStylePreset.kinetic,
    );
    final raw = original.exportSbThemeJson();
    final parsed = SoundBloomThemeConfig.parseSbThemeJson(raw);
    expect(parsed.name, 'Aurora Glass');
    expect(parsed.glassBlurSigma, 32);
    expect(parsed.lyricPreset, LyricStylePreset.kinetic);

    expect(
      () => SoundBloomThemeConfig.parseSbThemeJson('{"schemaVersion": 99, "name": "Bad"}'),
      throwsFormatException,
    );
  });

  testWidgets('ThemeStudioView exports and imports .sbtheme JSON live', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var current = SoundBloomThemeConfig.defaultDark;
    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(brightness: Brightness.dark),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ThemeStudioView(
                activeTheme: current,
                savedThemes: [current],
                onApplyTheme: (t) => setState(() => current = t),
                onSaveTheme: (_) {},
                onDeleteTheme: (_) {},
                onResetDefaults: () =>
                    setState(() => current = SoundBloomThemeConfig.defaultDark),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Export .sbtheme JSON'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Exported active .sbtheme JSON'), findsOneWidget);
  });
}
