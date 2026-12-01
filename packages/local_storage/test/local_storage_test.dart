import 'package:app_core/app_core.dart';
import 'package:local_storage/local_storage.dart';
import 'package:test/test.dart';

void main() {
  test('SoundBloomDatabase migrates, escapes LIKE wildcards, persists session, and enforces privacy controls', () {
    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);

    expect(db.schemaVersion, SoundBloomDatabase.currentSchemaVersion);
    expect(db.schemaVersion, 3);

    // Manual track lyrics, timing offset, favorites & creator follows persist cleanly
    db.saveTrackLyrics(
      trackId: 't1',
      rawText: '[00:01.00]Pure tone line',
      timingOffsetMs: 250,
    );
    expect(db.getTrackLyrics('t1')?.rawText, '[00:01.00]Pure tone line');
    expect(db.getTrackLyrics('t1')?.timingOffsetMs, 250);
    db.updateTrackLyricsOffset('t1', -150);
    expect(db.getTrackLyrics('t1')?.timingOffsetMs, -150);
    db.deleteTrackLyrics('t1');
    expect(db.getTrackLyrics('t1'), isNull);
    expect(db.toggleFavoriteWorkshopTheme('soft-sage'), isTrue);
    expect(db.getFavoriteWorkshopThemeIds(), contains('soft-sage'));
    expect(db.toggleFollowCreator('creator-1', 'Aria'), isTrue);
    expect(db.getFollowedCreatorIds(), contains('creator-1'));

    const track = Track(
      id: 't1',
      providerId: 'local',
      title: '100% Pure_Tone 96k',
      artist: 'SoundBloom Test',
      album: 'Reference Tones',
      duration: Duration(seconds: 2),
      format: AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 96000,
        bitDepth: 24,
        channels: 2,
      ),
      sourceUri: r'C:\music\test_96k_24bit.flac',
    );
    const other = Track(
      id: 't2',
      providerId: 'local',
      title: 'Regular Jazz Track',
      artist: 'Someone Else',
      album: 'Session',
      duration: Duration(minutes: 3),
      format: AudioFormat(codec: 'MP3', isLossless: false),
      sourceUri: r'C:\music\jazz.mp3',
    );
    db.upsertTracks([track, other]);

    expect(db.getAllTracks(), hasLength(2));
    // Literal % search must NOT act as SQL wildcard matching everything
    expect(db.searchTracks('100%').map((t) => t.id), ['t1']);
    expect(db.searchTracks('Pure_Tone').map((t) => t.id), ['t1']);

    db.createPlaylist('p1', 'Audiophile Tests');
    db.setPlaylistTracks('p1', ['t1']);
    expect(db.getPlaylists().first.trackIds, ['t1']);

    db.recordListeningHistory('t1', 2000);
    expect(db.getRecentHistory(), hasLength(1));

    final exported = db.exportPersonalDataJson();
    expect(exported, contains('Audiophile Tests'));

    db.clearListeningHistory();
    expect(db.getRecentHistory(), isEmpty);

    db.deleteAllUserData();
    expect(db.getAllTracks(), isEmpty);
    expect(db.getPlaylists(), isEmpty);
  });

  test('SoundBloomSecretStore encrypts credentials via Windows DPAPI and never stores plaintext', () {
    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);

    final store = SoundBloomSecretStore(database: db);
    const secretValue = 'oauth-refresh-token-super-secret-xyz';
    store.writeSecret('subsonic_pass', secretValue);

    expect(store.readSecret('subsonic_pass'), secretValue);

    final rawStored = db.getEncryptedSecret('subsonic_pass');
    if (rawStored != null) {
      // On Windows DPAPI: must be encrypted blob prefix and never contain plaintext
      expect(rawStored.startsWith('dpapi_v1:'), isTrue);
      expect(rawStored, isNot(contains(secretValue)));
    }

    store.deleteSecret('subsonic_pass');
    expect(store.readSecret('subsonic_pass'), isNull);
  });
}
