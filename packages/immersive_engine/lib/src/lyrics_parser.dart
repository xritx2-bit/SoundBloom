import 'package:flutter/painting.dart';
import 'package:xml/xml.dart';

enum LyricSyncPrecision { wordLevel, lineLevel, unsynced }

class LyricWord {
  const LyricWord({
    required this.text,
    required this.startTime,
    this.endTime,
  });

  final String text;
  final Duration startTime;
  final Duration? endTime;
}

class LyricLine {
  const LyricLine({
    required this.startTime,
    required this.text,
    this.endTime,
    this.words = const <LyricWord>[],
    this.isInstrumental = false,
  });

  final Duration startTime;
  final Duration? endTime;
  final String text;
  final List<LyricWord> words;
  final bool isInstrumental;

  bool get hasWordTimings => words.isNotEmpty;
}

class ParsedLyrics {
  const ParsedLyrics({
    required this.lines,
    required this.precision,
    this.offset = Duration.zero,
    this.isRtl = false,
  });

  final List<LyricLine> lines;
  final LyricSyncPrecision precision;
  final Duration offset;
  final bool isRtl;

  int activeLineIndexAt(Duration position, {Duration manualOffset = Duration.zero}) {
    if (lines.isEmpty || precision == LyricSyncPrecision.unsynced) return -1;
    final effective = position + offset + manualOffset;
    var active = -1;
    for (int i = 0; i < lines.length; i++) {
      if (lines[i].startTime <= effective) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }

  int activeWordIndexAt(int lineIndex, Duration position,
      {Duration manualOffset = Duration.zero}) {
    if (lineIndex < 0 || lineIndex >= lines.length) return -1;
    final line = lines[lineIndex];
    if (line.words.isEmpty) return -1;
    final effective = position + offset + manualOffset;
    var active = -1;
    for (int i = 0; i < line.words.length; i++) {
      if (line.words[i].startTime <= effective) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }
}

/// Parses Standard LRC, Enhanced LRC (`<mm:ss.xx>`), TTML XML, and plain-text lyrics.
abstract final class LyricsParser {
  static final RegExp _lineTagRegex = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');
  static final RegExp _wordTagRegex = RegExp(r'<(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?>');
  static final RegExp _offsetTagRegex = RegExp(r'\[offset:([+-]?\d+)\]', caseSensitive: false);
  static final RegExp _rtlRegex = RegExp(r'[\u0591-\u07FF\uFB1D-\uFDFD\uFE70-\uFEFC]');

  static const int maxLyricsBytes = 512 * 1024;
  static final RegExp _unsafeXmlDeclRegex = RegExp(
    r'<!(?:DOCTYPE|ENTITY|ELEMENT|ATTLIST)\b',
    caseSensitive: false,
  );

  static ParsedLyrics parseAuto(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > maxLyricsBytes) {
      return const ParsedLyrics(
        lines: <LyricLine>[],
        precision: LyricSyncPrecision.unsynced,
      );
    }
    if (trimmed.startsWith('<') && trimmed.contains('<tt')) {
      return parseTtml(trimmed);
    }
    if (_lineTagRegex.hasMatch(trimmed)) {
      return parseLrc(trimmed);
    }
    return parsePlainText(trimmed);
  }

  static ParsedLyrics parseLrc(String raw) {
    Duration offset = Duration.zero;
    final offsetMatch = _offsetTagRegex.firstMatch(raw);
    if (offsetMatch != null) {
      offset = Duration(milliseconds: int.tryParse(offsetMatch.group(1)!) ?? 0);
    }

    final parsedLines = <LyricLine>[];
    bool anyWordSync = false;

    for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
      final matches = _lineTagRegex.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;
      final body = rawLine.replaceAll(_lineTagRegex, '').trim();

      final words = <LyricWord>[];
      if (_wordTagRegex.hasMatch(body)) {
        anyWordSync = true;
        final wMatches = _wordTagRegex.allMatches(body).toList();
        for (int i = 0; i < wMatches.length; i++) {
          final wm = wMatches[i];
          final start = _durationFromMatch(wm);
          final textStart = wm.end;
          final textEnd = (i + 1 < wMatches.length) ? wMatches[i + 1].start : body.length;
          final wordText = body.substring(textStart, textEnd).trim();
          final end = (i + 1 < wMatches.length) ? _durationFromMatch(wMatches[i + 1]) : null;
          if (wordText.isNotEmpty) {
            words.add(LyricWord(text: wordText, startTime: start, endTime: end));
          }
        }
      }

      final plainLine = body.replaceAll(_wordTagRegex, '').replaceAll(RegExp(r'\s+'), ' ').trim();
      for (final m in matches) {
        final ts = _durationFromMatch(m);
        parsedLines.add(
          LyricLine(
            startTime: ts,
            text: plainLine,
            words: words,
            isInstrumental: plainLine.isEmpty || plainLine == '♪',
          ),
        );
      }
    }

    parsedLines.sort((a, b) => a.startTime.compareTo(b.startTime));
    for (int i = 0; i + 1 < parsedLines.length; i++) {
      final curr = parsedLines[i];
      parsedLines[i] = LyricLine(
        startTime: curr.startTime,
        endTime: parsedLines[i + 1].startTime,
        text: curr.text,
        words: curr.words,
        isInstrumental: curr.isInstrumental,
      );
    }

    return ParsedLyrics(
      lines: parsedLines,
      precision: parsedLines.isEmpty
          ? LyricSyncPrecision.unsynced
          : (anyWordSync ? LyricSyncPrecision.wordLevel : LyricSyncPrecision.lineLevel),
      offset: offset,
      isRtl: _rtlRegex.hasMatch(raw),
    );
  }

  static ParsedLyrics parseTtml(String rawXml) {
    if (rawXml.length > maxLyricsBytes || _unsafeXmlDeclRegex.hasMatch(rawXml)) {
      return const ParsedLyrics(
        lines: <LyricLine>[],
        precision: LyricSyncPrecision.unsynced,
      );
    }
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(rawXml);
    } catch (_) {
      return const ParsedLyrics(
        lines: <LyricLine>[],
        precision: LyricSyncPrecision.unsynced,
      );
    }
    final lines = <LyricLine>[];
    bool anyWordSync = false;

    for (final pElem in doc.findAllElements('p')) {
      final beginAttr = pElem.getAttribute('begin');
      if (beginAttr == null) continue;
      final start = _parseTtmlTimestamp(beginAttr);
      final endAttr = pElem.getAttribute('end');
      final end = endAttr != null ? _parseTtmlTimestamp(endAttr) : null;

      final spans = pElem.findElements('span').toList();
      final words = <LyricWord>[];
      if (spans.isNotEmpty) {
        for (final sp in spans) {
          final sb = sp.getAttribute('begin');
          final se = sp.getAttribute('end');
          final txt = sp.innerText.trim();
          if (sb != null && txt.isNotEmpty) {
            anyWordSync = true;
            words.add(
              LyricWord(
                text: txt,
                startTime: _parseTtmlTimestamp(sb),
                endTime: se != null ? _parseTtmlTimestamp(se) : null,
              ),
            );
          }
        }
      }

      final text = pElem.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
      lines.add(
        LyricLine(
          startTime: start,
          endTime: end,
          text: text,
          words: words,
          isInstrumental: text.isEmpty,
        ),
      );
    }

    lines.sort((a, b) => a.startTime.compareTo(b.startTime));
    return ParsedLyrics(
      lines: lines,
      precision: lines.isEmpty
          ? LyricSyncPrecision.unsynced
          : (anyWordSync ? LyricSyncPrecision.wordLevel : LyricSyncPrecision.lineLevel),
      isRtl: _rtlRegex.hasMatch(rawXml),
    );
  }

  static ParsedLyrics parsePlainText(String raw) {
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .map((l) => LyricLine(startTime: Duration.zero, text: l))
        .toList(growable: false);
    return ParsedLyrics(
      lines: lines,
      precision: LyricSyncPrecision.unsynced,
      isRtl: _rtlRegex.hasMatch(raw),
    );
  }

  static Duration _durationFromMatch(RegExpMatch m) {
    final mins = int.parse(m.group(1)!);
    final secs = int.parse(m.group(2)!);
    final fracStr = m.group(3) ?? '0';
    final millis = switch (fracStr.length) {
      1 => int.parse(fracStr) * 100,
      2 => int.parse(fracStr) * 10,
      _ => int.parse(fracStr.substring(0, 3)),
    };
    return Duration(minutes: mins, seconds: secs, milliseconds: millis);
  }

  static Duration _parseTtmlTimestamp(String value) {
    final v = value.trim();
    if (v.endsWith('s')) {
      final secs = double.tryParse(v.substring(0, v.length - 1)) ?? 0.0;
      return Duration(milliseconds: (secs * 1000).round());
    }
    final parts = v.split(':');
    if (parts.length == 3) {
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      final s = double.tryParse(parts[2]) ?? 0.0;
      return Duration(hours: h, minutes: m, milliseconds: (s * 1000).round());
    }
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]) ?? 0;
      final s = double.tryParse(parts[1]) ?? 0.0;
      return Duration(minutes: m, milliseconds: (s * 1000).round());
    }
    return Duration.zero;
  }

  static TextDirection textDirectionFor(ParsedLyrics lyrics) =>
      lyrics.isRtl ? TextDirection.rtl : TextDirection.ltr;
}
