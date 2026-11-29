import 'dart:convert';
import 'dart:typed_data';

class WorkshopSecurityException implements Exception {
  WorkshopSecurityException(this.message);
  final String message;

  @override
  String toString() => 'WorkshopSecurityException: $message';
}

class WorkshopArchiveInspection {
  const WorkshopArchiveInspection({
    required this.entries,
    required this.totalCompressedBytes,
    required this.totalUncompressedBytes,
  });

  final List<String> entries;
  final int totalCompressedBytes;
  final int totalUncompressedBytes;
}

/// Enforces Community Workshop & packaged theme security:
/// archive extraction limits, ZIP bomb detection, path traversal & symlink rejection,
/// asset header/dimension verification, SVG sanitization, and stored-XSS cleanup.
abstract final class WorkshopPackageValidator {
  static const int maxArchiveBytes = 5 * 1024 * 1024;
  static const int maxUncompressedBytes = 10 * 1024 * 1024;
  static const int maxSingleAssetBytes = 2 * 1024 * 1024;
  static const int maxEntryCount = 32;
  static const double maxCompressionRatio = 20.0;
  static const int maxImageDimension = 4096;

  static const Set<String> _allowedExtensions = <String>{
    '.json',
    '.sbtheme',
    '.svg',
    '.png',
    '.webp',
    '.ttf',
    '.otf',
    '.txt',
  };

  static const Set<String> _blockedExtensions = <String>{
    '.exe',
    '.dll',
    '.so',
    '.dylib',
    '.bat',
    '.cmd',
    '.ps1',
    '.vbs',
    '.js',
    '.mjs',
    '.py',
    '.sh',
    '.glsl',
    '.spv',
    '.frag',
    '.vert',
    '.wgsl',
    '.hlsl',
    '.msi',
  };

  /// Validates an entry name inside a `.sbtheme` bundle against traversal or disallowed types.
  static String validateEntryPath(String entryName) {
    final normalized = entryName.replaceAll('\\', '/');
    if (normalized.isEmpty ||
        normalized.length > 180 ||
        normalized.contains('\x00') ||
        normalized.startsWith('/') ||
        entryName.contains('\\') ||
        RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
      throw WorkshopSecurityException('Unsafe archive entry path: $entryName');
    }
    final segments = normalized.split('/');
    for (final seg in segments) {
      if (seg == '..' || seg == '.') {
        throw WorkshopSecurityException('Path traversal rejected: $entryName');
      }
    }
    if (normalized.endsWith('/')) {
      return normalized; // directory entry
    }
    final dot = normalized.lastIndexOf('.');
    if (dot < 0) {
      throw WorkshopSecurityException('Archive entry must have an extension: $entryName');
    }
    final ext = normalized.substring(dot).toLowerCase();
    if (_blockedExtensions.contains(ext)) {
      throw WorkshopSecurityException('Executable/script/shader rejected: $entryName');
    }
    if (!_allowedExtensions.contains(ext)) {
      throw WorkshopSecurityException('Unsupported Workshop asset extension: $ext');
    }
    return normalized;
  }

  /// Inspects a ZIP archive central directory strictly BEFORE extraction to reject
  /// ZIP bombs, excessive entries, symlinks, path traversal, and executable payloads.
  static WorkshopArchiveInspection inspectZipArchiveBytes(Uint8List zipBytes) {
    if (zipBytes.length < 22 || zipBytes.length > maxArchiveBytes) {
      throw WorkshopSecurityException(
        'Archive size out of bounds (must be 22..$maxArchiveBytes bytes).',
      );
    }

    // Locate End of Central Directory (0x06054b50) scanning backward from end
    final minOffset = (zipBytes.length - 65557) < 0 ? 0 : (zipBytes.length - 65557);
    int eocdOffset = -1;
    final data = ByteData.sublistView(zipBytes);
    for (int i = zipBytes.length - 22; i >= minOffset; i--) {
      if (data.getUint32(i, Endian.little) == 0x06054b50) {
        eocdOffset = i;
        break;
      }
    }
    if (eocdOffset < 0) {
      throw WorkshopSecurityException('Invalid ZIP container (missing EOCD).');
    }

    final totalEntries = data.getUint16(eocdOffset + 10, Endian.little);
    final cdSize = data.getUint32(eocdOffset + 12, Endian.little);
    final cdOffset = data.getUint32(eocdOffset + 16, Endian.little);

    if (totalEntries == 0 || totalEntries > maxEntryCount) {
      throw WorkshopSecurityException(
        'Archive entry count out of range: $totalEntries (max $maxEntryCount).',
      );
    }
    if (cdOffset + cdSize > eocdOffset || cdOffset < 0) {
      throw WorkshopSecurityException('Corrupt ZIP central directory bounds.');
    }

    int cursor = cdOffset;
    int totalCompressed = 0;
    int totalUncompressed = 0;
    final entries = <String>[];

    for (int idx = 0; idx < totalEntries; idx++) {
      if (cursor + 46 > cdOffset + cdSize ||
          data.getUint32(cursor, Endian.little) != 0x02014b50) {
        throw WorkshopSecurityException('Corrupt ZIP central directory entry.');
      }
      final versionMadeBy = data.getUint16(cursor + 4, Endian.little);
      final compressedSize = data.getUint32(cursor + 20, Endian.little);
      final uncompressedSize = data.getUint32(cursor + 24, Endian.little);
      final nameLen = data.getUint16(cursor + 28, Endian.little);
      final extraLen = data.getUint16(cursor + 30, Endian.little);
      final commentLen = data.getUint16(cursor + 32, Endian.little);
      final extAttrs = data.getUint32(cursor + 38, Endian.little);

      if (cursor + 46 + nameLen + extraLen + commentLen > cdOffset + cdSize) {
        throw WorkshopSecurityException('Truncated ZIP central directory header.');
      }

      // Reject Unix symbolic links ((mode & 0170000) == 0120000)
      final hostOs = (versionMadeBy >> 8) & 0xFF;
      final unixMode = (extAttrs >> 16) & 0xFFFF;
      if ((hostOs == 3 || unixMode != 0) && (unixMode & 0xF000) == 0xA000) {
        throw WorkshopSecurityException('Symbolic links are forbidden in archives.');
      }

      final rawName = utf8.decode(
        zipBytes.sublist(cursor + 46, cursor + 46 + nameLen),
        allowMalformed: false,
      );
      validateEntryPath(rawName);

      if (uncompressedSize > maxSingleAssetBytes) {
        throw WorkshopSecurityException(
          'Asset $rawName exceeds $maxSingleAssetBytes byte limit.',
        );
      }
      if (compressedSize > 0 &&
          (uncompressedSize / compressedSize) > maxCompressionRatio) {
        throw WorkshopSecurityException(
          'ZIP bomb rejected for $rawName (suspicious compression ratio).',
        );
      }
      totalCompressed += compressedSize;
      totalUncompressed += uncompressedSize;
      if (totalUncompressed > maxUncompressedBytes) {
        throw WorkshopSecurityException(
          'Total extracted size exceeds $maxUncompressedBytes byte limit.',
        );
      }
      entries.add(rawName);
      cursor += 46 + nameLen + extraLen + commentLen;
    }

    return WorkshopArchiveInspection(
      entries: List.unmodifiable(entries),
      totalCompressedBytes: totalCompressed,
      totalUncompressedBytes: totalUncompressed,
    );
  }

  /// Rejects scripts, event handlers, foreignObject, and external URLs inside SVG assets.
  static String validateSvgAsset(String svgContent) {
    if (svgContent.length > maxSingleAssetBytes || !svgContent.contains('<svg')) {
      throw WorkshopSecurityException('Invalid or oversized SVG asset.');
    }
    final lower = svgContent.toLowerCase();
    for (final blocked in const [
      '<script',
      '<foreignobject',
      '<iframe',
      '<object',
      '<embed',
      '<animate',
      'javascript:',
      'vbscript:',
      'data:text/html',
    ]) {
      if (lower.contains(blocked)) {
        throw WorkshopSecurityException('Disallowed active content in SVG: $blocked');
      }
    }
    if (RegExp(r'\bon[a-z]{2,}\s*=', caseSensitive: false).hasMatch(lower)) {
      throw WorkshopSecurityException('Inline event handlers are forbidden in SVG.');
    }
    if (RegExp(
      r'(?:href|xlink:href|src)\s*=\s*["\x27]\s*(?:https?:|file:|ftp:)',
      caseSensitive: false,
    ).hasMatch(lower)) {
      throw WorkshopSecurityException('External network references are forbidden in SVG.');
    }
    return svgContent;
  }

  /// Validates TTF (`0x00010000` / `true`) or OTF (`OTTO`) font file headers.
  static void validateFontBytes(Uint8List bytes) {
    if (bytes.length < 12 || bytes.length > maxSingleAssetBytes) {
      throw WorkshopSecurityException('Invalid or oversized font asset.');
    }
    final isTtf = bytes[0] == 0x00 &&
        bytes[1] == 0x01 &&
        bytes[2] == 0x00 &&
        bytes[3] == 0x00;
    final isTrue = bytes[0] == 0x74 &&
        bytes[1] == 0x72 &&
        bytes[2] == 0x75 &&
        bytes[3] == 0x65;
    final isOtf = bytes[0] == 0x4F &&
        bytes[1] == 0x54 &&
        bytes[2] == 0x54 &&
        bytes[3] == 0x4F;
    if (!isTtf && !isTrue && !isOtf) {
      throw WorkshopSecurityException('Unsupported or forged font header.');
    }
  }

  /// Validates PNG (`IHDR`) dimensions within safe bounds (`<= 4096 x 4096`).
  static ({int width, int height}) validatePngDimensions(Uint8List bytes) {
    if (bytes.length < 24 ||
        bytes.length > maxSingleAssetBytes ||
        bytes[0] != 0x89 ||
        bytes[1] != 0x50 ||
        bytes[2] != 0x4E ||
        bytes[3] != 0x47) {
      throw WorkshopSecurityException('Invalid or oversized PNG asset.');
    }
    final view = ByteData.sublistView(bytes);
    final w = view.getUint32(16, Endian.big);
    final h = view.getUint32(20, Endian.big);
    if (w == 0 || h == 0 || w > maxImageDimension || h > maxImageDimension) {
      throw WorkshopSecurityException('PNG dimensions out of range ($w x $h).');
    }
    return (width: w, height: h);
  }

  /// Sanitizes user-supplied metadata text against stored XSS and control characters.
  static String sanitizeWorkshopMetadataText(String text, {int maxLength = 160}) {
    var clean = text
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), '')
        .replaceAll(RegExp(r'javascript:|vbscript:', caseSensitive: false), '')
        .trim();
    if (clean.length > maxLength) {
      clean = clean.substring(0, maxLength).trim();
    }
    return clean;
  }
}
