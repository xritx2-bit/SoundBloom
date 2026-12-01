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
    this.authorId = '',
    this.description = '',
    this.category = 'Custom',
    this.version = '1.0.0',
    this.downloads = 0,
    this.ratingAvg = 0.0,
    this.ratingCount = 0,
    this.publishedAtIso = '',
  });

  final String id;
  final String name;
  final String author;
  final String themeJson;
  final String authorId;
  final String description;
  final String category;
  final String version;
  final int downloads;
  final double ratingAvg;
  final int ratingCount;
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
    String search = '',
    String sort = 'recent',
    String authorId = '',
    bool allowLocalTestEndpoint = false,
  }) async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) return const <WorkshopThemeListing>[];
    final cleanBase = base.trim().replaceAll(RegExp(r'/$'), '');
    final qp = <String, String>{
      if (search.trim().isNotEmpty) 'search': search.trim(),
      if (sort.trim().isNotEmpty) 'sort': sort.trim(),
      if (authorId.trim().isNotEmpty) 'author_id': authorId.trim(),
    };
    final queryStr = qp.isEmpty
        ? ''
        : '?${qp.entries.map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
    final url = '$cleanBase/api/v1/workshop/themes$queryStr';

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
        final parsed = SoundBloomThemeConfig.parseSbThemeJson(rawThemeJson);
        validated.add(
          WorkshopThemeListing(
            id: WorkshopPackageValidator.sanitizeWorkshopMetadataText('${item['id']}', maxLength: 64),
            name: WorkshopPackageValidator.sanitizeWorkshopMetadataText('${item['name']}', maxLength: 80),
            author: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
              '${item['author'] ?? 'Community'}',
              maxLength: 60,
            ),
            authorId: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
              '${item['authorId'] ?? ''}',
              maxLength: 64,
            ),
            description: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
              '${item['description'] ?? parsed.description}',
              maxLength: 240,
            ),
            category: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
              parsed.category,
              maxLength: 32,
            ),
            version: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
              '${item['version'] ?? '1.0.0'}',
              maxLength: 24,
            ),
            themeJson: rawThemeJson,
            downloads: (item['downloads'] as num?)?.toInt() ?? 0,
            ratingAvg: (item['ratingAvg'] as num?)?.toDouble() ?? 0.0,
            ratingCount: (item['ratingCount'] as num?)?.toInt() ?? 0,
          ),
        );
      } on FormatException {
        // Skip tampered or invalid theme entries cleanly
      }
    }
    return List.unmodifiable(validated);
  }

  Future<void> deleteRemoteTheme({
    required String themeId,
    required String authToken,
    bool allowLocalTestEndpoint = false,
  }) async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) return;
    final safeId = themeId.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '');
    final cleanBase = base.trim().replaceAll(RegExp(r'/$'), '');
    final res = await SoundBloomHttpHelper.fetchTextBounded(
      '$cleanBase/api/v1/workshop/themes/$safeId',
      method: 'DELETE',
      allowLocalSelfHosted: allowLocalTestEndpoint,
      headers: <String, String>{
        HttpHeaders.authorizationHeader: 'Bearer $authToken',
      },
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Theme delete failed (${res.statusCode})');
    }
  }

  Future<void> submitReview({
    required String themeId,
    required int rating,
    required String comment,
    required String authToken,
    bool allowLocalTestEndpoint = false,
  }) async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) return;
    final safeId = themeId.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '');
    final cleanBase = base.trim().replaceAll(RegExp(r'/$'), '');
    final res = await SoundBloomHttpHelper.fetchTextBounded(
      '$cleanBase/api/v1/workshop/themes/$safeId/reviews',
      method: 'POST',
      allowLocalSelfHosted: allowLocalTestEndpoint,
      headers: <String, String>{
        HttpHeaders.authorizationHeader: 'Bearer $authToken',
      },
      jsonBody: jsonEncode(<String, Object?>{
        'rating': rating.clamp(1, 5),
        'comment': WorkshopPackageValidator.sanitizeWorkshopMetadataText(comment, maxLength: 400),
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Review failed (${res.statusCode})');
    }
  }

  Future<void> reportTheme({
    required String themeId,
    required String reason,
    required String authToken,
    bool allowLocalTestEndpoint = false,
  }) async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) return;
    final safeId = themeId.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '');
    final cleanBase = base.trim().replaceAll(RegExp(r'/$'), '');
    final res = await SoundBloomHttpHelper.fetchTextBounded(
      '$cleanBase/api/v1/workshop/themes/$safeId/report',
      method: 'POST',
      allowLocalSelfHosted: allowLocalTestEndpoint,
      headers: <String, String>{
        HttpHeaders.authorizationHeader: 'Bearer $authToken',
      },
      jsonBody: jsonEncode(<String, Object?>{
        'reason': WorkshopPackageValidator.sanitizeWorkshopMetadataText(reason, maxLength: 240),
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Report failed (${res.statusCode})');
    }
  }

  /// Downloads a single theme by ID, increments server download counter,
  /// and strictly validates the `.sbtheme` JSON before returning.
  Future<({SoundBloomThemeConfig config, WorkshopThemeListing listing})>
      downloadTheme(
    String themeId, {
    bool allowLocalTestEndpoint = false,
  }) async {
    final base = endpointBaseUrl;
    if (base == null || base.isEmpty) {
      throw StateError('Community Workshop backend URL is not configured.');
    }
    final safeId = themeId.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '');
    final cleanBase = base.trim().replaceAll(RegExp(r'/$'), '');
    final url = '$cleanBase/api/v1/workshop/themes/$safeId/download';
    final res = await SoundBloomHttpHelper.fetchTextBounded(
      url,
      method: 'POST',
      allowLocalSelfHosted: allowLocalTestEndpoint,
      maxBytes: 256 * 1024,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException(
        'Workshop download failed (${res.statusCode}): ${PrivacySafeLogger.redact(res.body)}',
      );
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final rawJson = json['themeJson'] as String;
    final config = SoundBloomThemeConfig.parseSbThemeJson(rawJson);
    final listing = WorkshopThemeListing(
      id: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
        '${json['id']}',
        maxLength: 64,
      ),
      name: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
        '${json['name']}',
        maxLength: 80,
      ),
      author: WorkshopPackageValidator.sanitizeWorkshopMetadataText(
        '${json['author'] ?? 'Community'}',
        maxLength: 60,
      ),
      themeJson: rawJson,
      downloads: (json['downloads'] as num?)?.toInt() ?? 0,
    );
    return (config: config, listing: listing);
  }
}

/// Authenticated session returned by the SoundBloom backend.
class SoundBloomAuthSession {
  const SoundBloomAuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.email,
    required this.displayName,
  });

  final String accessToken;
  final String refreshToken;
  final String email;
  final String displayName;
}

/// Hardened HTTP client for SoundBloom backend registration, login, and refresh.
class SoundBloomAuthClient {
  SoundBloomAuthClient({required this.endpointBaseUrl});

  final String endpointBaseUrl;

  String get _cleanBase => endpointBaseUrl.trim().replaceAll(RegExp(r'/$'), '');

  Future<String> register({
    required String email,
    required String password,
    required String displayName,
    bool allowLocalTestEndpoint = false,
  }) async {
    final res = await SoundBloomHttpHelper.fetchTextBounded(
      '$_cleanBase/api/v1/auth/register',
      method: 'POST',
      allowLocalSelfHosted: allowLocalTestEndpoint,
      jsonBody: jsonEncode(<String, Object?>{
        'email': email.trim(),
        'password': password,
        'display_name': displayName.trim(),
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException(
        'Registration failed (${res.statusCode}): ${PrivacySafeLogger.redact(res.body)}',
      );
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return '${data['verification_token_dev_only'] ?? ''}';
  }

  Future<void> verifyEmail({
    required String token,
    bool allowLocalTestEndpoint = false,
  }) async {
    final res = await SoundBloomHttpHelper.fetchTextBounded(
      '$_cleanBase/api/v1/auth/verify-email',
      method: 'POST',
      allowLocalSelfHosted: allowLocalTestEndpoint,
      jsonBody: jsonEncode(<String, Object?>{'token': token.trim()}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException(
        'Email verification failed (${res.statusCode}): ${PrivacySafeLogger.redact(res.body)}',
      );
    }
  }

  Future<SoundBloomAuthSession> login({
    required String email,
    required String password,
    String? mfaCode,
    bool allowLocalTestEndpoint = false,
  }) async {
    final res = await SoundBloomHttpHelper.fetchTextBounded(
      '$_cleanBase/api/v1/auth/login',
      method: 'POST',
      allowLocalSelfHosted: allowLocalTestEndpoint,
      jsonBody: jsonEncode(<String, Object?>{
        'email': email.trim(),
        'password': password,
        if (mfaCode != null && mfaCode.trim().isNotEmpty)
          'mfa_code': mfaCode.trim(),
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException(
        'Login failed (${res.statusCode}): ${PrivacySafeLogger.redact(res.body)}',
      );
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final user = data['user'] as Map<String, dynamic>?;
    return SoundBloomAuthSession(
      accessToken: '${data['access_token'] ?? ''}',
      refreshToken: '${data['refresh_token'] ?? ''}',
      email: '${user?['email'] ?? email.trim()}',
      displayName: '${user?['display_name'] ?? email.trim()}',
    );
  }
}
