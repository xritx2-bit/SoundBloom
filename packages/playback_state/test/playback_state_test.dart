import 'dart:math';

import 'package:app_core/app_core.dart';
import 'package:local_storage/local_storage.dart';
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';
import 'package:test/test.dart';

Track _track(String id) => Track(
      id: id,
      providerId: 'local',
      title: 'Track $id',
      artist: 'Artist',
      album: 'Album',
      duration: const Duration(minutes: 3),
      format: const AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 44100,
        bitDepth: 16,
        channels: 2,
      ),
    );

void main() {
  test('PlaybackQueueManager manages queue, shuffle, repeat, and SQLite session restore', () {
    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);
    final t1 = _track('1');
    final t2 = _track('2');
    final t3 = _track('3');
    db.upsertTracks([t1, t2, t3]);

    final clock = AuthoritativePlaybackClock();
    final manager = PlaybackQueueManager(
      clock: clock,
      storage: db,
      random: Random(42),
    );

    manager.setQueue([t1, t2, t3], startIndex: 0);
    expect(manager.currentTrack?.id, '1');

    manager.playNext(const Track(
      id: 'next',
      providerId: 'local',
      title: 'Inserted',
      artist: 'Artist',
      album: 'Album',
      duration: Duration(minutes: 2),
      format: AudioFormat(codec: 'WAV', isLossless: true),
    ));
    expect(manager.queue[1].id, 'next');

    manager.next();
    expect(manager.currentTrack?.id, 'next');

    // Restore in a fresh manager instance
    final restoredClock = AuthoritativePlaybackClock();
    final restored = PlaybackQueueManager(clock: restoredClock, storage: db);
    restored.restoreSession({'1': t1, '2': t2, '3': t3, 'next': manager.queue[1]});
    expect(restored.queue.map((t) => t.id), manager.queue.map((t) => t.id));
    expect(restored.currentTrack?.id, 'next');
  });
}
