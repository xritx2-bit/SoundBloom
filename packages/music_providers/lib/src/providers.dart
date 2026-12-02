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
        supportsFullTrackPlayback: false,
        supportsLiveRadio: true,
        supportsMetadata: true,
        supportsArtwork: true,
        supportsLosslessStreaming: false,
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
            final rawBitrate = (st['bitrate'] as num?)?.toInt();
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
                bitrateKbps: rawBitrate != null && rawBitrate > 0 ? rawBitrate : null,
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

/// Authorized Internet Archive Audio & Live Music Archive provider
/// supporting public-domain and Creative Commons full-track FLAC/MP3 streaming
/// with no API key required and strict HTTPS/SSRF validation.
class InternetArchiveCatalogProvider implements MusicCatalogProvider {
  InternetArchiveCatalogProvider({this.baseUrl = 'https://archive.org'});

  final String baseUrl;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        providerId: 'internet_archive',
        displayName: 'Internet Archive Audio',
        supportsSearch: true,
        supportsFullTrackPlayback: true,
        supportsMetadata: true,
        supportsArtwork: true,
        supportsSeeking: true,
        supportsOfflineDownloads: true,
        supportsLosslessStreaming: true,
      );

  /// Verifies that an Internet Archive search document has clear Creative Commons,
  /// Public Domain, or open live-music redistribution rights and is not access-restricted.
  static bool isOpenLicenseDoc(Map<String, dynamic> doc) {
    final restricted = '${doc['access-restricted-item'] ?? ''}'.toLowerCase().trim();
    if (restricted == 'true' || restricted == '1') return false;

    final rawCollections = doc['collection'];
    final collections = rawCollections is List
        ? rawCollections.map((e) => '$e'.toLowerCase()).join(' ')
        : '${rawCollections ?? ''}'.toLowerCase();
    for (final blocked in const [
      'inlibrary',
      'printdisabled',
      'stream_only',
      'lending',
    ]) {
      if (collections.contains(blocked)) return false;
    }

    final licenseUrl = '${doc['licenseurl'] ?? ''}'.toLowerCase().trim();
    final rights = '${doc['rights'] ?? ''}'.toLowerCase().trim();
    if (licenseUrl.contains('creativecommons.org') ||
        licenseUrl.contains('publicdomain')) {
      return true;
    }
    if (rights.contains('creative commons') ||
        rights.contains('public domain') ||
        rights.contains('cc0') ||
        rights.contains('cc-by') ||
        rights.contains('no known copyright')) {
      return true;
    }
    if (collections.contains('etree') ||
        collections.contains('librivoxaudio')) {
      return true;
    }
    return false;
  }

  @override
  Future<ProviderSearchResults> search(String query, {int limit = 10}) async {
    if (query.trim().isEmpty) {
      return ProviderSearchResults(providerId: capabilities.providerId);
    }
    final safeLimit = limit.clamp(1, 20);
    final escaped = query.trim().replaceAll('"', '');
    final searchUrl =
        '$baseUrl/advancedsearch.php?q=mediatype:(audio)+AND+title:("${Uri.encodeQueryComponent(escaped)}")'
        '&fl[]=identifier,title,creator,downloads,licenseurl,rights,collection,access-restricted-item'
        '&rows=$safeLimit&output=json';
    return _fetchItems(searchUrl);
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 10}) async {
    final safeLimit = limit.clamp(1, 20);
    final url =
        '$baseUrl/advancedsearch.php?q=collection:(etree)+AND+mediatype:(audio)'
        '&sort[]=downloads+desc'
        '&fl[]=identifier,title,creator,downloads,licenseurl,rights,collection,access-restricted-item'
        '&rows=$safeLimit&output=json';
    final res = await _fetchItems(url);
    return res.tracks;
  }

  Future<ProviderSearchResults> _fetchItems(String searchUrl) async {
    try {
      SoundBloomUrlSecurity.validateExternalUriSync(baseUrl);
      final resp = await SoundBloomHttpHelper.fetchTextBounded(
        searchUrl,
        maxBytes: 1024 * 1024,
      );
      if (resp.statusCode != 200) {
        return ProviderSearchResults(
          providerId: capabilities.providerId,
          error: 'Internet Archive HTTP ${resp.statusCode}',
        );
      }
      final root = jsonDecode(resp.body) as Map<String, dynamic>;
      final docs = ((root['response'] as Map<String, dynamic>?)?['docs']
              as List<dynamic>?) ??
          const <dynamic>[];

      final tracks = <Track>[];
      for (final doc in docs
          .whereType<Map<String, dynamic>>()
          .where(isOpenLicenseDoc)
          .take(6)) {
        final id = '${doc['identifier'] ?? ''}'
            .replaceAll(RegExp(r'[^a-zA-Z0-9_\-.]'), '');
        if (id.isEmpty) continue;
        final itemTrack = await _resolveFirstAudioTrack(
          identifier: id,
          fallbackTitle: '${doc['title'] ?? id}',
          fallbackArtist: '${doc['creator'] ?? 'Internet Archive'}',
        );
        if (itemTrack != null) {
          tracks.add(itemTrack);
        }
      }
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

  Future<Track?> _resolveFirstAudioTrack({
    required String identifier,
    required String fallbackTitle,
    required String fallbackArtist,
  }) async {
    try {
      final metaResp = await SoundBloomHttpHelper.fetchTextBounded(
        '$baseUrl/metadata/$identifier/files',
        maxBytes: 1024 * 1024,
      );
      if (metaResp.statusCode != 200) return null;
      final parsed = jsonDecode(metaResp.body) as Map<String, dynamic>;
      final files = (parsed['result'] as List<dynamic>?) ?? const <dynamic>[];

      Map<String, dynamic>? bestFlac;
      Map<String, dynamic>? bestMp3;
      for (final f in files.whereType<Map<String, dynamic>>()) {
        final isPrivate = '${f['private'] ?? ''}'.toLowerCase().trim() == 'true';
        if (isPrivate) continue;
        final fmt = '${f['format'] ?? ''}'.toLowerCase();
        final name = '${f['name'] ?? ''}';
        if (name.isEmpty) continue;
        if (bestFlac == null && fmt.contains('flac')) {
          bestFlac = f;
        } else if (bestMp3 == null &&
            (fmt.contains('mp3') || name.toLowerCase().endsWith('.mp3'))) {
          bestMp3 = f;
        }
      }
      final chosen = bestFlac ?? bestMp3;
      if (chosen == null) return null;

      final fileName = '${chosen['name']}';
      final encodedName =
          fileName.split('/').map(Uri.encodeComponent).join('/');
      final streamUri = _validatedOptionalMediaUrl(
        '$baseUrl/download/$identifier/$encodedName',
        allowHttpStream: false,
      );
      if (streamUri == null) return null;

      final isFlac = bestFlac != null;
      final durSec = double.tryParse('${chosen['length'] ?? '0'}') ?? 0.0;
      final parsedBitrate = int.tryParse('${chosen['bitrate'] ?? ''}');
      return Track(
        id: 'archive:$identifier:$fileName',
        providerId: capabilities.providerId,
        title: '${chosen['title'] ?? fallbackTitle}'.trim(),
        artist: '${chosen['artist'] ?? fallbackArtist}'.trim(),
        album: fallbackTitle.trim(),
        duration: Duration(milliseconds: (durSec * 1000).round()),
        format: AudioFormat(
          codec: isFlac ? 'FLAC' : 'MP3',
          isLossless: isFlac,
          bitrateKbps:
              parsedBitrate != null && parsedBitrate > 0 ? parsedBitrate : null,
        ),
        sourceUri: streamUri,
        artworkUri: '$baseUrl/services/img/$identifier',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Authorized Creative Commons full-track streaming via Jamendo API v3.
/// Requires a registered Jamendo developer `clientId` (`JAMENDO_CLIENT_ID`).
class JamendoCatalogProvider implements MusicCatalogProvider {
  JamendoCatalogProvider({
    required this.clientId,
    this.apiBase = 'https://api.jamendo.com',
  });

  final String clientId;
  final String apiBase;

  @override
  ProviderCapabilities get capabilities => const ProviderCapabilities(
        providerId: 'jamendo',
        displayName: 'Jamendo Creative Commons',
        supportsSearch: true,
        supportsFullTrackPlayback: true,
        supportsMetadata: true,
        supportsArtwork: true,
        supportsSeeking: true,
        supportsOfflineDownloads: true,
        supportsLosslessStreaming: true,
      );

  @override
  Future<ProviderSearchResults> search(String query, {int limit = 25}) async {
    if (clientId.trim().isEmpty || query.trim().isEmpty) {
      return ProviderSearchResults(providerId: capabilities.providerId);
    }
    final safeLimit = limit.clamp(1, 50);
    final url =
        '$apiBase/v3.0/tracks/?client_id=${Uri.encodeQueryComponent(clientId)}'
        '&format=json&limit=$safeLimit&namesearch=${Uri.encodeQueryComponent(query)}'
        '&audioformat=flac';
    return _fetch(url);
  }

  @override
  Future<List<Track>> fetchTrending({String? languageOrTag, int limit = 25}) async {
    if (clientId.trim().isEmpty) return const <Track>[];
    final safeLimit = limit.clamp(1, 50);
    final url =
        '$apiBase/v3.0/tracks/?client_id=${Uri.encodeQueryComponent(clientId)}'
        '&format=json&limit=$safeLimit&order=popularity_week&audioformat=mp32';
    final res = await _fetch(url);
    return res.tracks;
  }

  Future<ProviderSearchResults> _fetch(String url) async {
    try {
      SoundBloomUrlSecurity.validateExternalUriSync(apiBase);
      final resp = await SoundBloomHttpHelper.fetchTextBounded(url, maxBytes: 2 * 1024 * 1024);
      if (resp.statusCode != 200) {
        return ProviderSearchResults(
          providerId: capabilities.providerId,
          error: 'Jamendo HTTP ${resp.statusCode}',
        );
      }
      final root = jsonDecode(resp.body) as Map<String, dynamic>;
      final list = (root['results'] as List<dynamic>?) ?? const <dynamic>[];
      final tracks = list.whereType<Map<String, dynamic>>().map((t) {
        final audio = _validatedOptionalMediaUrl(
          t['audio'] as String?,
          allowHttpStream: false,
        );
        if (audio == null) return null;
        final art = _validatedOptionalMediaUrl(
          t['album_image'] as String?,
          allowHttpStream: false,
        );
        final isFlac = audio.toLowerCase().contains('flac');
        return Track(
          id: 'jamendo:${t['id']}',
          providerId: capabilities.providerId,
          title: '${t['name'] ?? 'Untitled'}',
          artist: '${t['artist_name'] ?? 'Independent Artist'}',
          album: '${t['album_name'] ?? 'Jamendo'}',
          duration: Duration(seconds: (t['duration'] as num?)?.toInt() ?? 0),
          format: AudioFormat(
            codec: isFlac ? 'FLAC' : 'MP3',
            isLossless: isFlac,
          ),
          sourceUri: audio,
          artworkUri: art,
        );
      }).whereType<Track>().toList(growable: false);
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
