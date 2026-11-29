import 'dart:convert';
import 'dart:math';

import 'package:app_core/app_core.dart';
import 'package:crypto/crypto.dart';
import 'package:local_storage/local_storage.dart';

import 'provider_interface.dart';

String? _validatedOptionalMediaUrl(
  String? candidate, {
  bool allowHttpStream = true,
  bool allowLocalSelfHosted = false,
}) {
  if (candidate == null || candidate.trim().isEmpty) return null;
  try {
    return SoundBloomUrlSecurity.validateExternalUriSync(
      candidate,
      allowHttpStream: allowHttpStream,
      allowLocalSelfHosted: allowLocalSelfHosted,
    ).toString();
  } on SecurityValidationException {
    return null;
  }
}

/// Offline-first local music library provider backed by SQLite.
class LocalCatalogProvider implements MusicCatalogProvider {
  LocalCatalogProvider(this.database);

  final SoundBloomDatabase database;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        providerId: 'local',
        displayName: 'Local Library',
        supportsSearch: true,
        supportsFullTrackPlayback: true,
        supportsMetadata: true,
        supportsArtwork: true,
        supportsArtistAndAlbumInfo: true,
        supportsPlaylists: true,
        supportsSeeking: true,
        supportsOfflineDownloads: true,
        supportsLyrics: true,
        supportsLosslessStreaming: true,
        supportsAudioAnalysis: true,
        supportsRawPcmAccess: true,
      );

  @override
  Future<ProviderSearchResults> search(String query, {int limit = 25}) async {
    final safeLimit = limit.clamp(1, 100);
    final results =
        database.searchTracks(query).take(safeLimit).toList(growable: false);
    return ProviderSearchResults(providerId: capabilities.providerId, tracks: results);
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    final safeLimit = limit.clamp(1, 100);
    return database.getAllTracks().take(safeLimit).toList(growable: false);
  }
}

/// Authorized self-hosted OpenSubsonic / Navidrome provider supporting native FLAC streams.
class OpenSubsonicProvider implements MusicCatalogProvider {
  OpenSubsonicProvider({
    required this.serverUrl,
    required this.username,
    required this.password,
    this.clientName = 'SoundBloom',
  });

  final String serverUrl;
  final String username;
  final String password;
  final String clientName;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        providerId: 'opensubsonic',
        displayName: 'Personal Media Server (OpenSubsonic)',
        supportsSearch: true,
        supportsFullTrackPlayback: true,
        supportsMetadata: true,
        supportsArtwork: true,
        supportsArtistAndAlbumInfo: true,
        supportsPlaylists: true,
        supportsSeeking: true,
        supportsOfflineDownloads: true,
        supportsLyrics: true,
        supportsLosslessStreaming: true,
        supportsAudioAnalysis: true,
        supportsRawPcmAccess: true,
      );

  Map<String, String> buildAuthQuery() {
    final salt = List<int>.generate(8, (_) => Random.secure().nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    // Subsonic token protocol uses salted hash rather than raw plaintext password query param
    final token = md5.convert(utf8.encode('$password$salt')).toString();
    return <String, String>{
      'u': username,
      't': token,
      's': salt,
      'v': '1.16.1',
      'c': clientName,
      'f': 'json',
    };
  }

  Uri buildStreamUri(String songId) {
    final base = SoundBloomUrlSecurity.validateExternalUriSync(
      serverUrl.trim().replaceAll(RegExp(r'/$'), ''),
      allowLocalSelfHosted: true,
    );
    return base.replace(
      path: '${base.path}/rest/stream',
      queryParameters: {
        ...buildAuthQuery(),
        'id': songId,
        'format': 'raw',
      },
    );
  }

  @override
  Future<ProviderSearchResults> search(String query, {int limit = 25}) async {
    if (serverUrl.trim().isEmpty || query.trim().isEmpty) {
      return ProviderSearchResults(providerId: capabilities.providerId);
    }
    final safeLimit = limit.clamp(1, 100);
    try {
      final base = SoundBloomUrlSecurity.validateExternalUriSync(
        serverUrl.trim().replaceAll(RegExp(r'/$'), ''),
        allowLocalSelfHosted: true,
      );
      final uri = base.replace(
        path: '${base.path}/rest/search3',
        queryParameters: {
          ...buildAuthQuery(),
          'query': query,
          'songCount': '$safeLimit',
        },
      );
      final resp = await SoundBloomHttpHelper.fetchTextBounded(
        uri.toString(),
        allowLocalSelfHosted: true,
        maxBytes: 2 * 1024 * 1024,
      );
      if (resp.statusCode != 200) {
        return ProviderSearchResults(
          providerId: capabilities.providerId,
          error: 'OpenSubsonic HTTP ${resp.statusCode}',
        );
      }
      final json = jsonDecode(resp.body) as Map<String, dynamic>;
      final sub = json['subsonic-response'] as Map<String, dynamic>?;
      final search3 = sub?['searchResult3'] as Map<String, dynamic>?;
      final songs = (search3?['song'] as List<dynamic>?) ?? const <dynamic>[];

      final tracks = songs.whereType<Map<String, dynamic>>().map((s) {
        final id = '${s['id']}';
        final suffix = '${s['suffix'] ?? 'flac'}'.toUpperCase();
        final lossless = suffix == 'FLAC' || suffix == 'WAV' || suffix == 'ALAC';
        return Track(
          id: 'subsonic:$id',
          providerId: capabilities.providerId,
          title: '${s['title'] ?? 'Untitled'}',
          artist: '${s['artist'] ?? 'Unknown Artist'}',
          album: '${s['album'] ?? 'Unknown Album'}',
          genre: s['genre'] as String?,
          trackNumber: (s['track'] as num?)?.toInt(),
          duration: Duration(seconds: (s['duration'] as num?)?.toInt() ?? 0),
          format: AudioFormat(
            codec: suffix,
            isLossless: lossless,
            sampleRateHz: (s['samplingRate'] as num?)?.toInt(),
            bitDepth: (s['bitDepth'] as num?)?.toInt(),
            channels: (s['channelCount'] as num?)?.toInt(),
            bitrateKbps: (s['bitRate'] as num?)?.toInt(),
          ),
          sourceUri: buildStreamUri(id).toString(),
        );
      }).toList(growable: false);

      return ProviderSearchResults(
        providerId: capabilities.providerId,
        tracks: tracks,
      );
    } catch (e) {
      return ProviderSearchResults(
        providerId: capabilities.providerId,
        error: PrivacySafeLogger.redact(e.toString()),
      );
    }
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    return const <Track>[];
  }
}

/// Authorized CC0 Internet Radio directory (Radio Browser) supporting global
/// multi-language stations with strict SSRF & stream URL validation.
class RadioBrowserProvider implements MusicCatalogProvider {
  RadioBrowserProvider({this.apiBase = 'https://de1.api.radio-browser.info'});

  final String apiBase;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        providerId: 'radio_browser',
        displayName: 'Global Internet Radio',
        supportsSearch: true,
        supportsFullTrackPlayback: true,
        supportsMetadata: true,
        supportsArtwork: true,
        supportsLosslessStreaming: true,
      );

  @override
  Future<ProviderSearchResults> search(String query, {int limit = 25}) async {
    final safeLimit = limit.clamp(1, 100);
    final url =
        '$apiBase/json/stations/search?name=${Uri.encodeQueryComponent(query)}&limit=$safeLimit&hidebroken=true';
    return _fetchStations(url);
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    final safeLimit = limit.clamp(1, 100);
    final url = (languageOrTag != null && languageOrTag.isNotEmpty)
        ? '$apiBase/json/stations/bylanguage/${Uri.encodeComponent(languageOrTag)}?limit=$safeLimit&hidebroken=true'
        : '$apiBase/json/stations/topvote/$safeLimit';
    final res = await _fetchStations(url);
    return res.tracks;
  }

  Future<ProviderSearchResults> _fetchStations(String rawUrl) async {
    try {
      final resp = await SoundBloomHttpHelper.fetchTextBounded(
        rawUrl,
        maxBytes: 2 * 1024 * 1024,
      );
      if (resp.statusCode != 200) {
        return ProviderSearchResults(
          providerId: capabilities.providerId,
          error: 'Radio Browser HTTP ${resp.statusCode}',
        );
      }
      final decoded = jsonDecode(resp.body) as List<dynamic>;
      final tracks = decoded
          .whereType<Map<String, dynamic>>()
          .map((st) {
            final safeStream = _validatedOptionalMediaUrl(
              st['url_resolved'] as String? ?? st['url'] as String?,
              allowHttpStream: true,
            );
            if (safeStream == null) return null;
            final safeArtwork = _validatedOptionalMediaUrl(
              st['favicon'] as String?,
              allowHttpStream: false,
            );
            final codec = '${st['codec'] ?? 'MP3'}'.toUpperCase();
            final lossless = codec.contains('FLAC');
            return Track(
              id: 'radio:${st['stationuuid']}',
              providerId: capabilities.providerId,
              title: '${st['name'] ?? 'Radio Station'}'.trim(),
              artist: '${st['country'] ?? 'Live Broadcast'}',
              album: '${st['tags'] ?? 'Internet Radio'}',
              genre: st['language'] as String?,
              duration: Duration.zero,
              format: AudioFormat(
                codec: codec.isEmpty ? 'STREAM' : codec,
                isLossless: lossless,
                bitrateKbps: (st['bitrate'] as num?)?.toInt(),
              ),
              sourceUri: safeStream,
              artworkUri: safeArtwork,
            );
          })
          .whereType<Track>()
          .toList(growable: false);

      return ProviderSearchResults(
        providerId: capabilities.providerId,
        tracks: tracks,
      );
    } catch (e) {
      return ProviderSearchResults(
        providerId: capabilities.providerId,
        error: PrivacySafeLogger.redact(e.toString()),
      );
    }
  }
}

/// Authorized open independent music catalog via Audius REST API (HTTPS & SSRF-protected).
class AudiusCatalogProvider implements MusicCatalogProvider {
  AudiusCatalogProvider({
    this.discoveryNode = 'https://discoveryprovider.audius.co',
    this.appName = 'SoundBloom',
  });

  final String discoveryNode;
  final String appName;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        providerId: 'audius',
        displayName: 'Audius Independent Catalog',
        supportsSearch: true,
        supportsFullTrackPlayback: true,
        supportsMetadata: true,
        supportsArtwork: true,
        supportsArtistAndAlbumInfo: true,
        supportsSeeking: true,
        supportsAudioAnalysis: true,
      );

  @override
  Future<ProviderSearchResults> search(String query, {int limit = 25}) async {
    final safeLimit = limit.clamp(1, 100);
    final url =
        '$discoveryNode/v1/tracks/search?query=${Uri.encodeQueryComponent(query)}&app_name=$appName';
    return _fetchTracks(url, limit: safeLimit);
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    final safeLimit = limit.clamp(1, 100);
    final url = '$discoveryNode/v1/tracks/trending?app_name=$appName';
    final res = await _fetchTracks(url, limit: safeLimit);
    return res.tracks;
  }

  Future<ProviderSearchResults> _fetchTracks(String rawUrl, {required int limit}) async {
    try {
      final base = SoundBloomUrlSecurity.validateExternalUriSync(discoveryNode);
      final resp = await SoundBloomHttpHelper.fetchTextBounded(
        rawUrl,
        maxBytes: 2 * 1024 * 1024,
      );
      if (resp.statusCode != 200) {
        return ProviderSearchResults(
          providerId: capabilities.providerId,
          error: 'Audius HTTP ${resp.statusCode}',
        );
      }
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      final list = (decoded['data'] as List<dynamic>?) ?? const <dynamic>[];

      final tracks = list
          .whereType<Map<String, dynamic>>()
          .where((item) => item['is_streamable'] != false)
          .take(limit)
          .map((item) {
        final rawId = '${item['id']}'.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '');
        final user = item['user'] as Map<String, dynamic>?;
        final artwork = item['artwork'] as Map<String, dynamic>?;
        final safeArt = _validatedOptionalMediaUrl(
          artwork?['480x480'] as String?,
          allowHttpStream: false,
        );
        return Track(
          id: 'audius:$rawId',
          providerId: capabilities.providerId,
          title: '${item['title'] ?? 'Untitled'}',
          artist: '${user?['name'] ?? 'Independent Artist'}',
          album: '${item['mood'] ?? item['genre'] ?? 'Audius'}',
          genre: item['genre'] as String?,
          duration: Duration(seconds: (item['duration'] as num?)?.toInt() ?? 0),
          format: const AudioFormat(
            codec: 'MP3',
            isLossless: false,
            bitrateKbps: 320,
          ),
          sourceUri: '$base/v1/tracks/$rawId/stream?app_name=$appName',
          artworkUri: safeArt,
        );
      }).toList(growable: false);

      return ProviderSearchResults(
        providerId: capabilities.providerId,
        tracks: tracks,
      );
    } catch (e) {
      return ProviderSearchResults(
        providerId: capabilities.providerId,
        error: PrivacySafeLogger.redact(e.toString()),
      );
    }
  }
}
