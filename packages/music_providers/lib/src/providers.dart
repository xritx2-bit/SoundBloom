import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:app_core/app_core.dart';
import 'package:crypto/crypto.dart';
import 'package:local_storage/local_storage.dart';

import 'provider_interface.dart';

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
    final results = database.searchTracks(query).take(limit).toList(growable: false);
    return ProviderSearchResults(providerId: capabilities.providerId, tracks: results);
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    return database.getAllTracks().take(limit).toList(growable: false);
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
    final base = Uri.parse(serverUrl.trim().replaceAll(RegExp(r'/$'), ''));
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
    final client = HttpClient();
    try {
      final base = Uri.parse(serverUrl.trim().replaceAll(RegExp(r'/$'), ''));
      final uri = base.replace(
        path: '${base.path}/rest/search3',
        queryParameters: {
          ...buildAuthQuery(),
          'query': query,
          'songCount': '$limit',
        },
      );
      final req = await client.getUrl(uri);
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) {
        return ProviderSearchResults(
          providerId: capabilities.providerId,
          error: 'OpenSubsonic HTTP ${resp.statusCode}',
        );
      }
      final json = jsonDecode(body) as Map<String, dynamic>;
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
        error: e.toString(),
      );
    } finally {
      client.close();
    }
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    return const <Track>[];
  }
}

/// Authorized CC0 Internet Radio directory (Radio Browser) supporting global
/// multi-language stations (Hindi, Punjabi, English, Korean, Japanese, lossless FLAC radio).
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
    final uri = Uri.parse(
      '$apiBase/json/stations/search?name=${Uri.encodeQueryComponent(query)}&limit=$limit&hidebroken=true',
    );
    return _fetchStations(uri);
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    final uri = (languageOrTag != null && languageOrTag.isNotEmpty)
        ? Uri.parse(
            '$apiBase/json/stations/bylanguage/${Uri.encodeComponent(languageOrTag)}?limit=$limit&hidebroken=true',
          )
        : Uri.parse('$apiBase/json/stations/topvote/$limit');
    final res = await _fetchStations(uri);
    return res.tracks;
  }

  Future<ProviderSearchResults> _fetchStations(Uri uri) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'SoundBloom/0.1');
      final resp = await req.close();
      if (resp.statusCode != 200) {
        return ProviderSearchResults(
          providerId: capabilities.providerId,
          error: 'Radio Browser HTTP ${resp.statusCode}',
        );
      }
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as List<dynamic>;
      final tracks = decoded.whereType<Map<String, dynamic>>().map((st) {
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
          sourceUri: st['url_resolved'] as String? ?? st['url'] as String?,
          artworkUri: (st['favicon'] as String?)?.isNotEmpty == true
              ? st['favicon'] as String
              : null,
        );
      }).toList(growable: false);

      return ProviderSearchResults(
        providerId: capabilities.providerId,
        tracks: tracks,
      );
    } catch (e) {
      return ProviderSearchResults(
        providerId: capabilities.providerId,
        error: e.toString(),
      );
    } finally {
      client.close();
    }
  }
}

/// Authorized open independent music catalog via Audius REST API.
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
    final uri = Uri.parse(
      '$discoveryNode/v1/tracks/search?query=${Uri.encodeQueryComponent(query)}&app_name=$appName',
    );
    return _fetchTracks(uri, limit: limit);
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    final uri = Uri.parse('$discoveryNode/v1/tracks/trending?app_name=$appName');
    final res = await _fetchTracks(uri, limit: limit);
    return res.tracks;
  }

  Future<ProviderSearchResults> _fetchTracks(Uri uri, {required int limit}) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(uri);
      final resp = await req.close();
      if (resp.statusCode != 200) {
        return ProviderSearchResults(
          providerId: capabilities.providerId,
          error: 'Audius HTTP ${resp.statusCode}',
        );
      }
      final body = await resp.transform(utf8.decoder).join();
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final list = (decoded['data'] as List<dynamic>?) ?? const <dynamic>[];

      final tracks = list
          .whereType<Map<String, dynamic>>()
          .where((item) => item['is_streamable'] != false)
          .take(limit)
          .map((item) {
        final id = '${item['id']}';
        final user = item['user'] as Map<String, dynamic>?;
        final artwork = item['artwork'] as Map<String, dynamic>?;
        return Track(
          id: 'audius:$id',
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
          sourceUri: '$discoveryNode/v1/tracks/$id/stream?app_name=$appName',
          artworkUri: artwork?['480x480'] as String?,
        );
      }).toList(growable: false);

      return ProviderSearchResults(
        providerId: capabilities.providerId,
        tracks: tracks,
      );
    } catch (e) {
      return ProviderSearchResults(
        providerId: capabilities.providerId,
        error: e.toString(),
      );
    } finally {
      client.close();
    }
  }
}
