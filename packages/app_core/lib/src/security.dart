import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class SecurityValidationException implements Exception {
  SecurityValidationException(this.message);
  final String message;

  @override
  String toString() => 'SecurityValidationException: $message';
}

/// Validates outbound streaming & provider URLs against SSRF, private/metadata IPs,
/// unsafe schemes, and embedded credentials.
abstract final class SoundBloomUrlSecurity {
  static const int maxUrlLength = 2048;

  static final Set<String> _blockedHostnames = <String>{
    'localhost',
    'localhost.localdomain',
    'metadata.google.internal',
    'metadata',
    'instance-data',
  };

  /// Synchronous syntactic validation of an external URL.
  static Uri validateExternalUriSync(
    String rawUrl, {
    bool allowHttpStream = false,
    bool allowLocalSelfHosted = false,
  }) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty ||
        trimmed.length > maxUrlLength ||
        trimmed.contains('\x00') ||
        trimmed.contains('\r') ||
        trimmed.contains('\n')) {
      throw SecurityValidationException('Malformed or empty URL.');
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw SecurityValidationException('URL must include scheme and host.');
    }

    if (uri.userInfo.isNotEmpty) {
      throw SecurityValidationException('Embedded credentials in URLs are forbidden.');
    }

    final scheme = uri.scheme.toLowerCase();
    final allowedSchemes = allowHttpStream || allowLocalSelfHosted
        ? const {'https', 'http'}
        : const {'https'};
    if (!allowedSchemes.contains(scheme)) {
      throw SecurityValidationException('Disallowed URL scheme: $scheme');
    }

    final host = uri.host.toLowerCase();
    if (!allowLocalSelfHosted) {
      if (_blockedHostnames.contains(host) ||
          host.endsWith('.local') ||
          host.endsWith('.internal')) {
        throw SecurityValidationException('Disallowed internal hostname: $host');
      }
      final literal = InternetAddress.tryParse(host);
      if (literal != null && isRestrictedIpAddress(literal)) {
        throw SecurityValidationException('Disallowed internal/metadata IP: $host');
      }
    } else {
      // Even in self-hosted OpenSubsonic mode, forbid link-local cloud metadata endpoints.
      final literal = InternetAddress.tryParse(host);
      if (literal != null && _isMetadataIp(literal)) {
        throw SecurityValidationException('Cloud metadata IP is forbidden.');
      }
      if (host == 'metadata.google.internal') {
        throw SecurityValidationException('Cloud metadata host is forbidden.');
      }
    }

    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
      throw SecurityValidationException('Invalid port number.');
    }
    return uri;
  }

  /// Resolves DNS and ensures no returned A/AAAA address falls inside private,
  /// loopback, link-local, or cloud metadata ranges (DNS rebinding guard).
  static Future<Uri> validateAndResolveUri(
    String rawUrl, {
    bool allowHttpStream = false,
    bool allowLocalSelfHosted = false,
  }) async {
    final uri = validateExternalUriSync(
      rawUrl,
      allowHttpStream: allowHttpStream,
      allowLocalSelfHosted: allowLocalSelfHosted,
    );
    final host = uri.host.toLowerCase();
    if (InternetAddress.tryParse(host) != null) {
      return uri;
    }

    try {
      final addrs = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 4));
      if (addrs.isEmpty) {
        throw SecurityValidationException('Host resolved to no addresses.');
      }
      for (final addr in addrs) {
        if (_isMetadataIp(addr)) {
          throw SecurityValidationException('Resolved to forbidden metadata IP.');
        }
        if (!allowLocalSelfHosted && isRestrictedIpAddress(addr)) {
          throw SecurityValidationException(
            'Host resolved to restricted private/loopback IP.',
          );
        }
      }
    } on TimeoutException {
      throw SecurityValidationException('DNS lookup timed out.');
    } on SocketException catch (e) {
      throw SecurityValidationException('DNS resolution failed: ${e.message}');
    }
    return uri;
  }

  static bool _isMetadataIp(InternetAddress addr) {
    final bytes = addr.rawAddress;
    if (bytes.length == 4) {
      return bytes[0] == 169 && bytes[1] == 254;
    }
    if (bytes.length == 16 &&
        bytes[10] == 0xff &&
        bytes[11] == 0xff) {
      return bytes[12] == 169 && bytes[13] == 254;
    }
    return false;
  }

  static bool isRestrictedIpAddress(InternetAddress addr) {
    final b = addr.rawAddress;
    if (b.length == 4) {
      return _isRestrictedIpv4(b[0], b[1], b[2], b[3]);
    }
    if (b.length == 16) {
      // Unspecified :: or loopback ::1
      final allZeroPrefix = b.take(15).every((v) => v == 0);
      if (allZeroPrefix && (b[15] == 0 || b[15] == 1)) return true;
      // ULA fc00::/7
      if ((b[0] & 0xFE) == 0xFC) return true;
      // Link-local fe80::/10
      if (b[0] == 0xFE && (b[1] & 0xC0) == 0x80) return true;
      // Multicast ff00::/8
      if (b[0] == 0xFF) return true;
      // IPv4-mapped ::ffff:a.b.c.d
      final isV4Mapped = b.take(10).every((v) => v == 0) &&
          b[10] == 0xFF &&
          b[11] == 0xFF;
      if (isV4Mapped) {
        return _isRestrictedIpv4(b[12], b[13], b[14], b[15]);
      }
    }
    return false;
  }

  static bool _isRestrictedIpv4(int a, int b, int c, int d) {
    if (a == 0) return true; // 0.0.0.0/8
    if (a == 10) return true; // 10.0.0.0/8
    if (a == 100 && b >= 64 && b <= 127) return true; // CGNAT 100.64.0.0/10
    if (a == 127) return true; // Loopback 127.0.0.0/8
    if (a == 169 && b == 254) return true; // Link-local / Metadata 169.254.0.0/16
    if (a == 172 && b >= 16 && b <= 31) return true; // RFC1918
    if (a == 192 && b == 168) return true; // RFC1918
    if (a == 192 && b == 0 && c == 0) return true; // IETF protocol assignments
    if (a == 198 && (b == 18 || b == 19)) return true; // Benchmark
    if (a >= 224) return true; // Multicast & reserved
    return false;
  }
}

/// Hardened HTTP helper enforcing SSRF checks, redirect validation,
/// timeouts, and bounded response reading.
class SoundBloomHttpHelper {
  static Future<({int statusCode, String body})> fetchTextBounded(
    String rawUrl, {
    String method = 'GET',
    String? jsonBody,
    Map<String, String> headers = const {},
    int maxBytes = 2 * 1024 * 1024,
    int maxRedirects = 3,
    bool allowLocalSelfHosted = false,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    var currentUrl = rawUrl;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      for (int hop = 0; hop <= maxRedirects; hop++) {
        final uri = await SoundBloomUrlSecurity.validateAndResolveUri(
          currentUrl,
          allowLocalSelfHosted: allowLocalSelfHosted,
        );
        final req = await client.openUrl(method, uri).timeout(timeout);
        req.followRedirects = false;
        req.headers.set(HttpHeaders.userAgentHeader, 'SoundBloom/0.1');
        headers.forEach((k, v) => req.headers.set(k, v));
        if (jsonBody != null && (method == 'POST' || method == 'PUT')) {
          req.headers.contentType = ContentType.json;
          req.write(jsonBody);
        }

        final resp = await req.close().timeout(timeout);
        if (resp.isRedirect &&
            resp.statusCode >= 300 &&
            resp.statusCode < 400 &&
            hop < maxRedirects) {
          final loc = resp.headers.value(HttpHeaders.locationHeader);
          await resp.drain<void>();
          if (loc == null || loc.isEmpty) {
            throw SecurityValidationException('Redirect missing Location header.');
          }
          currentUrl = uri.resolve(loc).toString();
          continue;
        }

        final bytes = BytesBuilder(copy: false);
        await for (final chunk in resp.timeout(timeout)) {
          if (bytes.length + chunk.length > maxBytes) {
            throw SecurityValidationException(
              'HTTP response exceeded $maxBytes byte limit.',
            );
          }
          bytes.add(chunk);
        }
        return (
          statusCode: resp.statusCode,
          body: utf8.decode(bytes.takeBytes(), allowMalformed: true),
        );
      }
      throw SecurityValidationException('Exceeded max HTTP redirects ($maxRedirects).');
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads or buffers an SSRF-validated remote audio stream into [targetDir]
  /// with redirect validation, size limits, and safe extension inference.
  static Future<({String filePath, String contentType})> downloadAudioToFile(
    String rawUrl, {
    required Directory targetDir,
    required String baseFileName,
    String fallbackExtension = '.mp3',
    int maxBytes = 150 * 1024 * 1024,
    int? stopAfterBytes,
    int maxRedirects = 4,
    bool allowHttpStream = true,
    bool allowLocalSelfHosted = false,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    await targetDir.create(recursive: true);
    var currentUrl = rawUrl;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      for (int hop = 0; hop <= maxRedirects; hop++) {
        final uri = await SoundBloomUrlSecurity.validateAndResolveUri(
          currentUrl,
          allowHttpStream: allowHttpStream,
          allowLocalSelfHosted: allowLocalSelfHosted,
        );
        final req = await client.getUrl(uri).timeout(timeout);
        req.followRedirects = false;
        req.headers.set(HttpHeaders.userAgentHeader, 'SoundBloom/0.1');

        final resp = await req.close().timeout(timeout);
        if (resp.isRedirect &&
            resp.statusCode >= 300 &&
            resp.statusCode < 400 &&
            hop < maxRedirects) {
          final loc = resp.headers.value(HttpHeaders.locationHeader);
          await resp.drain<void>();
          if (loc == null || loc.isEmpty) {
            throw SecurityValidationException('Redirect missing Location header.');
          }
          currentUrl = uri.resolve(loc).toString();
          continue;
        }
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
          await resp.drain<void>();
          throw HttpException('Audio stream HTTP ${resp.statusCode}', uri: uri);
        }

        final contentType =
            (resp.headers.contentType?.mimeType ?? '').toLowerCase();
        final ext = _inferAudioExtension(
          contentType: contentType,
          uriPath: uri.path,
          fallback: fallbackExtension,
        );
        final safeName = baseFileName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
        final outFile = File('${targetDir.path}${Platform.pathSeparator}$safeName$ext');
        final tmpFile = File('${outFile.path}.part');
        final sink = tmpFile.openWrite();
        var written = 0;
        try {
          await for (final chunk in resp.timeout(timeout)) {
            if (written + chunk.length > maxBytes) {
              throw SecurityValidationException(
                'Remote audio stream exceeded $maxBytes byte limit.',
              );
            }
            sink.add(chunk);
            written += chunk.length;
            if (stopAfterBytes != null && written >= stopAfterBytes) {
              break;
            }
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        if (written == 0) {
          if (await tmpFile.exists()) await tmpFile.delete();
          throw const HttpException('Remote audio stream returned 0 bytes.');
        }
        if (await outFile.exists()) await outFile.delete();
        await tmpFile.rename(outFile.path);
        return (filePath: outFile.path, contentType: contentType);
      }
      throw SecurityValidationException('Exceeded max HTTP redirects ($maxRedirects).');
    } finally {
      client.close(force: true);
    }
  }

  static String _inferAudioExtension({
    required String contentType,
    required String uriPath,
    required String fallback,
  }) {
    if (contentType.contains('flac')) return '.flac';
    if (contentType.contains('mpeg') || contentType.contains('mp3')) return '.mp3';
    if (contentType.contains('wav')) return '.wav';
    if (contentType.contains('mp4') || contentType.contains('aac') || contentType.contains('m4a')) {
      return '.m4a';
    }
    if (contentType.contains('ogg') || contentType.contains('opus')) return '.ogg';
    final lower = uriPath.toLowerCase();
    for (final ext in const ['.flac', '.mp3', '.wav', '.m4a', '.ogg', '.opus', '.aiff']) {
      if (lower.endsWith(ext)) return ext;
    }
    return fallback;
  }
}

/// Redacts secrets, tokens, passwords, and query credentials from logs & error strings.
abstract final class PrivacySafeLogger {
  static final RegExp _bearerRx = RegExp(r'Bearer\s+[A-Za-z0-9._\-]+', caseSensitive: false);
  static final RegExp _secretKvRx = RegExp(
    r'((?:password|token|refresh_?token|access_?token|secret|api_?key|t)=)([^\s&]+)',
    caseSensitive: false,
  );
  static final RegExp _emailRx = RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}');

  static String redact(String input) {
    var out = input.replaceAll(_bearerRx, 'Bearer [REDACTED]');
    out = out.replaceAllMapped(_secretKvRx, (m) => '${m.group(1)}[REDACTED]');
    out = out.replaceAll(_emailRx, '[EMAIL_REDACTED]');
    return out;
  }
}

/// PKCE OAuth 2.0 helper (RFC 7636 S256) for authorized streaming provider logins.
class OAuthPkcePair {
  OAuthPkcePair({required this.codeVerifier, required this.codeChallenge});

  final String codeVerifier;
  final String codeChallenge;

  static OAuthPkcePair generate() {
    final rng = Random.secure();
    final bytes = Uint8List.fromList(
      List<int>.generate(32, (_) => rng.nextInt(256)),
    );
    final verifier = base64UrlEncode(bytes).replaceAll('=', '');
    final digest = sha256.convert(utf8.encode(verifier)).bytes;
    final challenge = base64UrlEncode(digest).replaceAll('=', '');
    return OAuthPkcePair(codeVerifier: verifier, codeChallenge: challenge);
  }
}

/// Signed release update manifest validator (fail-closed anti-downgrade & integrity check).
class SignedUpdateManifest {
  const SignedUpdateManifest({
    required this.version,
    required this.versionCode,
    required this.downloadUrl,
    required this.sha256Hex,
    required this.signatureB64,
    this.minSupportedVersionCode = 1,
  });

  final String version;
  final int versionCode;
  final String downloadUrl;
  final String sha256Hex;
  final String signatureB64;
  final int minSupportedVersionCode;

  String get canonicalSigningPayload =>
      'soundbloom-update-v1|$version|$versionCode|$minSupportedVersionCode|$downloadUrl|$sha256Hex';
}

abstract interface class UpdateSignatureVerifier {
  bool verify({required String payload, required String signatureB64});
}

abstract final class SoundBloomUpdateSecurity {
  static final Set<String> _trustedUpdateHosts = <String>{
    'updates.soundbloom.app',
    'github.com',
    'objects.githubusercontent.com',
  };

  /// Strictly verifies update manifest URL, anti-downgrade version, SHA-256 format,
  /// and cryptographic signature before any download or installation.
  static SignedUpdateManifest parseAndVerifyManifest({
    required String rawJson,
    required int currentVersionCode,
    required UpdateSignatureVerifier? verifier,
    Set<String>? allowedHosts,
  }) {
    if (verifier == null) {
      throw SecurityValidationException(
        'Production update signature verifier is not configured (fail-closed).',
      );
    }
    if (rawJson.length > 32768) {
      throw SecurityValidationException('Update manifest exceeds size limit.');
    }
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw SecurityValidationException('Invalid update manifest JSON.');
    }

    final version = '${decoded['version'] ?? ''}'.trim();
    final versionCode = decoded['versionCode'];
    final minCode = decoded['minSupportedVersionCode'] is int
        ? decoded['minSupportedVersionCode'] as int
        : 1;
    final downloadUrl = '${decoded['downloadUrl'] ?? ''}'.trim();
    final shaHex = '${decoded['sha256'] ?? ''}'.toLowerCase().trim();
    final sigB64 = '${decoded['signature'] ?? ''}'.trim();

    if (version.isEmpty || versionCode is! int || versionCode <= currentVersionCode) {
      throw SecurityValidationException(
        'Rejected update: anti-downgrade check failed ($versionCode <= $currentVersionCode).',
      );
    }
    if (currentVersionCode < minCode) {
      throw SecurityValidationException('Current version is below minSupportedVersionCode.');
    }
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(shaHex)) {
      throw SecurityValidationException('Manifest missing valid SHA-256 hex digest.');
    }
    if (sigB64.isEmpty) {
      throw SecurityValidationException('Unsigned update manifests are rejected.');
    }

    final uri = SoundBloomUrlSecurity.validateExternalUriSync(downloadUrl);
    final hosts = allowedHosts ?? _trustedUpdateHosts;
    if (!hosts.contains(uri.host.toLowerCase())) {
      throw SecurityValidationException('Untrusted update download host: ${uri.host}');
    }

    final manifest = SignedUpdateManifest(
      version: version,
      versionCode: versionCode,
      downloadUrl: downloadUrl,
      sha256Hex: shaHex,
      signatureB64: sigB64,
      minSupportedVersionCode: minCode,
    );

    if (!verifier.verify(
      payload: manifest.canonicalSigningPayload,
      signatureB64: manifest.signatureB64,
    )) {
      throw SecurityValidationException('Update manifest signature verification failed.');
    }

    return manifest;
  }

  /// Verifies downloaded installer/archive bytes against expected manifest SHA-256.
  static bool verifyArtifactSha256(List<int> bytes, String expectedSha256Hex) {
    final actual = sha256.convert(bytes).toString().toLowerCase();
    return actual == expectedSha256Hex.toLowerCase().trim();
  }
}
