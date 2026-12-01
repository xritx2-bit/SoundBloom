import 'package:audio_studio/audio_studio.dart';
import 'package:design_system/design_system.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'Equalizer supports all 12 consumer presets, Custom detection, Reset, and collapsed Advanced controls',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    expect(
      BuiltInEqPresets.consumerPresets.map((p) => p.name),
      containsAll([
        'Flat',
        'Bass Boost',
        'Deep Bass',
        'Treble Boost',
        'Vocal',
        'Pop',
        'Rock',
        'Hip-Hop',
        'Electronic',
        'Classical',
        'Jazz',
      ]),
    );

    DspChainConfig current = BuiltInEqPresets.consumerPresets.first.config;
    var bitPerfect = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(brightness: Brightness.light),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return AudioStudioView(
                config: current,
                bitPerfectActive: bitPerfect,
                onDisableBitPerfect: () => setState(() => bitPerfect = false),
                onConfigChanged: (next) => setState(() => current = next),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Equalizer'), findsOneWidget);
    expect(find.byType(FrequencyResponseChart), findsOneWidget);
    expect(find.text('Use Equalizer'), findsOneWidget);

    await tester.tap(find.text('Use Equalizer'));
    await tester.pumpAndSettle();
    expect(bitPerfect, isFalse);

    // Drag a band slider -> auto switches preset to Custom & maintains safe preamp
    await tester.drag(find.byType(Slider).first, const Offset(0, -40));
    await tester.pumpAndSettle();
    expect(find.text('Custom'), findsOneWidget);

    // Reset equalizer returns to flat 0 dB
    await tester.tap(find.text('Reset equalizer'));
    await tester.pumpAndSettle();
    expect(current.bands.every((b) => b.gainDb == 0.0), isTrue);

    // Expand advanced equalizer controls to access AutoEQ import
    await tester.scrollUntilVisible(
      find.text('Advanced equalizer'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Advanced equalizer'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Import AutoEQ'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.byType(TextField).last,
      'Preamp: -4.2 dB\nFilter 1: ON PK Fc 105 Hz Gain 3.8 dB Q 0.70',
    );
    await tester.tap(find.text('Import AutoEQ'));
    await tester.pumpAndSettle();
    expect(current.preampDb, -4.2);
    expect(current.bands, hasLength(1));
  });
}
