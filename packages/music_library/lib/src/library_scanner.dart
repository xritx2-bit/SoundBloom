import 'dart:io';
import 'dart:isolate';

import 'package:app_core/app_core.dart';
import 'package:local_storage/local_storage.dart';
import 'package:path/path.dart' as p;

import 'metadata_parser.dart';

class LibraryScanResult {
  const LibraryScanResult({
    required this.scannedFiles,
    required this.importedTracks,
    required this.removedMissingCount,
    required this.duplicateGroups,
  });

  final int scannedFiles;
  final List<Track> importedTracks;
  final int removedMissingCount;
  final List<List<Track>> duplicateGroups;
}

/// Asynchronous background music library scanner and duplicate detector.
class LocalLibraryScanner {
  LocalLibraryScanner({
    required this.database,
    this.artworkCacheDir,
  });

  final SoundBloomDatabase database;
  final String? artworkCacheDir;

  /// Scans [folders] on a background Dart [Isolate] without blocking the UI thread.
  Future<LibraryScanResult> scanFolders(
    List<String> folders, {
    bool excludeDevTestMedia = false,
  }) async {
    for (final folder in folders) {
      database.addWatchedFolder(folder);
    }

    final parsedList = await Isolate.run(
      () => _scanFoldersIsolate(folders, excludeDevTestMedia: excludeDevTestMedia),
    );

    final tracksToSave = <Track>[];
    for (final parsed in parsedList) {
      String? artUri;
      if (parsed.embeddedArtworkBytes != null && artworkCacheDir != null) {
        final cacheDir = Directory(artworkCacheDir!);
        if (!await cacheDir.exists()) {
          await cacheDir.create(recursive: true);
        }
        final ext = (parsed.embeddedArtworkMime?.contains('png') ?? false)
            ? '.png'
            : '.jpg';
        final artPath = p.join(cacheDir.path, '${parsed.track.id}$ext');
        await File(artPath).writeAsBytes(parsed.embeddedArtworkBytes!);
        artUri = artPath;
      }

      tracksToSave.add(
        Track(
          id: parsed.track.id,
          providerId: parsed.track.providerId,
          title: parsed.track.title,
          artist: parsed.track.artist,
          album: parsed.track.album,
          albumArtist: parsed.track.albumArtist,
          genre: parsed.track.genre,
          trackNumber: parsed.track.trackNumber,
          discNumber: parsed.track.discNumber,
          year: parsed.track.year,
          duration: parsed.track.duration,
          format: parsed.track.format,
          sourceUri: parsed.track.sourceUri,
          artworkUri: artUri,
          isLiked: parsed.track.isLiked,
        ),
      );
    }

    if (tracksToSave.isNotEmpty) {
      database.upsertTracks(tracksToSave);
    }

    // Prune missing files only from directories successfully accessible during
    // this scan. A partial rescan must never remove tracks from other folders,
    // and an unplugged drive must not erase its indexed library entries.
    final accessibleRoots = <String>[];
    for (final folder in folders) {
      if (await Directory(folder).exists()) {
        accessibleRoots.add(p.normalize(p.absolute(folder)));
      }
    }

    final existingTracks = database.getAllTracks();
    final missingUris = <String>[];
    for (final t in existingTracks) {
      final uri = t.sourceUri;
      if (t.providerId != 'local' || uri == null || uri.isEmpty) continue;
      final trackPath = p.normalize(p.absolute(uri));
      final belongsToScan = accessibleRoots.any(
        (root) => p.isWithin(root, trackPath) || p.equals(root, trackPath),
      );
      if (belongsToScan && !File(uri).existsSync()) {
        missingUris.add(uri);
      }
    }
    if (missingUris.isNotEmpty) {
      database.deleteMissingTracksByUris(missingUris);
    }

    final allAfter = database.getAllTracks();
    return LibraryScanResult(
      scannedFiles: parsedList.length,
      importedTracks: tracksToSave,
      removedMissingCount: missingUris.length,
      duplicateGroups: detectDuplicates(allAfter),
    );
  }

  /// Groups tracks sharing identical normalized title, artist, and rounded duration.
  static List<List<Track>> detectDuplicates(List<Track> tracks) {
    final buckets = <String, List<Track>>{};
    for (final t in tracks) {
      final key =
          '${t.title.trim().toLowerCase()}|${t.artist.trim().toLowerCase()}|${t.duration.inSeconds}';
      buckets.putIfAbsent(key, () => <Track>[]).add(t);
    }
    return buckets.values
        .where((group) => group.length > 1)
        .toList(growable: false);
  }

  static bool _isDevTestPath(String filePath) {
    final normalized = filePath.replaceAll('\\', '/').toLowerCase();
    return normalized.contains('/test-media/') ||
        normalized.contains('/test_media/') ||
        normalized.contains('/.git/') ||
        normalized.contains('/.dart_tool/') ||
        normalized.contains('soundbloom_synth_demo') ||
        normalized.contains('demo_tone_25s');
  }

  static Future<List<ParsedAudioMetadata>> _scanFoldersIsolate(
    List<String> folders, {
    bool excludeDevTestMedia = false,
  }) async {
    final results = <ParsedAudioMetadata>[];
    for (final root in folders) {
      final dir = Directory(root);
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(recursive: true, followLinks: false)) {
        if (entity is File && AudioMetadataParser.isSupportedFile(entity.path)) {
          if (excludeDevTestMedia && _isDevTestPath(entity.path)) continue;
          final parsed = await AudioMetadataParser.parseFile(entity.path);
          if (parsed != null) {
            results.add(parsed);
          }
        }
      }
    }
    return results;
  }
}
