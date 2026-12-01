import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:app_core/app_core.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

class ParsedAudioMetadata {
  const ParsedAudioMetadata({
    required this.track,
    this.embeddedArtworkBytes,
    this.embeddedArtworkMime,
    this.embeddedLyrics,
  });

  final Track track;
  final Uint8List? embeddedArtworkBytes;
  final String? embeddedArtworkMime;
  final String? embeddedLyrics;
}

/// Pure-Dart binary metadata and audio stream parser for local music files.
///
/// Extracts authentic codec, lossless status, sample rate, bit depth,
/// duration, tags, and embedded artwork without invoking external processes.
abstract final class AudioMetadataParser {
  static const Set<String> supportedExtensions = <String>{
    '.flac',
    '.wav',
    '.aiff',
    '.aif',
    '.mp3',
    '.m4a',
    '.alac',
    '.ogg',
    '.opus',
  };

  static bool isSupportedFile(String filePath) =>
      supportedExtensions.contains(p.extension(filePath).toLowerCase());

  static Future<ParsedAudioMetadata?> parseFile(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    return parseBytes(filePath, bytes);
  }

  static ParsedAudioMetadata parseBytes(String filePath, Uint8List bytes) {
    final ext = p.extension(filePath).toLowerCase();
    final id = sha256.convert(utf8.encode(p.normalize(filePath).toLowerCase())).toString().substring(0, 24);
    final fallbackTitle = p.basenameWithoutExtension(filePath);

    final _TagBag bag = _TagBag(title: fallbackTitle);
    AudioFormat format;
    Duration duration = Duration.zero;

    switch (ext) {
      case '.flac':
        (format, duration) = _parseFlac(bytes, bag);
      case '.wav':
        (format, duration) = _parseWav(bytes, bag);
      case '.aiff' || '.aif':
        (format, duration) = _parseAiff(bytes, bag);
      case '.mp3':
        (format, duration) = _parseMp3(bytes, bag);
      case '.m4a' || '.alac':
        (format, duration) = _parseMp4(bytes, bag);
      case '.ogg' || '.opus':
        (format, duration) = _parseOgg(bytes, ext, bag);
      default:
        format = AudioFormat(codec: ext.replaceFirst('.', ''), isLossless: false);
    }

    return ParsedAudioMetadata(
      track: Track(
        id: id,
        providerId: 'local',
        title: bag.title.isNotEmpty ? bag.title : fallbackTitle,
        artist: bag.artist.isNotEmpty ? bag.artist : 'Unknown Artist',
        album: bag.album.isNotEmpty ? bag.album : 'Unknown Album',
        albumArtist: bag.albumArtist,
        genre: bag.genre,
        trackNumber: bag.trackNumber,
        discNumber: bag.discNumber,
        year: bag.year,
        duration: duration,
        format: format,
        sourceUri: filePath,
      ),
      embeddedArtworkBytes: bag.artworkBytes,
      embeddedArtworkMime: bag.artworkMime,
      embeddedLyrics: bag.embeddedLyrics,
    );
  }

  static (AudioFormat, Duration) _parseFlac(Uint8List b, _TagBag bag) {
    if (b.length < 42 ||
        b[0] != 0x66 ||
        b[1] != 0x4C ||
        b[2] != 0x61 ||
        b[3] != 0x43) {
      return (const AudioFormat(codec: 'FLAC', isLossless: true), Duration.zero);
    }

    int offset = 4;
    int? sampleRate;
    int? bitDepth;
    int? channels;
    Duration duration = Duration.zero;

    while (offset + 4 <= b.length) {
      final header = b[offset];
      final isLast = (header & 0x80) != 0;
      final blockType = header & 0x7F;
      final len = (b[offset + 1] << 16) | (b[offset + 2] << 8) | b[offset + 3];
      offset += 4;
      if (offset + len > b.length) break;

      if (blockType == 0 && len >= 18) {
        // STREAMINFO
        sampleRate = (b[offset + 10] << 12) |
            (b[offset + 11] << 4) |
            ((b[offset + 12] & 0xF0) >> 4);
        channels = ((b[offset + 12] >> 1) & 0x07) + 1;
        bitDepth = (((b[offset + 12] & 0x01) << 4) |
                ((b[offset + 13] & 0xF0) >> 4)) +
            1;
        final totalSamples = ((b[offset + 13] & 0x0F) << 32) |
            (b[offset + 14] << 24) |
            (b[offset + 15] << 16) |
            (b[offset + 16] << 8) |
            b[offset + 17];
        if (sampleRate > 0 && totalSamples > 0) {
          duration = Duration(
            microseconds: (totalSamples * 1000000) ~/ sampleRate,
          );
        }
      } else if (blockType == 4) {
        _parseVorbisCommentPayload(b, offset, offset + len, bag);
      } else if (blockType == 6 && bag.artworkBytes == null) {
        _parseFlacPictureBlock(b, offset, offset + len, bag);
      }

      offset += len;
      if (isLast) break;
    }

    return (
      AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: sampleRate,
        bitDepth: bitDepth,
        channels: channels,
      ),
      duration,
    );
  }

  static (AudioFormat, Duration) _parseWav(Uint8List b, _TagBag bag) {
    if (b.length < 44 ||
        _ascii(b, 0, 4) != 'RIFF' ||
        _ascii(b, 8, 4) != 'WAVE') {
      return (const AudioFormat(codec: 'WAV', isLossless: true), Duration.zero);
    }

    int offset = 12;
    int? sampleRate;
    int? bitDepth;
    int? channels;
    int? byteRate;
    int dataSize = 0;

    while (offset + 8 <= b.length) {
      final chunkId = _ascii(b, offset, 4);
      final chunkSize = _u32le(b, offset + 4);
      offset += 8;
      if (offset + chunkSize > b.length) break;

      if (chunkId == 'fmt ' && chunkSize >= 16) {
        channels = _u16le(b, offset + 2);
        sampleRate = _u32le(b, offset + 4);
        byteRate = _u32le(b, offset + 8);
        bitDepth = _u16le(b, offset + 14);
      } else if (chunkId == 'data') {
        dataSize = chunkSize;
      } else if (chunkId == 'id3 ' || chunkId == 'ID3 ') {
        _parseId3v2(b.sublist(offset, offset + chunkSize), bag);
      } else if (chunkId == 'LIST' &&
          chunkSize >= 4 &&
          _ascii(b, offset, 4) == 'INFO') {
        _parseRiffInfo(b, offset + 4, offset + chunkSize, bag);
      }

      offset += chunkSize + (chunkSize & 1);
    }

    final duration = (byteRate != null && byteRate > 0 && dataSize > 0)
        ? Duration(microseconds: (dataSize * 1000000) ~/ byteRate)
        : Duration.zero;

    return (
      AudioFormat(
        codec: 'WAV',
        isLossless: true,
        sampleRateHz: sampleRate,
        bitDepth: bitDepth,
        channels: channels,
      ),
      duration,
    );
  }

  static (AudioFormat, Duration) _parseAiff(Uint8List b, _TagBag bag) {
    if (b.length < 30 ||
        _ascii(b, 0, 4) != 'FORM' ||
        (_ascii(b, 8, 4) != 'AIFF' && _ascii(b, 8, 4) != 'AIFC')) {
      return (const AudioFormat(codec: 'AIFF', isLossless: true), Duration.zero);
    }

    int offset = 12;
    int? channels;
    int? bitDepth;
    int? sampleRate;
    int sampleFrames = 0;

    while (offset + 8 <= b.length) {
      final chunkId = _ascii(b, offset, 4);
      final chunkSize = _u32be(b, offset + 4);
      offset += 8;
      if (offset + chunkSize > b.length) break;

      if (chunkId == 'COMM' && chunkSize >= 18) {
        channels = _u16be(b, offset);
        sampleFrames = _u32be(b, offset + 2);
        bitDepth = _u16be(b, offset + 6);
        sampleRate = _decodeExtended80(b, offset + 8).round();
      } else if (chunkId == 'ID3 ') {
        _parseId3v2(b.sublist(offset, offset + chunkSize), bag);
      }

      offset += chunkSize + (chunkSize & 1);
    }

    final duration = (sampleRate != null && sampleRate > 0 && sampleFrames > 0)
        ? Duration(microseconds: (sampleFrames * 1000000) ~/ sampleRate)
        : Duration.zero;

    return (
      AudioFormat(
        codec: 'AIFF',
        isLossless: true,
        sampleRateHz: sampleRate,
        bitDepth: bitDepth,
        channels: channels,
      ),
      duration,
    );
  }

  static (AudioFormat, Duration) _parseMp3(Uint8List b, _TagBag bag) {
    int audioStart = 0;
    if (b.length >= 10 && _ascii(b, 0, 3) == 'ID3') {
      final tagSize = _synchsafe(b, 6);
      final total = min(b.length, 10 + tagSize);
      _parseId3v2(b.sublist(0, total), bag);
      audioStart = total;
    }

    // Locate first MPEG-1 Layer III frame header
    int? sampleRate;
    int? bitrateKbps;
    int? channels;
    for (int i = audioStart; i + 4 <= b.length; i++) {
      if (b[i] == 0xFF && (b[i + 1] & 0xE0) == 0xE0) {
        final versionBits = (b[i + 1] >> 3) & 0x03;
        final layerBits = (b[i + 1] >> 1) & 0x03;
        final bitrateIdx = (b[i + 2] >> 4) & 0x0F;
        final srIdx = (b[i + 2] >> 2) & 0x03;
        final channelMode = (b[i + 3] >> 6) & 0x03;
        if (versionBits == 3 && layerBits == 1 && bitrateIdx > 0 && bitrateIdx < 15 && srIdx < 3) {
          const bitrates = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320];
          const srs = [44100, 48000, 32000];
          bitrateKbps = bitrates[bitrateIdx];
          sampleRate = srs[srIdx];
          channels = channelMode == 3 ? 1 : 2;
          break;
        }
      }
    }

    Duration duration = Duration.zero;
    if (bitrateKbps != null && bitrateKbps > 0) {
      final audioBytes = max(0, b.length - audioStart);
      duration = Duration(milliseconds: (audioBytes * 8) ~/ bitrateKbps);
    }

    return (
      AudioFormat(
        codec: 'MP3',
        isLossless: false,
        sampleRateHz: sampleRate,
        channels: channels,
        bitrateKbps: bitrateKbps,
      ),
      duration,
    );
  }

  static (AudioFormat, Duration) _parseMp4(Uint8List b, _TagBag bag) {
    bool isAlac = false;
    int? sampleRate;
    int? bitDepth;
    int? channels;
    Duration duration = Duration.zero;

    void walk(int start, int end) {
      int pos = start;
      while (pos + 8 <= end) {
        int size = _u32be(b, pos);
        final type = _ascii(b, pos + 4, 4);
        int headerLen = 8;
        if (size == 1 && pos + 16 <= end) {
          size = _u64be(b, pos + 8);
          headerLen = 16;
        } else if (size == 0) {
          size = end - pos;
        }
        if (size < headerLen || pos + size > end) break;

        final payloadStart = pos + headerLen;
        final payloadEnd = pos + size;

        if (type == 'moov' ||
            type == 'trak' ||
            type == 'mdia' ||
            type == 'minf' ||
            type == 'stbl' ||
            type == 'udta') {
          walk(payloadStart, payloadEnd);
        } else if (type == 'meta' && payloadStart + 4 <= payloadEnd) {
          walk(payloadStart + 4, payloadEnd);
        } else if (type == 'ilst') {
          _parseMp4Ilst(b, payloadStart, payloadEnd, bag);
        } else if (type == 'mdhd' && payloadStart + 20 <= payloadEnd) {
          final version = b[payloadStart];
          if (version == 0 && payloadStart + 20 <= payloadEnd) {
            final timescale = _u32be(b, payloadStart + 12);
            final units = _u32be(b, payloadStart + 16);
            if (timescale > 0) {
              sampleRate ??= timescale;
              duration = Duration(microseconds: (units * 1000000) ~/ timescale);
            }
          }
        } else if (type == 'stsd' && payloadStart + 8 <= payloadEnd) {
          walk(payloadStart + 8, payloadEnd);
        } else if (type == 'alac') {
          isAlac = true;
          if (payloadStart + 28 <= payloadEnd) {
            channels = _u16be(b, payloadStart + 16);
            bitDepth = _u16be(b, payloadStart + 18);
            sampleRate = _u32be(b, payloadStart + 24) >> 16;
          }
        } else if (type == 'mp4a' && payloadStart + 28 <= payloadEnd) {
          channels ??= _u16be(b, payloadStart + 16);
          sampleRate ??= _u32be(b, payloadStart + 24) >> 16;
        }

        pos += size;
      }
    }

    walk(0, b.length);

    return (
      AudioFormat(
        codec: isAlac ? 'ALAC' : 'AAC',
        isLossless: isAlac,
        sampleRateHz: sampleRate,
        bitDepth: isAlac ? (bitDepth ?? 16) : null,
        channels: channels ?? 2,
      ),
      duration,
    );
  }

  static (AudioFormat, Duration) _parseOgg(Uint8List b, String ext, _TagBag bag) {
    bool isOpus = ext == '.opus';
    int? sampleRate;
    int? channels;
    int maxGranule = 0;

    int offset = 0;
    while (offset + 27 <= b.length) {
      if (_ascii(b, offset, 4) != 'OggS') break;
      final granule = _u64le(b, offset + 6);
      if (granule > maxGranule) maxGranule = granule;
      final segments = b[offset + 26];
      if (offset + 27 + segments > b.length) break;
      int bodyLen = 0;
      for (int i = 0; i < segments; i++) {
        bodyLen += b[offset + 27 + i];
      }
      final bodyStart = offset + 27 + segments;
      final bodyEnd = min(b.length, bodyStart + bodyLen);
      if (bodyStart + 8 <= bodyEnd) {
        final sig = _ascii(b, bodyStart, 8);
        if (sig == 'OpusHead' && bodyStart + 16 <= bodyEnd) {
          isOpus = true;
          channels = b[bodyStart + 9];
          sampleRate = 48000;
        } else if (sig == 'OpusTags') {
          _parseVorbisCommentPayload(b, bodyStart + 8, bodyEnd, bag);
        } else if (b[bodyStart] == 1 &&
            bodyStart + 16 <= bodyEnd &&
            _ascii(b, bodyStart + 1, 6) == 'vorbis') {
          channels = b[bodyStart + 11];
          sampleRate = _u32le(b, bodyStart + 12);
        } else if (b[bodyStart] == 3 &&
            bodyStart + 7 <= bodyEnd &&
            _ascii(b, bodyStart + 1, 6) == 'vorbis') {
          _parseVorbisCommentPayload(b, bodyStart + 7, bodyEnd, bag);
        }
      }
      offset = bodyEnd;
    }

    final sr = sampleRate ?? (isOpus ? 48000 : 44100);
    final duration = maxGranule > 0 && sr > 0
        ? Duration(microseconds: (maxGranule * 1000000) ~/ sr)
        : Duration.zero;

    return (
      AudioFormat(
        codec: isOpus ? 'OPUS' : 'OGG Vorbis',
        isLossless: false,
        sampleRateHz: sampleRate,
        channels: channels,
      ),
      duration,
    );
  }

  static void _parseVorbisCommentPayload(
      Uint8List b, int start, int end, _TagBag bag) {
    int pos = start;
    if (pos + 4 > end) return;
    final vendorLen = _u32le(b, pos);
    pos += 4 + vendorLen;
    if (pos + 4 > end) return;
    final count = _u32le(b, pos);
    pos += 4;
    for (int i = 0; i < count && pos + 4 <= end; i++) {
      final len = _u32le(b, pos);
      pos += 4;
      if (pos + len > end) break;
      final entry = utf8.decode(b.sublist(pos, pos + len), allowMalformed: true);
      pos += len;
      final eq = entry.indexOf('=');
      if (eq <= 0) continue;
      final key = entry.substring(0, eq).toUpperCase();
      final val = entry.substring(eq + 1).trim();
      _applyTag(bag, key, val);
    }
  }

  static void _parseFlacPictureBlock(
      Uint8List b, int start, int end, _TagBag bag) {
    int pos = start + 4; // skip picture type
    if (pos + 4 > end) return;
    final mimeLen = _u32be(b, pos);
    pos += 4;
    if (pos + mimeLen + 4 > end) return;
    final mime = utf8.decode(b.sublist(pos, pos + mimeLen), allowMalformed: true);
    pos += mimeLen;
    final descLen = _u32be(b, pos);
    pos += 4 + descLen + 16; // skip description + width/height/depth/colors
    if (pos + 4 > end) return;
    final dataLen = _u32be(b, pos);
    pos += 4;
    if (pos + dataLen <= end && dataLen > 0) {
      bag.artworkMime = mime;
      bag.artworkBytes = b.sublist(pos, pos + dataLen);
    }
  }

  static void _parseRiffInfo(Uint8List b, int start, int end, _TagBag bag) {
    int pos = start;
    while (pos + 8 <= end) {
      final id = _ascii(b, pos, 4);
      final size = _u32le(b, pos + 4);
      pos += 8;
      if (pos + size > end) break;
      final val = utf8
          .decode(b.sublist(pos, pos + size), allowMalformed: true)
          .replaceAll('\x00', '')
          .trim();
      switch (id) {
        case 'INAM':
          _applyTag(bag, 'TITLE', val);
        case 'IART':
          _applyTag(bag, 'ARTIST', val);
        case 'IPRD':
          _applyTag(bag, 'ALBUM', val);
        case 'IGNR':
          _applyTag(bag, 'GENRE', val);
      }
      pos += size + (size & 1);
    }
  }

  static void _parseId3v2(Uint8List tag, _TagBag bag) {
    if (tag.length < 10 || _ascii(tag, 0, 3) != 'ID3') return;
    final major = tag[3];
    int pos = 10;
    while (pos + 10 <= tag.length) {
      final frameId = _ascii(tag, pos, 4);
      if (frameId.codeUnits.any((c) => c == 0)) break;
      final size = major >= 4 ? _synchsafe(tag, pos + 4) : _u32be(tag, pos + 4);
      pos += 10;
      if (size <= 0 || pos + size > tag.length) break;
      if (frameId.startsWith('T') && size > 1) {
        final text = _decodeId3Text(tag.sublist(pos, pos + size));
        switch (frameId) {
          case 'TIT2':
            _applyTag(bag, 'TITLE', text);
          case 'TPE1':
            _applyTag(bag, 'ARTIST', text);
          case 'TALB':
            _applyTag(bag, 'ALBUM', text);
          case 'TPE2':
            _applyTag(bag, 'ALBUMARTIST', text);
          case 'TCON':
            _applyTag(bag, 'GENRE', text);
          case 'TRCK':
            _applyTag(bag, 'TRACKNUMBER', text);
          case 'TPOS':
            _applyTag(bag, 'DISCNUMBER', text);
          case 'TDRC' || 'TYER':
            _applyTag(bag, 'DATE', text);
        }
      } else if (frameId == 'USLT' && size > 5) {
        final lyricText = _decodeId3Uslt(tag.sublist(pos, pos + size));
        _applyTag(bag, 'LYRICS', lyricText);
      }
      pos += size;
    }
  }

  static void _parseMp4Ilst(Uint8List b, int start, int end, _TagBag bag) {
    int pos = start;
    while (pos + 8 <= end) {
      final size = _u32be(b, pos);
      final atom = _ascii(b, pos + 4, 4);
      if (size < 8 || pos + size > end) break;
      int inner = pos + 8;
      while (inner + 8 <= pos + size) {
        final dSize = _u32be(b, inner);
        final dType = _ascii(b, inner + 4, 4);
        if (dSize < 8 || inner + dSize > pos + size) break;
        if (dType == 'data' && dSize > 16) {
          final text = utf8
              .decode(b.sublist(inner + 16, inner + dSize), allowMalformed: true)
              .trim();
          switch (atom) {
            case '\xa9nam':
              _applyTag(bag, 'TITLE', text);
            case '\xa9ART':
              _applyTag(bag, 'ARTIST', text);
            case '\xa9alb':
              _applyTag(bag, 'ALBUM', text);
            case 'aART':
              _applyTag(bag, 'ALBUMARTIST', text);
            case '\xa9gen':
              _applyTag(bag, 'GENRE', text);
            case '\xa9lyr':
              _applyTag(bag, 'LYRICS', text);
          }
        }
        inner += dSize;
      }
      pos += size;
    }
  }

  static void _applyTag(_TagBag bag, String key, String val) {
    if (val.isEmpty) return;
    switch (key) {
      case 'TITLE':
        bag.title = val;
      case 'ARTIST':
        bag.artist = val;
      case 'ALBUM':
        bag.album = val;
      case 'ALBUMARTIST' || 'ALBUM ARTIST':
        bag.albumArtist = val;
      case 'GENRE':
        bag.genre = val;
      case 'LYRICS' || 'UNSYNCEDLYRICS':
        if (val.length <= 262144) bag.embeddedLyrics = val;
      case 'TRACKNUMBER' || 'TRACK':
        bag.trackNumber = int.tryParse(val.split('/').first.trim());
      case 'DISCNUMBER' || 'DISC':
        bag.discNumber = int.tryParse(val.split('/').first.trim());
      case 'DATE' || 'YEAR':
        final match = RegExp(r'\d{4}').firstMatch(val);
        if (match != null) bag.year = int.tryParse(match.group(0)!);
    }
  }

  static String _decodeId3Uslt(Uint8List payload) {
    if (payload.length <= 5) return '';
    final enc = payload[0];
    // Bytes 1..3 are ISO-639-2 language code; skip null-terminated content descriptor
    int bodyStart = 4;
    if (enc == 1 || enc == 2) {
      while (bodyStart + 1 < payload.length) {
        if (payload[bodyStart] == 0 && payload[bodyStart + 1] == 0) {
          bodyStart += 2;
          break;
        }
        bodyStart += 2;
      }
    } else {
      while (bodyStart < payload.length) {
        if (payload[bodyStart] == 0) {
          bodyStart += 1;
          break;
        }
        bodyStart += 1;
      }
    }
    if (bodyStart >= payload.length) return '';
    final full = Uint8List(1 + (payload.length - bodyStart));
    full[0] = enc;
    full.setRange(1, full.length, payload, bodyStart);
    return _decodeId3Text(full);
  }

  static String _decodeId3Text(Uint8List payload) {
    final enc = payload[0];
    final data = payload.sublist(1);
    if (enc == 0) {
      return latin1.decode(data).replaceAll('\x00', '').trim();
    }
    if (enc == 3) {
      return utf8.decode(data, allowMalformed: true).replaceAll('\x00', '').trim();
    }
    // UTF-16
    if (data.length < 2) return '';
    final littleEndian = data[0] == 0xFF && data[1] == 0xFE;
    final start = (data[0] == 0xFF || data[0] == 0xFE) ? 2 : 0;
    final units = <int>[];
    for (int i = start; i + 1 < data.length; i += 2) {
      final code = littleEndian
          ? (data[i] | (data[i + 1] << 8))
          : ((data[i] << 8) | data[i + 1]);
      if (code == 0) break;
      units.add(code);
    }
    return String.fromCharCodes(units).trim();
  }

  static String _ascii(Uint8List b, int offset, int len) =>
      String.fromCharCodes(b, offset, offset + len);

  static int _u16le(Uint8List b, int o) => b[o] | (b[o + 1] << 8);
  static int _u16be(Uint8List b, int o) => (b[o] << 8) | b[o + 1];

  static int _u32le(Uint8List b, int o) =>
      b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

  static int _u32be(Uint8List b, int o) =>
      (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

  static int _u64be(Uint8List b, int o) =>
      (_u32be(b, o) << 32) | _u32be(b, o + 4);

  static int _u64le(Uint8List b, int o) =>
      _u32le(b, o) | (_u32le(b, o + 4) << 32);

  static int _synchsafe(Uint8List b, int o) =>
      ((b[o] & 0x7F) << 21) |
      ((b[o + 1] & 0x7F) << 14) |
      ((b[o + 2] & 0x7F) << 7) |
      (b[o + 3] & 0x7F);

  static double _decodeExtended80(Uint8List b, int o) {
    final expon = ((b[o] & 0x7F) << 8) | b[o + 1];
    final hiMant = _u32be(b, o + 2);
    final loMant = _u32be(b, o + 6);
    if (expon == 0 && hiMant == 0 && loMant == 0) return 0.0;
    final exp = expon - 16383;
    final f = (hiMant * pow(2, exp - 31)) + (loMant * pow(2, exp - 63));
    return (b[o] & 0x80) != 0 ? -f.toDouble() : f.toDouble();
  }
}

class _TagBag {
  _TagBag({required this.title});
  String title;
  String artist = '';
  String album = '';
  String? albumArtist;
  String? genre;
  int? trackNumber;
  int? discNumber;
  int? year;
  Uint8List? artworkBytes;
  String? artworkMime;
  String? embeddedLyrics;
}
