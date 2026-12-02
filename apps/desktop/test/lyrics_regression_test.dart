import 'dart:async';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:audio_output/audio_output.dart';
import 'package:audio_studio/audio_studio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_engine/immersive_engine.dart';
import 'package:path/path.dart' as p;
import 'package:playback_state/playback_state.dart';
import 'package:soundbloom_desktop/src/shell_state.dart';

class _NoopBgAdapter implements PlatformBackgroundAdapter {
  @override
  Future<void> initialize({
    required BackgroundPlaybackConfig config,
    required void Function(MediaRemoteEvent event) onRemoteCommand,
    required void Function(BackgroundWindowState state) onWindowStateChanged,
    required Future<void> Function() onExitRequested,
  }) async {}

  @override
  Future<void> updateConfig(BackgroundPlaybackConfig config) async {}

  @override
  Future<void> publishMediaSession(MediaSessionSnapshot? snapshot) async {}

  @override
  Future<void> showMainWindow() async {}

  @override
  Future<void> hideToTray() async {}

  @override
  Future<void> requestCleanQuit() async {}

  @override
  void dispose() {}
}

class _FakeLyricsClient extends LrclibLyricsClient {
  _FakeLyricsClient({required this.handler})
      : super(baseUrl: 'https://lrclib.example.test');

  final Future<ParsedLyrics?> Function(
    String title,
    String artist,
    bool forceRefresh,
    bool Function()? isCancelled,
  ) handler;

  int callCount = 0;

  @override
  Future<ParsedLyrics?> fetchLyrics({
    required String title,
    required String artist,
    String? album,
    Duration? duration,
    bool forceRefresh = false,
    bool Function()? isCancelled,
  }) {
    callCount++;
    return handler(title, artist, forceRefresh, isCancelled);
  }
}

void main() {
  test('Lyrics priority: manual > sidecar > online, and removing manual restores automatic', () async {
    final tmp = await Directory.systemTemp.createTemp('sb-lyrics-prio-');
    addTearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    final audioPath = p.join(tmp.path, 'song.wav');
    final sidecarPath = p.join(tmp.path, 'song.lrc');
    await File(audioPath).writeAsBytes(const <int>[0, 1, 2, 3]);
    await File(sidecarPath).writeAsString('[00:01.00]Sidecar line');

    final fake = _FakeLyricsClient(
      handler: (_, __, ___, ____) async => LyricsParser.parseLrc('[00:01.00]Online line'),
    );
    final controller = SoundBloomShellController(
      inMemoryStorage: true,
      backgroundAdapter: _NoopBgAdapter(),
      lyricsLookup: fake,
    );
    addTearDown(controller.dispose);

    const track = Track(
      id: 'local-1',
      providerId: 'local',
      title: 'Song One',
      artist: 'Artist',
      album: 'Album',
      duration: Duration(seconds: 10),
      format: AudioFormat(codec: 'WAV', isLossless: true),
      sourceUri: '',
    );
    final localTrack = Track(
      id: track.id,
      providerId: track.providerId,
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: track.duration,
      format: track.format,
      sourceUri: audioPath,
    );

    await controller.playFromList([localTrack], 0);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(controller.currentLyrics.lines.single.text, 'Sidecar line');
    expect(fake.callCount, 0);

    // Manual override supersedes sidecar and cannot be overwritten by retryOnlineLyricsLookup
    controller.saveManualLyrics('[00:02.00]Manual override');
    expect(controller.currentLyrics.lines.single.text, 'Manual override');
    await controller.retryOnlineLyricsLookup();
    expect(controller.currentLyrics.lines.single.text, 'Manual override');

    // Removing manual lyrics restores automatic resolution (sidecar here)
    controller.removeCurrentTrackLyrics();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(controller.currentLyrics.lines.single.text, 'Sidecar line');
  });

  test('Rapid track switching isolates async lyrics requests and failed online retries preserve valid lyrics', () async {
    final trackACompleter = Completer<ParsedLyrics?>();
    var returnNullForB = false;

    final fake = _FakeLyricsClient(
      handler: (title, _, __, isCancelled) async {
        if (title == 'Track A') {
          final res = await trackACompleter.future;
          if (isCancelled?.call() == true) return null;
          return res;
        }
        if (returnNullForB) return null;
        return LyricsParser.parseLrc('[00:01.00]Track B synced');
      },
    );

    final controller = SoundBloomShellController(
      inMemoryStorage: true,
      backgroundAdapter: _NoopBgAdapter(),
      lyricsLookup: fake,
    );
    addTearDown(controller.dispose);

    const trackA = Track(
      id: 'online-a',
      providerId: 'audius',
      title: 'Track A',
      artist: 'Artist',
      album: 'Album',
      duration: Duration(seconds: 60),
      format: AudioFormat(codec: 'MP3', isLossless: false),
    );
    const trackB = Track(
      id: 'online-b',
      providerId: 'audius',
      title: 'Track B',
      artist: 'Artist',
      album: 'Album',
      duration: Duration(seconds: 60),
      format: AudioFormat(codec: 'MP3', isLossless: false),
    );

    await controller.playFromList([trackA, trackB], 0);
    // Switch immediately to Track B before Track A's lookup completes
    await controller.playFromList([trackA, trackB], 1);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(controller.currentLyrics.lines.single.text, 'Track B synced');

    // Now resolve Track A late: must NEVER leak onto Track B
    trackACompleter.complete(LyricsParser.parseLrc('[00:01.00]Stale Track A lyrics'));
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(controller.currentTrack?.id, 'online-b');
    expect(controller.currentLyrics.lines.single.text, 'Track B synced');

    // Failed retry must never overwrite currently valid lyrics
    returnNullForB = true;
    await controller.retryOnlineLyricsLookup();
    expect(controller.currentLyrics.lines.single.text, 'Track B synced');

    // Stale expectedTrackId guards reject late edits/timing changes for wrong track
    controller.saveManualLyrics('[00:05.00]Wrong track', expectedTrackId: 'online-a');
    expect(controller.currentLyrics.lines.single.text, 'Track B synced');
  });

  test('Equalizer adjustments and BitPerfectVerifier never falsely report bit-perfect when DSP is active', () {
    final controller = SoundBloomShellController(
      inMemoryStorage: true,
      backgroundAdapter: _NoopBgAdapter(),
    );
    addTearDown(controller.dispose);

    final bassBoost = BuiltInEqPresets.consumerPresets
        .firstWhere((p) => p.id == 'bass-boost')
        .config;
    controller.updateDspConfig(bassBoost);
    expect(controller.dspConfig.bypass, isFalse);
    expect(controller.dspConfig.preampDb, lessThan(0.0));

    final statusWithDsp = BitPerfectVerifier.evaluate(
      sourceFormat: const AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 96000,
        bitDepth: 24,
      ),
      activeMode: OutputMode.wasapiExclusive,
      bitPerfectRequested: true,
      dspBypassed: controller.dspConfig.bypass,
      resamplingActive: false,
      outputSampleRateHz: 96000,
      outputBitDepth: 24,
      hardwareConfirmedExclusive: true,
    );
    expect(statusWithDsp, BitPerfectStatus.dspProcessed);
  });
}
