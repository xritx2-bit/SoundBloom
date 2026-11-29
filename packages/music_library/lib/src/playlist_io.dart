import 'dart:io';

import 'package:app_core/app_core.dart';

/// M3U / M3U8 playlist import and export utilities.
abstract final class PlaylistIo {
  static String exportM3u8(String playlistName, List<Track> tracks) {
    final buffer = StringBuffer('#EXTM3U\n#PLAYLIST:$playlistName\n');
    for (final track in tracks) {
      final uri = track.sourceUri;
      if (uri == null || uri.isEmpty) continue;
      buffer.writeln(
        '#EXTINF:${track.duration.inSeconds},${track.artist} - ${track.title}',
      );
      buffer.writeln(uri);
    }
    return buffer.toString();
  }

  static Future<List<String>> importM3uPaths(String filePath) async {
    final lines = await File(filePath).readAsLines();
    return lines
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('#'))
        .toList(growable: false);
  }
}
