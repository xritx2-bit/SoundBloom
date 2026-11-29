import 'dart:io';

import 'package:local_storage/local_storage.dart';
import 'package:music_library/music_library.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('LocalLibraryScanner extracts real metadata from test-media audio files', () async {
    final testMediaDir = p.normalize(p.join(Directory.current.path, '..', '..', 'test-media'));
    expect(Directory(testMediaDir).existsSync(), isTrue);

    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);

    final scanner = LocalLibraryScanner(database: db);
    final result = await scanner.scanFolders([testMediaDir]);

    expect(result.scannedFiles, greaterThanOrEqualTo(9));
    final tracks = db.getAllTracks();

    final hiResFlac = tracks.firstWhere(
      (t) => t.sourceUri!.endsWith('test_96k_24bit.flac'),
    );
    expect(hiResFlac.title, 'HiRes Sine 96k');
    expect(hiResFlac.artist, 'SoundBloom Test');
    expect(hiResFlac.format.codec, 'FLAC');
    expect(hiResFlac.format.isLossless, isTrue);
    expect(hiResFlac.format.sampleRateHz, 96000);
    expect(hiResFlac.format.bitDepth, 24);
    expect(hiResFlac.format.isHiRes, isTrue);

    final wav = tracks.firstWhere(
      (t) => t.sourceUri!.endsWith('test_48k_24bit.wav'),
    );
    expect(wav.format.sampleRateHz, 48000);
    expect(wav.format.bitDepth, 24);
    expect(wav.format.isLossless, isTrue);

    final mp3 = tracks.firstWhere(
      (t) => t.sourceUri!.endsWith('test_320k.mp3'),
    );
    expect(mp3.format.isLossless, isFalse);
    expect(mp3.format.bitrateKbps, 320);

    final alac = tracks.firstWhere(
      (t) => t.sourceUri!.endsWith('test_alac.m4a'),
    );
    expect(alac.format.codec, 'ALAC');
    expect(alac.format.isLossless, isTrue);
  });
}
