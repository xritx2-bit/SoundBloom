import 'package:audio_studio/audio_studio.dart';
import 'package:design_system/design_system.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('AudioStudioView updates DSP config, imports AutoEQ, and warns when Bit-Perfect active',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    DspChainConfig current = BuiltInEqPresets.all.first.config;
    var bitPerfect = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(brightness: Brightness.dark),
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
    expect(find.text('Enable DSP'), findsOneWidget);

    await tester.tap(find.text('Enable DSP'));
    await tester.pumpAndSettle();
    expect(bitPerfect, isFalse);

    // Expand advanced equalizer controls (chart, preamp, AutoEQ import)
    await tester.scrollUntilVisible(
      find.text('Advanced equalizer'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Advanced equalizer'));
    await tester.pumpAndSettle();
    expect(find.byType(FrequencyResponseChart), findsOneWidget);

    // Import AutoEQ text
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
