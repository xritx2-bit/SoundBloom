import 'dart:convert';

import 'package:app_core/app_core.dart';

import 'lyrics_parser.dart';

/// Looks up synchronized LRC or plain lyrics from the open LRCLIB API
/// over SSRF-validated HTTPS with bounded caching, rate-limit protection,
/// and request cancellation tokens.
class LrclibLyricsClient {
  LrclibLyricsClient({this.baseUrl = 'https://lrclib.net'});

  final String baseUrl;
  final Map<String, ParsedLyrics?> _cache = <String, ParsedLyrics?>{};
  DateTime? _rateLimitedUntil;

  String _cacheKey(String title, String artist, Duration? duration) {
    final sec = duration == null ? 0 : (duration.inSeconds ~/ 2) * 2;
    return '${title.trim().toLowerCase()}|${artist.trim().toLowerCase()}|$sec';
  }

  static const Map<String, String> _requestHeaders = <String, String>{
    'User-Agent': 'SoundBloom/0.1.0 (https://github.com/xritx2-bit/SoundBloom)',
  };

  void clearCache() => _cache.clear();

  Future<ParsedLyrics?> fetchLyrics({
    required String title,
    required String artist,
    String? album,
    Duration? duration,
    bool forceRefresh = false,
    bool Function()? isCancelled,
  }) async {
    final cleanTitle = title.trim();
    final cleanArtist = artist.trim();
    if (cleanTitle.isEmpty) return null;

    final key = _cacheKey(cleanTitle, cleanArtist, duration);
    if (!forceRefresh && _cache.containsKey(key)) {
      return _cache[key];
    }

    if (_rateLimitedUntil != null && DateTime.now().isBefore(_rateLimitedUntil!)) {
      return null;
    }

    try {
      SoundBloomUrlSecurity.validateExternalUriSync(baseUrl);
      if (isCancelled?.call() == true) return null;

      // Step 1: Exact `/api/get` lookup when artist is known
      if (cleanArtist.isNotEmpty && cleanArtist.toLowerCase() != 'unknown artist') {
        final params = <String, String>{
          'track_name': cleanTitle,
          'artist_name': cleanArtist,
          if (album != null &&
              album.trim().isNotEmpty &&
              album.toLowerCase() != 'unknown album')
            'album_name': album.trim(),
          if (duration != null && duration.inSeconds > 0)
            'duration': '${duration.inSeconds}',
        };
        final exactUri = SoundBloomUrlSecurity.validateExternalUriSync(baseUrl)
            .replace(path: '/api/get', queryParameters: params);
        final exact = await _fetchFromUri(exactUri, isCancelled: isCancelled);
        if (exact != null) {
          _remember(key, exact);
          return exact;
        }
      }

      if (isCancelled?.call() == true) return null;

      // Step 2: Authorized fallback `/api/search` matching metadata & closest duration
      final searchUri = SoundBloomUrlSecurity.validateExternalUriSync(baseUrl)
          .replace(
        path: '/api/search',
        queryParameters: <String, String>{
          'track_name': cleanTitle,
          if (cleanArtist.isNotEmpty &&
              cleanArtist.toLowerCase() != 'unknown artist')
            'artist_name': cleanArtist,
        },
      );
      final searchResp = await SoundBloomHttpHelper.fetchTextBounded(
        searchUri.toString(),
        headers: _requestHeaders,
        maxBytes: 256 * 1024,
        timeout: const Duration(seconds: 6),
      );
      if (isCancelled?.call() == true) return null;
      if (searchResp.statusCode == 429) {
        _rateLimitedUntil = DateTime.now().add(const Duration(seconds: 30));
        return null;
      }
      if (searchResp.statusCode == 200) {
        final list = jsonDecode(searchResp.body) as List<dynamic>;
        Map<String, dynamic>? bestSynced;
        Map<String, dynamic>? bestPlain;
        for (final item in list.whereType<Map<String, dynamic>>()) {
          final itemDur = (item['duration'] as num?)?.toInt();
          if (duration != null &&
              duration.inSeconds > 5 &&
              itemDur != null &&
              (itemDur - duration.inSeconds).abs() > 12) {
            continue;
          }
          final synced = (item['syncedLyrics'] as String?)?.trim() ?? '';
          final plain = (item['plainLyrics'] as String?)?.trim() ?? '';
          if (synced.isNotEmpty && bestSynced == null) {
            bestSynced = item;
          } else if (plain.isNotEmpty && bestPlain == null) {
            bestPlain = item;
          }
        }
        final chosen = bestSynced ?? bestPlain;
        if (chosen != null) {
          final parsed = _parseApiRecord(chosen);
          if (parsed != null) {
            _remember(key, parsed);
            return parsed;
          }
        }
      }

      _remember(key, null);
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<ParsedLyrics?> _fetchFromUri(
    Uri uri, {
    bool Function()? isCancelled,
  }) async {
    final resp = await SoundBloomHttpHelper.fetchTextBounded(
      uri.toString(),
      headers: _requestHeaders,
      maxBytes: 256 * 1024,
      timeout: const Duration(seconds: 6),
    );
    if (isCancelled?.call() == true) return null;
    if (resp.statusCode == 429) {
      _rateLimitedUntil = DateTime.now().add(const Duration(seconds: 30));
      return null;
    }
    if (resp.statusCode != 200) return null;
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    return _parseApiRecord(data);
  }

  ParsedLyrics? _parseApiRecord(Map<String, dynamic> data) {
    final synced = (data['syncedLyrics'] as String?)?.trim();
    if (synced != null && synced.isNotEmpty) {
      return LyricsParser.parseLrc(synced);
    }
    final plain = (data['plainLyrics'] as String?)?.trim();
    if (plain != null && plain.isNotEmpty) {
      return LyricsParser.parseAuto(plain);
    }
    return null;
  }

  void _remember(String key, ParsedLyrics? parsed) {
    if (_cache.length >= 120) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = parsed;
  }
}
