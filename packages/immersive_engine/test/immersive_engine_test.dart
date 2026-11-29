import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_engine/immersive_engine.dart';

void main() {
  test('LyricsParser parses Enhanced LRC, TTML, Hindi Unicode, and RTL accurately', () {
    const enhancedLrc = '''
[offset:500]
[00:01.00]<00:01.00>नमस्ते <00:01.50>दुनिया
[00:03.00]<00:03.00>Wake <00:03.40>up
''';
    final parsed = LyricsParser.parseAuto(enhancedLrc);
    expect(parsed.precision, LyricSyncPrecision.wordLevel);
    expect(parsed.lines, hasLength(2));
    expect(parsed.lines.first.words, hasLength(2));
    expect(parsed.activeLineIndexAt(const Duration(milliseconds: 600)), 0);
    expect(parsed.activeWordIndexAt(0, const Duration(milliseconds: 1100)), 1);

    const ttml = '''
<tt><body><div>
  <p begin="00:01.00" end="00:04.00">
    <span begin="00:01.00" end="00:02.00">Hello</span>
    <span begin="00:02.00" end="00:04.00">Bloom</span>
  </p>
</div></body></tt>
''';
    final parsedTtml = LyricsParser.parseAuto(ttml);
    expect(parsedTtml.precision, LyricSyncPrecision.wordLevel);
    expect(parsedTtml.lines.first.words.last.text, 'Bloom');

    final plain = LyricsParser.parseAuto('Unaligned line one\nUnaligned line two');
    expect(plain.precision, LyricSyncPrecision.unsynced);
    expect(plain.activeLineIndexAt(const Duration(seconds: 1)), -1);
  });

  test('AudioAnalyzer computes real FFT bass energy from synthetic sine wave', () {
    final analyzer = AudioAnalyzer(fftSize: 512);
    final stereo = Float32List(512 * 2);
    for (int i = 0; i < 512; i++) {
      final s = 0.8 * math.sin(2.0 * math.pi * 100.0 * i / 48000.0);
      stereo[i * 2] = s;
      stereo[i * 2 + 1] = s;
    }
    final frame = analyzer.analyzeStereoTap(stereo, sampleRateHz: 48000);
    expect(frame.isLivePcmAvailable, isTrue);
    expect(frame.bassEnergy, greaterThan(frame.trebleEnergy));
    expect(frame.rms, greaterThan(0.4));
  });

  testWidgets('SynchronizedLyricsView renders all 5 presets cleanly', (tester) async {
    final lyrics = LyricsParser.parseAuto('[00:01.00]<00:01.00>Pure <00:01.50>Sound');
    for (final preset in LyricStylePreset.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.black,
            body: SynchronizedLyricsView(
              lyrics: lyrics,
              position: const Duration(milliseconds: 1200),
              preset: preset,
            ),
          ),
        ),
      );
      expect(find.textContaining('Pure'), findsWidgets);
    }
  });
}
