import 'package:app_core/app_core.dart';
import 'package:discovery_engine/discovery_engine.dart';
import 'package:local_storage/local_storage.dart';
import 'package:test/test.dart';

void main() {
  test('SQLite upsert + search + fuzzy match scales cleanly to 10,000 tracks', () {
    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);

    final tracks = List<Track>.generate(10000, (i) {
      return Track(
        id: 'bench-$i',
        providerId: 'local',
        title: i == 7777 ? 'Midnight Horizon Lossless' : 'Symphony No. ${i % 40} Movement $i',
        artist: 'Artist ${i % 250}',
        album: 'Album ${i % 500}',
        genre: i.isEven ? 'Classical' : 'Electronic',
        duration: Duration(seconds: 180 + (i % 120)),
        format: const AudioFormat(
          codec: 'FLAC',
          isLossless: true,
          sampleRateHz: 96000,
          bitDepth: 24,
        ),
        sourceUri: 'C:\\Music\\track_$i.flac',
      );
    });

    final swInsert = Stopwatch()..start();
    db.upsertTracks(tracks);
    swInsert.stop();

    final swSearch = Stopwatch()..start();
    final sqlResults = db.searchTracks('Midnight Horizon');
    swSearch.stop();

    final all = db.getAllTracks();
    final swFuzzy = Stopwatch()..start();
    final fuzzy = DiscoveryEngine.fuzzyMatchTracks(all, 'Midnght Horizn');
    swFuzzy.stop();

    print(
      '10k Benchmark -> insert=${swInsert.elapsedMilliseconds}ms, '
      'sqliteSearch=${swSearch.elapsedMilliseconds}ms, '
      'fuzzyMatch=${swFuzzy.elapsedMilliseconds}ms',
    );

    expect(all, hasLength(10000));
    expect(sqlResults.first.id, 'bench-7777');
    expect(fuzzy.first.id, 'bench-7777');
    expect(swInsert.elapsedMilliseconds, lessThan(5000));
    expect(swSearch.elapsedMilliseconds, lessThan(500));
  });
}
