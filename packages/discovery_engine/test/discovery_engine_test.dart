import 'package:app_core/app_core.dart';
import 'package:discovery_engine/discovery_engine.dart';
import 'package:local_storage/local_storage.dart';
import 'package:music_providers/music_providers.dart';
import 'package:test/test.dart';

void main() {
  test('DiscoveryEngine performs typo-tolerant fuzzy search, deduplicates lossless, and builds mixes', () async {
    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);

    const localTrack = Track(
      id: 'l1',
      providerId: 'local',
      title: 'Midnight Aurora',
      artist: 'Arijit Singh',
      album: 'Pure Sessions',
      duration: Duration(minutes: 4),
      format: AudioFormat(codec: 'FLAC', isLossless: true, sampleRateHz: 96000, bitDepth: 24),
    );
    const lossyDup = Track(
      id: 'a1',
      providerId: 'audius',
      title: 'Midnight Aurora',
      artist: 'Arijit Singh',
      album: 'Pure Sessions',
      duration: Duration(minutes: 4),
      format: AudioFormat(codec: 'MP3', isLossless: false, bitrateKbps: 320),
    );
    const secondTrack = Track(
      id: 'l2',
      providerId: 'local',
      title: 'Glass Bloom',
      artist: 'Diljit Dosanjh',
      album: 'Punjabi Echoes',
      duration: Duration(minutes: 3),
      format: AudioFormat(codec: 'FLAC', isLossless: true, sampleRateHz: 44100, bitDepth: 16),
    );

    db.upsertTracks([localTrack, secondTrack]);
    db.recordListeningHistory('l1', 180000);
    db.recordListeningHistory('l1', 180000);

    final deduped = DiscoveryEngine.deduplicateTracks([lossyDup, localTrack]);
    expect(deduped, hasLength(1));
    expect(deduped.first.format.isLossless, isTrue);

    final engine = DiscoveryEngine(
      providers: [LocalCatalogProvider(db)],
      database: db,
    );

    // Typo-tolerant query ("Midnght Auroa")
    final searchRes = await engine.searchAll('Midnght Auroa');
    expect(searchRes.tracks.first.title, 'Midnight Aurora');
    expect(engine.recentSearches, ['Midnght Auroa']);

    final mixes = engine.buildLibraryMixes();
    expect(mixes.any((m) => m.id == 'daily-mix'), isTrue);
    expect(mixes.any((m) => m.id == 'on-repeat'), isTrue);
    expect(mixes.any((m) => m.id == 'rediscover'), isTrue);
  });
}
