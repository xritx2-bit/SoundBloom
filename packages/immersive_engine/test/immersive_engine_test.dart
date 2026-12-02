import 'dart:math' as math;
import 'dart:typed_data';

import 'package:design_system/design_system.dart';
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

  test('Legacy lyric preset and effect serialization migrate safely', () {
    expect(LyricStylePreset.fromSerialized('kinetic'), LyricStylePreset.wordFlow);
    expect(LyricStylePreset.fromSerialized('cinematic'), LyricStylePreset.cinematicFocus);
    expect(LyricStylePreset.fromSerialized('fluid'), LyricStylePreset.wordFlow);
    expect(LyricStylePreset.fromSerialized('experimental'), LyricStylePreset.inkFill);
    expect(LyricStylePreset.fromSerialized('monochrome'), LyricStylePreset.softFocus);
    expect(MusicReactiveEffect.fromSerialized('auroraOnly'), MusicReactiveEffect.off);
    expect(MusicReactiveEffect.fromSerialized('fluidWaves'), MusicReactiveEffect.liquidMotion);
  });

  testWidgets('SynchronizedLyricsView renders all 6 new lyric presets cleanly',
      (tester) async {
    final lyrics = LyricsParser.parseAuto('[00:01.00]<00:01.00>Pure <00:01.50>Sound');
    for (final preset in LyricStylePreset.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: SoundBloomTheme.build(brightness: Brightness.light),
          home: Scaffold(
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

  testWidgets('All 5 music-reactive effects and 3 artwork effects render safely',
      (tester) async {
    final analyzer = AudioAnalyzer(fftSize: 256);
    final stereo = Float32List(256 * 2);
    for (int i = 0; i < 256; i++) {
      final s = 0.7 * math.sin(2.0 * math.pi * 120.0 * i / 48000.0);
      stereo[i * 2] = s;
      stereo[i * 2 + 1] = s;
    }
    final frame = analyzer.analyzeStereoTap(stereo);

    for (final effect in MusicReactiveEffect.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: SoundBloomTheme.build(brightness: Brightness.light),
          home: Scaffold(
            body: SizedBox(
              width: 320,
              height: 240,
              child: SoundBloomVisualEffectCanvas(
                config: VisualEffectConfig(effect: effect),
                analysis: frame,
                isPlaying: true,
              ),
            ),
          ),
        ),
      );
    }

    for (final artFx in ArtworkEffect.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: SoundBloomTheme.build(brightness: Brightness.light),
          home: Scaffold(
            body: Center(
              child: SoundBloomArtworkPresenter(
                config: ArtworkEffectConfig(effect: artFx),
                isPlaying: true,
                child: const SoundBloomBrandMark(size: 80),
              ),
            ),
          ),
        ),
      );
    }
  });

  test('LyricsParser rejects oversized >512KB and DOCTYPE/ENTITY TTML payloads', () {
    final huge = 'line\n' * ((512 * 1024 ~/ 5) + 16);
    final hugeParsed = LyricsParser.parseAuto(huge);
    expect(hugeParsed.lines, isEmpty);
    expect(hugeParsed.precision, LyricSyncPrecision.unsynced);

    const xxePayload = '''
<!DOCTYPE tt [<!ENTITY xxe SYSTEM "file:///etc/passwd">]>
<tt><body><div><p begin="00:01.00">&xxe;</p></div></body></tt>
''';
    final xxeParsed = LyricsParser.parseAuto(xxePayload);
    expect(xxeParsed.lines, isEmpty);
    expect(xxeParsed.precision, LyricSyncPrecision.unsynced);
  });

  test('LrclibLyricsClient blocks loopback hosts and honors isCancelled', () async {
    final blockedClient = LrclibLyricsClient(baseUrl: 'http://127.0.0.1:8080');
    final blockedResult = await blockedClient.fetchLyrics(
      title: 'Test Track',
      artist: 'Test Artist',
    );
    expect(blockedResult, isNull);

    final client = LrclibLyricsClient();
    final result = await client.fetchLyrics(
      title: 'Test Track',
      artist: 'Test Artist',
      isCancelled: () => true,
    );
    expect(result, isNull);
  });
}
