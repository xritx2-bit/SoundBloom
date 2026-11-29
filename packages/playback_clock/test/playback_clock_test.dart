import 'package:playback_clock/playback_clock.dart';
import 'package:test/test.dart';

void main() {
  test('AuthoritativePlaybackClock advances with hardware time and compensates latency', () {
    var fakeNow = DateTime(2026, 1, 1, 12, 0, 0);
    final clock = AuthoritativePlaybackClock(nowProvider: () => fakeNow);

    clock.onTrackTransition(duration: const Duration(minutes: 4));
    clock.syncFromAudioThread(
      framesConsumed: 48000,
      sampleRateHz: 48000,
      outputLatency: const Duration(milliseconds: 20),
      isPlaying: true,
    );

    fakeNow = fakeNow.add(const Duration(milliseconds: 520));
    expect(clock.currentPosition, const Duration(milliseconds: 1500));

    clock.setPlaying(false);
    fakeNow = fakeNow.add(const Duration(seconds: 10));
    expect(clock.currentPosition, const Duration(milliseconds: 1500));

    clock.seek(const Duration(seconds: 90));
    expect(clock.currentPosition, const Duration(seconds: 90));
  });

  test('gapless transition increments track generation and clamps bounds', () {
    final fixedNow = DateTime(2026, 1, 1, 12, 0, 0);
    final clock = AuthoritativePlaybackClock(nowProvider: () => fixedNow);
    clock.onTrackTransition(duration: const Duration(seconds: 10), playing: false);
    final gen1 = clock.trackGeneration;
    clock.seek(const Duration(seconds: 25));
    expect(clock.currentPosition, const Duration(seconds: 10));

    clock.onTrackTransition(duration: const Duration(seconds: 30), playing: true);
    expect(clock.trackGeneration, gen1 + 1);
    expect(clock.currentPosition, Duration.zero);
  });
}
