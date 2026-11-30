import 'dart:convert';

import 'package:app_core/app_core.dart';

import 'lyrics_parser.dart';

/// Looks up synchronized LRC or plain lyrics from the open LRCLIB API
/// over SSRF-validated HTTPS when local sidecar lyrics are absent.
class LrclibLyricsClient {
  const LrclibLyricsClient({this.baseUrl = 'https://lrclib.net'});

  final String baseUrl;

  Future<ParsedLyrics?> fetchLyrics({
    required String title,
    required String artist,
    String? album,
    Duration? duration,
  }) async {
    if (title.trim().isEmpty || artist.trim().isEmpty) return null;
    try {
      final params = <String, String>{
        'track_name': title.trim(),
        'artist_name': artist.trim(),
        if (album != null && album.trim().isNotEmpty) 'album_name': album.trim(),
        if (duration != null && duration.inSeconds > 0)
          'duration': '${duration.inSeconds}',
      };
      final uri = SoundBloomUrlSecurity.validateExternalUriSync(baseUrl).replace(
        path: '/api/get',
        queryParameters: params,
      );
      final resp = await SoundBloomHttpHelper.fetchTextBounded(
        uri.toString(),
        maxBytes: 256 * 1024,
        timeout: const Duration(seconds: 6),
      );
      if (resp.statusCode != 200) return null;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final synced = (data['syncedLyrics'] as String?)?.trim();
      if (synced != null && synced.isNotEmpty) {
        return LyricsParser.parseLrc(synced);
      }
      final plain = (data['plainLyrics'] as String?)?.trim();
      if (plain != null && plain.isNotEmpty) {
        return LyricsParser.parseAuto(plain);
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
