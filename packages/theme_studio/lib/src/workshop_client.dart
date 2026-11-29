import 'dart:convert';
import 'dart:io';

import 'sb_theme.dart';

class WorkshopThemeListing {
  const WorkshopThemeListing({
    required this.id,
    required this.name,
    required this.author,
    required this.themeJson,
    this.downloads = 0,
    this.publishedAtIso = '',
  });

  final String id;
  final String name;
  final String author;
  final String themeJson;
  final int downloads;
  final String publishedAtIso;
}

/// Community SoundBloom Workshop package store (`.sbtheme` file export/import
/// and optional remote Workshop registry sync when configured).
class SoundBloomWorkshopRepository {
  SoundBloomWorkshopRepository({this.endpointBaseUrl});

  final String? endpointBaseUrl;

  Future<void> exportSbThemeFile(
      SoundBloomThemeConfig config, String filePath) async {
    await File(filePath).writeAsString(config.exportSbThemeJson());
  }

  Future<SoundBloomThemeConfig> importSbThemeFile(String filePath) async {
    final raw = await File(filePath).readAsString();
    return SoundBloomThemeConfig.parseSbThemeJson(raw);
  }

  /// Publishes a validated `.sbtheme` JSON package to a configured Workshop server.
  Future<WorkshopThemeListing> publishToWorkshop(
    SoundBloomThemeConfig config, {
    String? authToken,
  }) async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) {
      throw StateError(
        'Community Workshop backend URL is not configured; use local .sbtheme export.',
      );
    }
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse('$base/api/v1/workshop/themes'));
      req.headers.contentType = ContentType.json;
      if (authToken != null && authToken.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $authToken');
      }
      req.write(jsonEncode({
        'name': config.name,
        'author': config.author,
        'themeJson': config.exportSbThemeJson(),
      }));
      final resp = await req.close();
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('Workshop publish failed (${resp.statusCode}): $body');
      }
      final json = jsonDecode(body) as Map<String, dynamic>;
      return WorkshopThemeListing(
        id: json['id'] as String,
        name: json['name'] as String,
        author: json['author'] as String? ?? config.author,
        themeJson: json['themeJson'] as String,
        downloads: (json['downloads'] as num?)?.toInt() ?? 0,
      );
    } finally {
      client.close();
    }
  }

  /// Downloads community `.sbtheme` listings from a configured Workshop backend.
  Future<List<WorkshopThemeListing>> fetchWorkshopThemes() async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) return const <WorkshopThemeListing>[];
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse('$base/api/v1/workshop/themes'));
      final resp = await req.close();
      if (resp.statusCode != 200) return const <WorkshopThemeListing>[];
      final body = await resp.transform(utf8.decoder).join();
      final list = jsonDecode(body) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().map((item) {
        return WorkshopThemeListing(
          id: item['id'] as String,
          name: item['name'] as String,
          author: item['author'] as String? ?? 'Community',
          themeJson: item['themeJson'] as String,
          downloads: (item['downloads'] as num?)?.toInt() ?? 0,
        );
      }).toList(growable: false);
    } finally {
      client.close();
    }
  }
}
