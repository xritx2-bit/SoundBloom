import 'dart:convert';
import 'dart:io';

import 'package:app_core/app_core.dart';

import 'sb_theme.dart';
import 'workshop_validator.dart';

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
/// and optional HTTPS-only validated Workshop registry sync).
class SoundBloomWorkshopRepository {
  SoundBloomWorkshopRepository({this.endpointBaseUrl});

  final String? endpointBaseUrl;

  Future<void> exportSbThemeFile(
    SoundBloomThemeConfig config,
    String filePath,
  ) async {
    await File(filePath).writeAsString(config.exportSbThemeJson());
  }

  Future<SoundBloomThemeConfig> importSbThemeFile(String filePath) async {
    final f = File(filePath);
    if (!await f.exists()) {
      throw FileSystemException('Theme file does not exist', filePath);
    }
    final size = await f.length();
    if (size > 65536) {
      throw const FormatException('Theme file exceeds 64 KB limit.');
    }
    final raw = await f.readAsString();
    return SoundBloomThemeConfig.parseSbThemeJson(raw);
  }

  /// Publishes a validated `.sbtheme` JSON package to a configured Workshop server.
  Future<WorkshopThemeListing> publishToWorkshop(
    SoundBloomThemeConfig config, {
    String? authToken,
    bool allowLocalTestEndpoint = false,
  }) async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) {
      throw StateError(
        'Community Workshop backend URL is not configured; use local .sbtheme export.',
      );
    }
    final cleanBase = base.trim().replaceAll(RegExp(r'/$'), '');
    final url = '$cleanBase/api/v1/workshop/themes';
    final res = await SoundBloomHttpHelper.fetchTextBounded(
      url,
      method: 'POST',
      allowLocalSelfHosted: allowLocalTestEndpoint,
      maxBytes: 256 * 1024,
      headers: <String, String>{
        if (authToken != null && authToken.isNotEmpty)
          HttpHeaders.authorizationHeader: 'Bearer $authToken',
      },
      jsonBody: jsonEncode(<String, Object?>{
        'name': WorkshopPackageValidator.sanitizeWorkshopMetadataText(config.name, maxLength: 80),
        'author': WorkshopPackageValidator.sanitizeWorkshopMetadataText(config.author, maxLength: 60),
        'themeJson': config.exportSbThemeJson(),
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException(
        'Workshop publish failed (${res.statusCode}): ${PrivacySafeLogger.redact(res.body)}',
      );
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    return WorkshopThemeListing(
      id: WorkshopPackageValidator.sanitizeWorkshopMetadataText('${json['id']}', maxLength: 64),
      name: WorkshopPackageValidator.sanitizeWorkshopMetadataText('${json['name']}', maxLength: 80),
      author: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
        '${json['author'] ?? config.author}',
        maxLength: 60,
      ),
      themeJson: json['themeJson'] as String,
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
    );
  }

  /// Downloads and strictly validates community `.sbtheme` listings from a Workshop backend.
  Future<List<WorkshopThemeListing>> fetchWorkshopThemes({
    bool allowLocalTestEndpoint = false,
  }) async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) return const <WorkshopThemeListing>[];
    final cleanBase = base.trim().replaceAll(RegExp(r'/$'), '');
    final url = '$cleanBase/api/v1/workshop/themes';

    final res = await SoundBloomHttpHelper.fetchTextBounded(
      url,
      allowLocalSelfHosted: allowLocalTestEndpoint,
      maxBytes: 2 * 1024 * 1024,
    );
    if (res.statusCode != 200) return const <WorkshopThemeListing>[];

    final list = jsonDecode(res.body) as List<dynamic>;
    final validated = <WorkshopThemeListing>[];
    for (final item in list.whereType<Map<String, dynamic>>()) {
      final rawThemeJson = item['themeJson'] as String?;
      if (rawThemeJson == null) continue;
      try {
        // Validate every remote listing before returning to UI
        SoundBloomThemeConfig.parseSbThemeJson(rawThemeJson);
        validated.add(
          WorkshopThemeListing(
            id: WorkshopPackageValidator.sanitizeWorkshopMetadataText('${item['id']}', maxLength: 64),
            name: WorkshopPackageValidator.sanitizeWorkshopMetadataText('${item['name']}', maxLength: 80),
            author: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
              '${item['author'] ?? 'Community'}',
              maxLength: 60,
            ),
            themeJson: rawThemeJson,
            downloads: (item['downloads'] as num?)?.toInt() ?? 0,
          ),
        );
      } on FormatException {
        // Skip tampered or invalid theme entries cleanly
      }
    }
    return List.unmodifiable(validated);
  }
}
