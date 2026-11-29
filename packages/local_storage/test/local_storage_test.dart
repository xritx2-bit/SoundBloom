import 'package:app_core/app_core.dart';
import 'package:local_storage/local_storage.dart';
import 'package:test/test.dart';

void main() {
  test('SoundBloomDatabase migrates and persists tracks, playlists, session, and device prefs', () {
    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);

    expect(db.schemaVersion, SoundBloomDatabase.currentSchemaVersion);

    const track = Track(
      id: 't1',
      providerId: 'local',
      title: 'HiRes Sine 96k',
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
    db.upsertTracks([track]);

    final tracks = db.getAllTracks();
    expect(tracks, hasLength(1));
    expect(tracks.first.format.isHiRes, isTrue);
    expect(db.searchTracks('96k'), hasLength(1));

    db.createPlaylist('p1', 'Audiophile Tests');
    db.setPlaylistTracks('p1', ['t1']);
    final playlists = db.getPlaylists();
    expect(playlists, hasLength(1));
    expect(playlists.first.trackIds, ['t1']);

    db.savePlaybackSession(
      const PersistedPlaybackSession(
        currentTrackId: 't1',
        positionMs: 1200,
        queueTrackIds: ['t1'],
        queueIndex: 0,
        shuffle: true,
        repeatMode: 'queue',
        volume: 0.65,
      ),
    );
    final loadedSession = db.loadPlaybackSession()!;
    expect(loadedSession.currentTrackId, 't1');
    expect(loadedSession.positionMs, 1200);
    expect(loadedSession.shuffle, isTrue);
    expect(loadedSession.repeatMode, 'queue');

    db.saveDevicePreference(
      const DeviceAudioPreference(
        deviceId: 'dac-1',
        deviceName: 'USB DAC',
        wasapiExclusive: true,
        bitPerfectRequested: true,
        preampDb: -3.5,
      ),
    );
    final pref = db.getDevicePreference('dac-1')!;
    expect(pref.wasapiExclusive, isTrue);
    expect(pref.bitPerfectRequested, isTrue);
    expect(pref.preampDb, -3.5);
  });
}
