import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

import 'models.dart';

/// Configures SQLite FFI lookup on Windows to fall back cleanly to built-in `winsqlite3.dll`.
void ensureSqliteInitialized() {
  if (Platform.isWindows) {
    open.overrideFor(OperatingSystem.windows, () {
      for (final candidate in const ['sqlite3.dll', 'winsqlite3.dll']) {
        try {
          return DynamicLibrary.open(candidate);
        } catch (_) {
          // Try next library name.
        }
      }
      throw StateError('Unable to load sqlite3.dll or winsqlite3.dll');
    });
  }
}

/// Local SQLite repository for library metadata, playlists, history, and preferences.
class SoundBloomDatabase {
  SoundBloomDatabase._(this._db);

  final Database _db;
  static const int currentSchemaVersion = 3;

  static SoundBloomDatabase openFile(String path) {
    ensureSqliteInitialized();
    final db = sqlite3.open(path);
    final instance = SoundBloomDatabase._(db);
    instance._migrate();
    return instance;
  }

  static SoundBloomDatabase openInMemory() {
    ensureSqliteInitialized();
    final db = sqlite3.openInMemory();
    final instance = SoundBloomDatabase._(db);
    instance._migrate();
    return instance;
  }

  void _migrate() {
    _db.execute('PRAGMA foreign_keys = ON;');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS schema_migrations (
        version INTEGER PRIMARY KEY,
        applied_at_ms INTEGER NOT NULL
      );
    ''');

    final versionRow = _db.select(
      'SELECT COALESCE(MAX(version), 0) AS v FROM schema_migrations;',
    );
    final appliedVersion = versionRow.first['v'] as int;

    if (appliedVersion < 1) {
      _db.execute('BEGIN;');
      try {
        _db.execute('''
          CREATE TABLE IF NOT EXISTS tracks (
            id TEXT PRIMARY KEY,
            provider_id TEXT NOT NULL,
            source_uri TEXT NOT NULL UNIQUE,
            title TEXT NOT NULL,
            artist TEXT NOT NULL,
            album TEXT NOT NULL,
            album_artist TEXT,
            genre TEXT,
            track_number INTEGER,
            disc_number INTEGER,
            year INTEGER,
            duration_ms INTEGER NOT NULL,
            codec TEXT NOT NULL,
            is_lossless INTEGER NOT NULL,
            sample_rate_hz INTEGER,
            bit_depth INTEGER,
            channels INTEGER,
            bitrate_kbps INTEGER,
            file_size_bytes INTEGER DEFAULT 0,
            modified_ms INTEGER DEFAULT 0,
            artwork_uri TEXT,
            is_liked INTEGER NOT NULL DEFAULT 0,
            play_count INTEGER NOT NULL DEFAULT 0,
            added_ms INTEGER NOT NULL
          );
          CREATE INDEX IF NOT EXISTS idx_tracks_artist ON tracks(artist);
          CREATE INDEX IF NOT EXISTS idx_tracks_album ON tracks(album);
          CREATE INDEX IF NOT EXISTS idx_tracks_title ON tracks(title);

          CREATE TABLE IF NOT EXISTS watched_folders (
            path TEXT PRIMARY KEY,
            last_scan_ms INTEGER NOT NULL
          );

          CREATE TABLE IF NOT EXISTS playlists (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            description TEXT,
            created_at_ms INTEGER NOT NULL
          );

          CREATE TABLE IF NOT EXISTS playlist_tracks (
            playlist_id TEXT NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
            position INTEGER NOT NULL,
            track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
            PRIMARY KEY (playlist_id, position)
          );

          CREATE TABLE IF NOT EXISTS listening_history (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
            played_at_ms INTEGER NOT NULL,
            duration_played_ms INTEGER NOT NULL
          );

          CREATE TABLE IF NOT EXISTS playback_session (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            current_track_id TEXT,
            position_ms INTEGER NOT NULL DEFAULT 0,
            queue_json TEXT NOT NULL DEFAULT '[]',
            queue_index INTEGER NOT NULL DEFAULT 0,
            shuffle INTEGER NOT NULL DEFAULT 0,
            repeat_mode TEXT NOT NULL DEFAULT 'off',
            volume REAL NOT NULL DEFAULT 0.75,
            updated_ms INTEGER NOT NULL
          );

          CREATE TABLE IF NOT EXISTS device_audio_profiles (
            device_id TEXT PRIMARY KEY,
            device_name TEXT NOT NULL,
            wasapi_exclusive INTEGER NOT NULL DEFAULT 0,
            bit_perfect_requested INTEGER NOT NULL DEFAULT 0,
            eq_profile_id TEXT,
            preamp_db REAL NOT NULL DEFAULT 0.0,
            balance REAL NOT NULL DEFAULT 0.0,
            crossfeed_enabled INTEGER NOT NULL DEFAULT 0,
            dsp_bypassed INTEGER NOT NULL DEFAULT 0,
            updated_ms INTEGER NOT NULL
          );

          CREATE TABLE IF NOT EXISTS eq_profiles (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            device_type TEXT NOT NULL,
            bands_json TEXT NOT NULL,
            preamp_db REAL NOT NULL DEFAULT 0.0,
            crossfeed_enabled INTEGER NOT NULL DEFAULT 0,
            balance REAL NOT NULL DEFAULT 0.0,
            is_builtin INTEGER NOT NULL DEFAULT 0
          );

          CREATE TABLE IF NOT EXISTS themes (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            version INTEGER NOT NULL,
            json_payload TEXT NOT NULL,
            is_active INTEGER NOT NULL DEFAULT 0,
            updated_ms INTEGER NOT NULL
          );

          CREATE TABLE IF NOT EXISTS app_settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          );
        ''');
        _db.execute(
          'INSERT INTO schema_migrations (version, applied_at_ms) VALUES (?, ?);',
          [1, DateTime.now().millisecondsSinceEpoch],
        );
        _db.execute('COMMIT;');
      } catch (_) {
        _db.execute('ROLLBACK;');
        rethrow;
      }
    }

    if (appliedVersion < 2) {
      _db.execute('BEGIN;');
      try {
        _db.execute('''
          CREATE TABLE IF NOT EXISTS encrypted_secrets (
            key TEXT PRIMARY KEY,
            cipher_payload TEXT NOT NULL,
            updated_ms INTEGER NOT NULL
          );
        ''');
        _db.execute(
          'INSERT INTO schema_migrations (version, applied_at_ms) VALUES (?, ?);',
          [2, DateTime.now().millisecondsSinceEpoch],
        );
        _db.execute('COMMIT;');
      } catch (_) {
        _db.execute('ROLLBACK;');
        rethrow;
      }
    }

    if (appliedVersion < 3) {
      _db.execute('BEGIN;');
      try {
        _db.execute('''
          CREATE TABLE IF NOT EXISTS track_lyrics (
            track_id TEXT PRIMARY KEY,
            raw_text TEXT NOT NULL,
            timing_offset_ms INTEGER NOT NULL DEFAULT 0,
            is_manual INTEGER NOT NULL DEFAULT 1,
            source_label TEXT NOT NULL DEFAULT 'manual',
            updated_ms INTEGER NOT NULL
          );
          CREATE TABLE IF NOT EXISTS workshop_favorites (
            theme_id TEXT PRIMARY KEY,
            added_ms INTEGER NOT NULL
          );
          CREATE TABLE IF NOT EXISTS followed_creators (
            author_id TEXT PRIMARY KEY,
            display_name TEXT NOT NULL,
            followed_ms INTEGER NOT NULL
          );
        ''');
        _db.execute(
          'INSERT INTO schema_migrations (version, applied_at_ms) VALUES (?, ?);',
          [3, DateTime.now().millisecondsSinceEpoch],
        );
        _db.execute('COMMIT;');
      } catch (_) {
        _db.execute('ROLLBACK;');
        rethrow;
      }
    }
  }

  int get schemaVersion {
    final row = _db.select(
      'SELECT COALESCE(MAX(version), 0) AS v FROM schema_migrations;',
    );
    return row.first['v'] as int;
  }

  void upsertTracks(List<Track> tracks) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final stmt = _db.prepare('''
      INSERT INTO tracks (
        id, provider_id, source_uri, title, artist, album, album_artist,
        genre, track_number, disc_number, year, duration_ms, codec,
        is_lossless, sample_rate_hz, bit_depth, channels, bitrate_kbps,
        artwork_uri, is_liked, added_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        title = excluded.title,
        artist = excluded.artist,
        album = excluded.album,
        album_artist = excluded.album_artist,
        genre = excluded.genre,
        track_number = excluded.track_number,
        disc_number = excluded.disc_number,
        year = excluded.year,
        duration_ms = excluded.duration_ms,
        codec = excluded.codec,
        is_lossless = excluded.is_lossless,
        sample_rate_hz = excluded.sample_rate_hz,
        bit_depth = excluded.bit_depth,
        channels = excluded.channels,
        bitrate_kbps = excluded.bitrate_kbps,
        artwork_uri = COALESCE(excluded.artwork_uri, tracks.artwork_uri);
    ''');
    _db.execute('BEGIN;');
    try {
      for (final t in tracks) {
        stmt.execute([
          t.id,
          t.providerId,
          t.sourceUri ?? t.id,
          t.title,
          t.artist,
          t.album,
          t.albumArtist,
          t.genre,
          t.trackNumber,
          t.discNumber,
          t.year,
          t.duration.inMilliseconds,
          t.format.codec,
          t.format.isLossless ? 1 : 0,
          t.format.sampleRateHz,
          t.format.bitDepth,
          t.format.channels,
          t.format.bitrateKbps,
          t.artworkUri,
          t.isLiked ? 1 : 0,
          now,
        ]);
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    } finally {
      stmt.dispose();
    }
  }

  List<Track> getAllTracks() {
    final rows = _db.select(
      'SELECT * FROM tracks ORDER BY album COLLATE NOCASE, disc_number, track_number, title COLLATE NOCASE;',
    );
    return rows.map(_rowToTrack).toList(growable: false);
  }

  List<Track> searchTracks(String query) {
    final escaped = query
        .trim()
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    final q = '%$escaped%';
    final rows = _db.select(
      r'''
      SELECT * FROM tracks
      WHERE title LIKE ? ESCAPE '\'
         OR artist LIKE ? ESCAPE '\'
         OR album LIKE ? ESCAPE '\'
         OR genre LIKE ? ESCAPE '\'
      ORDER BY title COLLATE NOCASE;
      ''',
      [q, q, q, q],
    );
    return rows.map(_rowToTrack).toList(growable: false);
  }

  void setTrackLiked(String trackId, bool liked) {
    _db.execute(
      'UPDATE tracks SET is_liked = ? WHERE id = ?;',
      [liked ? 1 : 0, trackId],
    );
  }

  void deleteMissingTracksByUris(Iterable<String> missingUris) {
    final stmt = _db.prepare('DELETE FROM tracks WHERE source_uri = ?;');
    _db.execute('BEGIN;');
    try {
      for (final uri in missingUris) {
        stmt.execute([uri]);
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    } finally {
      stmt.dispose();
    }
  }

  void addWatchedFolder(String path) {
    _db.execute(
      '''
      INSERT INTO watched_folders (path, last_scan_ms) VALUES (?, ?)
      ON CONFLICT(path) DO UPDATE SET last_scan_ms = excluded.last_scan_ms;
      ''',
      [path, DateTime.now().millisecondsSinceEpoch],
    );
  }

  List<String> getWatchedFolders() {
    final rows = _db.select('SELECT path FROM watched_folders ORDER BY path;');
    return rows.map((r) => r['path'] as String).toList(growable: false);
  }

  void removeWatchedFolder(String path) {
    _db.execute('DELETE FROM watched_folders WHERE path = ?;', [path]);
  }

  void createPlaylist(String id, String name, {String? description}) {
    _db.execute(
      'INSERT INTO playlists (id, name, description, created_at_ms) VALUES (?, ?, ?, ?);',
      [id, name, description, DateTime.now().millisecondsSinceEpoch],
    );
  }

  void setPlaylistTracks(String playlistId, List<String> trackIds) {
    _db.execute('BEGIN;');
    try {
      _db.execute(
        'DELETE FROM playlist_tracks WHERE playlist_id = ?;',
        [playlistId],
      );
      final stmt = _db.prepare(
        'INSERT INTO playlist_tracks (playlist_id, position, track_id) VALUES (?, ?, ?);',
      );
      try {
        for (var i = 0; i < trackIds.length; i++) {
          stmt.execute([playlistId, i, trackIds[i]]);
        }
      } finally {
        stmt.dispose();
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  List<StoredPlaylist> getPlaylists() {
    final rows = _db.select(
      'SELECT * FROM playlists ORDER BY created_at_ms DESC;',
    );
    return rows.map((row) {
      final id = row['id'] as String;
      final trackRows = _db.select(
        'SELECT track_id FROM playlist_tracks WHERE playlist_id = ? ORDER BY position;',
        [id],
      );
      return StoredPlaylist(
        id: id,
        name: row['name'] as String,
        description: row['description'] as String?,
        createdAtMs: row['created_at_ms'] as int,
        trackIds: trackRows.map((r) => r['track_id'] as String).toList(),
      );
    }).toList(growable: false);
  }

  void recordListeningHistory(String trackId, int durationPlayedMs) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _db.execute(
      'INSERT INTO listening_history (track_id, played_at_ms, duration_played_ms) VALUES (?, ?, ?);',
      [trackId, now, durationPlayedMs],
    );
    _db.execute(
      'UPDATE tracks SET play_count = play_count + 1 WHERE id = ?;',
      [trackId],
    );
  }

  List<ListeningHistoryEntry> getRecentHistory({int limit = 100}) {
    final rows = _db.select(
      'SELECT * FROM listening_history ORDER BY played_at_ms DESC LIMIT ?;',
      [limit],
    );
    return rows
        .map(
          (r) => ListeningHistoryEntry(
            id: r['id'] as int,
            trackId: r['track_id'] as String,
            playedAtMs: r['played_at_ms'] as int,
            durationPlayedMs: r['duration_played_ms'] as int,
          ),
        )
        .toList(growable: false);
  }

  void savePlaybackSession(PersistedPlaybackSession session) {
    _db.execute(
      '''
      INSERT INTO playback_session (
        id, current_track_id, position_ms, queue_json, queue_index,
        shuffle, repeat_mode, volume, updated_ms
      ) VALUES (1, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        current_track_id = excluded.current_track_id,
        position_ms = excluded.position_ms,
        queue_json = excluded.queue_json,
        queue_index = excluded.queue_index,
        shuffle = excluded.shuffle,
        repeat_mode = excluded.repeat_mode,
        volume = excluded.volume,
        updated_ms = excluded.updated_ms;
      ''',
      [
        session.currentTrackId,
        session.positionMs,
        jsonEncode(session.queueTrackIds),
        session.queueIndex,
        session.shuffle ? 1 : 0,
        session.repeatMode,
        session.volume,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  PersistedPlaybackSession? loadPlaybackSession() {
    final rows = _db.select('SELECT * FROM playback_session WHERE id = 1;');
    if (rows.isEmpty) return null;
    final r = rows.first;
    final decoded = jsonDecode(r['queue_json'] as String) as List<dynamic>;
    return PersistedPlaybackSession(
      currentTrackId: r['current_track_id'] as String?,
      positionMs: r['position_ms'] as int,
      queueTrackIds: decoded.cast<String>(),
      queueIndex: r['queue_index'] as int,
      shuffle: (r['shuffle'] as int) == 1,
      repeatMode: r['repeat_mode'] as String,
      volume: (r['volume'] as num).toDouble(),
    );
  }

  void saveDevicePreference(DeviceAudioPreference pref) {
    _db.execute(
      '''
      INSERT INTO device_audio_profiles (
        device_id, device_name, wasapi_exclusive, bit_perfect_requested,
        eq_profile_id, preamp_db, balance, crossfeed_enabled, dsp_bypassed, updated_ms
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(device_id) DO UPDATE SET
        device_name = excluded.device_name,
        wasapi_exclusive = excluded.wasapi_exclusive,
        bit_perfect_requested = excluded.bit_perfect_requested,
        eq_profile_id = excluded.eq_profile_id,
        preamp_db = excluded.preamp_db,
        balance = excluded.balance,
        crossfeed_enabled = excluded.crossfeed_enabled,
        dsp_bypassed = excluded.dsp_bypassed,
        updated_ms = excluded.updated_ms;
      ''',
      [
        pref.deviceId,
        pref.deviceName,
        pref.wasapiExclusive ? 1 : 0,
        pref.bitPerfectRequested ? 1 : 0,
        pref.eqProfileId,
        pref.preampDb,
        pref.balance,
        pref.crossfeedEnabled ? 1 : 0,
        pref.dspBypassed ? 1 : 0,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  DeviceAudioPreference? getDevicePreference(String deviceId) {
    final rows = _db.select(
      'SELECT * FROM device_audio_profiles WHERE device_id = ?;',
      [deviceId],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return DeviceAudioPreference(
      deviceId: r['device_id'] as String,
      deviceName: r['device_name'] as String,
      wasapiExclusive: (r['wasapi_exclusive'] as int) == 1,
      bitPerfectRequested: (r['bit_perfect_requested'] as int) == 1,
      eqProfileId: r['eq_profile_id'] as String?,
      preampDb: (r['preamp_db'] as num).toDouble(),
      balance: (r['balance'] as num).toDouble(),
      crossfeedEnabled: (r['crossfeed_enabled'] as int) == 1,
      dspBypassed: (r['dsp_bypassed'] as int) == 1,
    );
  }

  void setSetting(String key, String value) {
    _db.execute(
      '''
      INSERT INTO app_settings (key, value) VALUES (?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value;
      ''',
      [key, value],
    );
  }

  String? getSetting(String key) {
    final rows = _db.select(
      'SELECT value FROM app_settings WHERE key = ?;',
      [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Track _rowToTrack(Row r) {
    return Track(
      id: r['id'] as String,
      providerId: r['provider_id'] as String,
      title: r['title'] as String,
      artist: r['artist'] as String,
      album: r['album'] as String,
      albumArtist: r['album_artist'] as String?,
      genre: r['genre'] as String?,
      trackNumber: r['track_number'] as int?,
      discNumber: r['disc_number'] as int?,
      year: r['year'] as int?,
      duration: Duration(milliseconds: r['duration_ms'] as int),
      format: AudioFormat(
        codec: r['codec'] as String,
        isLossless: (r['is_lossless'] as int) == 1,
        sampleRateHz: r['sample_rate_hz'] as int?,
        bitDepth: r['bit_depth'] as int?,
        channels: r['channels'] as int?,
        bitrateKbps: r['bitrate_kbps'] as int?,
      ),
      sourceUri: r['source_uri'] as String?,
      artworkUri: r['artwork_uri'] as String?,
      isLiked: (r['is_liked'] as int) == 1,
    );
  }

  void setEncryptedSecret(String key, String cipherPayload) {
    _db.execute(
      '''
      INSERT INTO encrypted_secrets (key, cipher_payload, updated_ms) VALUES (?, ?, ?)
      ON CONFLICT(key) DO UPDATE SET cipher_payload = excluded.cipher_payload, updated_ms = excluded.updated_ms;
      ''',
      [key, cipherPayload, DateTime.now().millisecondsSinceEpoch],
    );
  }

  String? getEncryptedSecret(String key) {
    final rows = _db.select(
      'SELECT cipher_payload FROM encrypted_secrets WHERE key = ?;',
      [key],
    );
    return rows.isEmpty ? null : rows.first['cipher_payload'] as String;
  }

  void deleteEncryptedSecret(String key) {
    _db.execute('DELETE FROM encrypted_secrets WHERE key = ?;', [key]);
  }

  void clearEncryptedSecrets() {
    _db.execute('DELETE FROM encrypted_secrets;');
  }

  void saveTrackLyrics({
    required String trackId,
    required String rawText,
    int timingOffsetMs = 0,
    bool isManual = true,
    String sourceLabel = 'manual',
  }) {
    _db.execute(
      '''
      INSERT INTO track_lyrics (track_id, raw_text, timing_offset_ms, is_manual, source_label, updated_ms)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(track_id) DO UPDATE SET
        raw_text = excluded.raw_text,
        timing_offset_ms = excluded.timing_offset_ms,
        is_manual = excluded.is_manual,
        source_label = excluded.source_label,
        updated_ms = excluded.updated_ms;
      ''',
      [
        trackId,
        rawText,
        timingOffsetMs.clamp(-30000, 30000),
        isManual ? 1 : 0,
        sourceLabel,
        DateTime.now().millisecondsSinceEpoch,
      ],
    );
  }

  StoredTrackLyrics? getTrackLyrics(String trackId) {
    final rows = _db.select(
      'SELECT track_id, raw_text, timing_offset_ms, is_manual, source_label, updated_ms '
      'FROM track_lyrics WHERE track_id = ?;',
      [trackId],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    return StoredTrackLyrics(
      trackId: r['track_id'] as String,
      rawText: r['raw_text'] as String,
      timingOffsetMs: (r['timing_offset_ms'] as int?) ?? 0,
      isManual: (r['is_manual'] as int? ?? 1) == 1,
      sourceLabel: (r['source_label'] as String?) ?? 'manual',
      updatedAtMs: (r['updated_ms'] as int?) ?? 0,
    );
  }

  void updateTrackLyricsOffset(String trackId, int timingOffsetMs) {
    _db.execute(
      'UPDATE track_lyrics SET timing_offset_ms = ?, updated_ms = ? WHERE track_id = ?;',
      [
        timingOffsetMs.clamp(-30000, 30000),
        DateTime.now().millisecondsSinceEpoch,
        trackId,
      ],
    );
  }

  void deleteTrackLyrics(String trackId) {
    _db.execute('DELETE FROM track_lyrics WHERE track_id = ?;', [trackId]);
  }

  Set<String> getFavoriteWorkshopThemeIds() {
    final rows = _db.select('SELECT theme_id FROM workshop_favorites;');
    return rows.map((r) => r['theme_id'] as String).toSet();
  }

  bool toggleFavoriteWorkshopTheme(String themeId) {
    final existing = _db.select(
      'SELECT 1 FROM workshop_favorites WHERE theme_id = ?;',
      [themeId],
    );
    if (existing.isNotEmpty) {
      _db.execute('DELETE FROM workshop_favorites WHERE theme_id = ?;', [themeId]);
      return false;
    }
    _db.execute(
      'INSERT INTO workshop_favorites (theme_id, added_ms) VALUES (?, ?);',
      [themeId, DateTime.now().millisecondsSinceEpoch],
    );
    return true;
  }

  Set<String> getFollowedCreatorIds() {
    final rows = _db.select('SELECT author_id FROM followed_creators;');
    return rows.map((r) => r['author_id'] as String).toSet();
  }

  bool toggleFollowCreator(String authorId, String displayName) {
    final existing = _db.select(
      'SELECT 1 FROM followed_creators WHERE author_id = ?;',
      [authorId],
    );
    if (existing.isNotEmpty) {
      _db.execute('DELETE FROM followed_creators WHERE author_id = ?;', [authorId]);
      return false;
    }
    _db.execute(
      'INSERT INTO followed_creators (author_id, display_name, followed_ms) VALUES (?, ?, ?);',
      [authorId, displayName, DateTime.now().millisecondsSinceEpoch],
    );
    return true;
  }

  /// Privacy helper: clears all local listening history.
  void clearListeningHistory() {
    _db.execute('DELETE FROM listening_history;');
    _db.execute('UPDATE tracks SET play_count = 0;');
  }

  /// Privacy retention helper: deletes history older than [maxAge].
  int purgeHistoryOlderThan(Duration maxAge) {
    final cutoff = DateTime.now().millisecondsSinceEpoch - maxAge.inMilliseconds;
    _db.execute('DELETE FROM listening_history WHERE played_at_ms < ?;', [cutoff]);
    return _db.updatedRows;
  }

  /// Exports local playlists, liked tracks, settings, and history as privacy-safe JSON
  /// (explicitly excluding encrypted credential blobs).
  String exportPersonalDataJson() {
    return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
      'exportedAtMs': DateTime.now().millisecondsSinceEpoch,
      'playlists': getPlaylists()
          .map((p) => {'id': p.id, 'name': p.name, 'trackIds': p.trackIds})
          .toList(),
      'likedTrackIds': getAllTracks().where((t) => t.isLiked).map((t) => t.id).toList(),
      'recentHistoryCount': getRecentHistory(limit: 1000).length,
      'watchedFolders': getWatchedFolders(),
    });
  }

  /// Deletes all personal library, playlist, history, session, theme, and secret rows locally.
  void deleteAllUserData() {
    _db.execute('BEGIN;');
    try {
      for (final table in const [
        'playlist_tracks',
        'playlists',
        'listening_history',
        'playback_session',
        'device_audio_profiles',
        'themes',
        'app_settings',
        'track_lyrics',
        'workshop_favorites',
        'followed_creators',
        'encrypted_secrets',
        'watched_folders',
        'tracks',
      ]) {
        _db.execute('DELETE FROM $table;');
      }
      _db.execute('COMMIT;');
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  void close() => _db.dispose();
}
