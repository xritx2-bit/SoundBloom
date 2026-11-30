import 'dart:io';
import 'dart:typed_data';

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
  test('Partial rescans preserve tracks on other or disconnected folders', () async {
    // Generate a minimal, valid PCM WAV header in-memory. This regression
    // test must run without the developer's untracked test-media files.
    final wav = ByteData(44);
    void ascii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        wav.setUint8(offset + i, value.codeUnitAt(i));
      }
    }
    ascii(0, 'RIFF');
    wav.setUint32(4, 36, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    wav.setUint32(16, 16, Endian.little);
    wav.setUint16(20, 1, Endian.little); // PCM
    wav.setUint16(22, 1, Endian.little); // mono
    wav.setUint32(24, 44100, Endian.little);
    wav.setUint32(28, 88200, Endian.little);
    wav.setUint16(32, 2, Endian.little);
    wav.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    wav.setUint32(40, 0, Endian.little);

    final sandbox = await Directory.systemTemp.createTemp('soundbloom-scanner-');
    addTearDown(() async {
      if (await sandbox.exists()) {
        await sandbox.delete(recursive: true);
      }
    });

    final folderA = await Directory(p.join(sandbox.path, 'music-a')).create();
    final folderB = await Directory(p.join(sandbox.path, 'music-b')).create();
    final trackA = p.join(folderA.path, 'first.wav');
    final trackB = p.join(folderB.path, 'second.wav');
    await File(trackA).writeAsBytes(wav.buffer.asUint8List());
    await File(trackB).writeAsBytes(wav.buffer.asUint8List());

    final db = SoundBloomDatabase.openInMemory();
    addTearDown(db.close);
    final scanner = LocalLibraryScanner(database: db);

    await scanner.scanFolders([folderA.path, folderB.path]);
    expect(db.getAllTracks().map((t) => t.sourceUri), containsAll([trackA, trackB]));

    // A deleted file inside the scanned folder is removed from the index.
    await File(trackA).delete();
    // A disconnected library location should keep its indexed metadata.
    await folderB.delete(recursive: true);

    final partial = await scanner.scanFolders([folderA.path]);
    expect(partial.removedMissingCount, 1);
    expect(db.getAllTracks().map((t) => t.sourceUri), isNot(contains(trackA)));
    expect(db.getAllTracks().map((t) => t.sourceUri), contains(trackB));

    final offline = await scanner.scanFolders([folderB.path]);
    expect(offline.removedMissingCount, 0);
    expect(db.getAllTracks().map((t) => t.sourceUri), contains(trackB));
  });

}
