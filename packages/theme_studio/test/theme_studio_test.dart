import 'dart:convert';
import 'dart:typed_data';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_engine/immersive_engine.dart';
import 'package:theme_studio/theme_studio.dart';

Uint8List _buildMinimalZip({
  required String entryName,
  required int compressedSize,
  required int uncompressedSize,
  int externalAttrs = 0,
  int versionMadeBy = 0x031E, // Unix
}) {
  final nameBytes = utf8.encode(entryName);
  final out = BytesBuilder();
  final cdHeader = ByteData(46);
  cdHeader.setUint32(0, 0x02014B50, Endian.little);
  cdHeader.setUint16(4, versionMadeBy, Endian.little);
  cdHeader.setUint32(20, compressedSize, Endian.little);
  cdHeader.setUint32(24, uncompressedSize, Endian.little);
  cdHeader.setUint16(28, nameBytes.length, Endian.little);
  cdHeader.setUint32(38, externalAttrs, Endian.little);
  out.add(cdHeader.buffer.asUint8List());
  out.add(nameBytes);
  final cdSize = 46 + nameBytes.length;

  final eocd = ByteData(22);
  eocd.setUint32(0, 0x06054B50, Endian.little);
  eocd.setUint16(8, 1, Endian.little);
  eocd.setUint16(10, 1, Endian.little);
  eocd.setUint32(12, cdSize, Endian.little);
  eocd.setUint32(16, 0, Endian.little);
  out.add(eocd.buffer.asUint8List());
  return out.toBytes();
}

void main() {
  test('SoundBloomThemeConfig exports and validates .sbtheme JSON safely', () {
    const original = SoundBloomThemeConfig(
      id: 'aurora-glass',
      name: 'Aurora Glass',
      glassBlurSigma: 32,
      glassTintOpacity: 0.14,
      lyricPreset: LyricStylePreset.kinetic,
    );
    final raw = original.exportSbThemeJson();
    final parsed = SoundBloomThemeConfig.parseSbThemeJson(raw);
    expect(parsed.name, 'Aurora Glass');
    expect(parsed.glassBlurSigma, 32);
    expect(parsed.lyricPreset, LyricStylePreset.kinetic);

    expect(
      () => SoundBloomThemeConfig.parseSbThemeJson('{"schemaVersion": 99, "name": "Bad"}'),
      throwsFormatException,
    );
    // XSS, traversal id, and forbidden shader/script keys must throw FormatException
    expect(
      () => SoundBloomThemeConfig.parseSbThemeJson('{"schemaVersion": 1, "name": "<script>alert(1)</script>"}'),
      throwsFormatException,
    );
    expect(
      () => SoundBloomThemeConfig.parseSbThemeJson('{"schemaVersion": 1, "name": "Ok", "id": "../../evil"}'),
      throwsFormatException,
    );
    expect(
      () => SoundBloomThemeConfig.parseSbThemeJson('{"schemaVersion": 1, "name": "Ok", "shaderCode": "void main(){}"}'),
      throwsFormatException,
    );
  });

  test('WorkshopPackageValidator blocks path traversal, symlinks, executables, ZIP bombs, and active SVG', () {
    // Valid clean .sbtheme entry
    final okZip = _buildMinimalZip(
      entryName: 'theme.sbtheme',
      compressedSize: 200,
      uncompressedSize: 400,
    );
    final ok = WorkshopPackageValidator.inspectZipArchiveBytes(okZip);
    expect(ok.entries, ['theme.sbtheme']);

    // Path traversal
    expect(
      () => WorkshopPackageValidator.inspectZipArchiveBytes(
        _buildMinimalZip(entryName: '../../evil.sbtheme', compressedSize: 50, uncompressedSize: 100),
      ),
      throwsA(isA<WorkshopSecurityException>()),
    );
    // Symlink (POSIX 0120000 << 16)
    expect(
      () => WorkshopPackageValidator.inspectZipArchiveBytes(
        _buildMinimalZip(
          entryName: 'theme.sbtheme',
          compressedSize: 50,
          uncompressedSize: 100,
          externalAttrs: 0xA1FF0000,
        ),
      ),
      throwsA(isA<WorkshopSecurityException>()),
    );
    // Executable / shader rejection
    expect(
      () => WorkshopPackageValidator.inspectZipArchiveBytes(
        _buildMinimalZip(entryName: 'payload.dll', compressedSize: 100, uncompressedSize: 100),
      ),
      throwsA(isA<WorkshopSecurityException>()),
    );
    // ZIP bomb ratio > 20x
    expect(
      () => WorkshopPackageValidator.inspectZipArchiveBytes(
        _buildMinimalZip(entryName: 'assets/art.png', compressedSize: 1000, uncompressedSize: 500000),
      ),
      throwsA(isA<WorkshopSecurityException>()),
    );

    // SVG script & remote href rejection
    expect(
      () => WorkshopPackageValidator.validateSvgAsset('<svg><script>alert(1)</script></svg>'),
      throwsA(isA<WorkshopSecurityException>()),
    );
    expect(
      () => WorkshopPackageValidator.validateSvgAsset('<svg onload="evil()"></svg>'),
      throwsA(isA<WorkshopSecurityException>()),
    );
    expect(
      () => WorkshopPackageValidator.validateSvgAsset('<svg><image href="https://evil.example/x.png"/></svg>'),
      throwsA(isA<WorkshopSecurityException>()),
    );

    // Font magic & PNG dimension limits
    expect(
      () => WorkshopPackageValidator.validateFontBytes(Uint8List.fromList([0x4D, 0x5A, 0x90, 0x00, 1, 2, 3, 4, 5, 6, 7, 8])),
      throwsA(isA<WorkshopSecurityException>()),
    );
    final hugePng = Uint8List(24)
      ..[0] = 0x89
      ..[1] = 0x50
      ..[2] = 0x4E
      ..[3] = 0x47;
    ByteData.sublistView(hugePng).setUint32(16, 8192, Endian.big);
    ByteData.sublistView(hugePng).setUint32(20, 8192, Endian.big);
    expect(
      () => WorkshopPackageValidator.validatePngDimensions(hugePng),
      throwsA(isA<WorkshopSecurityException>()),
    );

    expect(
      WorkshopPackageValidator.sanitizeWorkshopMetadataText('<img src=x onerror=alert(1)>Ice'),
      'Ice',
    );
  });

  testWidgets('ThemeStudioView exports and imports .sbtheme JSON live', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var current = SoundBloomThemeConfig.defaultDark;
    await tester.pumpWidget(
      MaterialApp(
        theme: SoundBloomTheme.build(brightness: Brightness.dark),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ThemeStudioView(
                activeTheme: current,
                savedThemes: [current],
                onApplyTheme: (t) => setState(() => current = t),
                onSaveTheme: (_) {},
                onDeleteTheme: (_) {},
                onResetDefaults: () =>
                    setState(() => current = SoundBloomThemeConfig.defaultDark),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Export .sbtheme JSON'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Exported active .sbtheme JSON'), findsOneWidget);
  });
}
