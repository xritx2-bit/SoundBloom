import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:audio_studio/audio_studio.dart';
import 'package:design_system/design_system.dart';
import 'package:discovery_engine/discovery_engine.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:immersive_engine/immersive_engine.dart';
import 'package:local_storage/local_storage.dart';
import 'package:music_library/music_library.dart';
import 'package:music_providers/music_providers.dart';
import 'package:platform_adapters/platform_adapters.dart';
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';
import 'package:theme_studio/theme_studio.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SoundBloomMobileApp());
}

class SoundBloomMobileApp extends StatefulWidget {
  const SoundBloomMobileApp({super.key, this.inMemoryStorage = false});

  final bool inMemoryStorage;

  @override
  State<SoundBloomMobileApp> createState() => _SoundBloomMobileAppState();
}

class _SoundBloomMobileAppState extends State<SoundBloomMobileApp>
    with WidgetsBindingObserver {
  static const MethodChannel _audioChannel =
      MethodChannel('app.soundbloom.mobile/audio');

  int _tabIndex = 0;
  SoundBloomThemeConfig _activeTheme = SoundBloomThemeConfig.softLight;
  SoundBloomThemeConfig? _themeDraft;
  final List<SoundBloomThemeConfig> _savedThemes =
      List<SoundBloomThemeConfig>.from(SoundBloomThemeConfig.builtInThemes);
  Set<String> _favoriteThemeIds = <String>{};
  Set<String> _followedCreatorIds = <String>{};
  bool _matchSystemAppearance = false;
  DspChainConfig _dspConfig = BuiltInEqPresets.consumerPresets.first.config;
  final List<EqProfile> _customProfiles = [];

  late SoundBloomDatabase _db;
  late final AuthoritativePlaybackClock _clock;
  late PlaybackQueueManager _queue;
  late DiscoveryEngine _discovery;
  late BackgroundSessionCoordinator _background;

  List<Track> _libraryTracks = const <Track>[];
  final Map<String, String> _trackFilePaths = <String, String>{};
  List<Map<String, dynamic>> _audioDevices = const <Map<String, dynamic>>[];
  UnifiedSearchResult? _searchResult;
  bool _searching = false;
  bool _scanning = false;
  bool _fullscreen = false;
  bool _lowPowerMode = false;
  bool _reducedMotion = false;
  bool _pauseOnDisconnect = true;
  bool _suspendVisualsInBg = true;
  bool _appHidden = false;
  String? _statusMessage;
  String? _documentsDir;

  LyricStylePreset _lyricPreset = LyricStylePreset.wordFlow;
  NowPlayingLayout _layout = NowPlayingLayout.immersiveArtwork;
  MusicReactiveEffect _visualEffect = MusicReactiveEffect.liquidMotion;
  ArtworkEffect _artworkEffect = ArtworkEffect.artworkDiffusion;
  ParsedLyrics _currentLyrics = const ParsedLyrics(
    lines: <LyricLine>[],
    precision: LyricSyncPrecision.unsynced,
  );
  String _currentLyricsRaw = '';
  Duration _lyricManualOffset = Duration.zero;
  bool _lyricsLoading = false;
  int _lyricsRequestSeq = 0;

  // Online Workshop + Auth state
  List<WorkshopThemeListing> _workshopListings = const <WorkshopThemeListing>[];
  bool _workshopBusy = false;
  SoundBloomAuthSession? _workshopAuth;
  String _workshopBackendUrl = 'https://workshop.soundbloom.app';
  String? _workshopStatusMessage;

  // Optional OpenSubsonic state
  String _openSubsonicUrl = '';
  String _openSubsonicUser = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _db = SoundBloomDatabase.openInMemory();
    _clock = AuthoritativePlaybackClock();
    _queue = PlaybackQueueManager(clock: _clock, storage: _db);
    _rebuildDiscovery();

    _background = BackgroundSessionCoordinator(
      clock: _clock,
      queueManager: _queue,
      storage: _db,
      adapter: AndroidMedia3Adapter(
        invokeMethod: (method, [args]) async {
          if (!Platform.isAndroid || widget.inMemoryStorage) return;
          await _audioChannel.invokeMethod<void>(method, args);
        },
      ),
    );

    if (Platform.isAndroid && !widget.inMemoryStorage) {
      _audioChannel.setMethodCallHandler(_handleNativeCallback);
      unawaited(_initializeAndroidPlatform());
    }
  }

  static const String _jamendoClientId =
      String.fromEnvironment('JAMENDO_CLIENT_ID');
  final LrclibLyricsClient _lyricsLookup = LrclibLyricsClient();

  void _rebuildDiscovery([String password = '']) {
    final providers = <MusicCatalogProvider>[
      LocalCatalogProvider(_db),
      RadioBrowserProvider(),
      AudiusCatalogProvider(),
      InternetArchiveCatalogProvider(),
      if (_jamendoClientId.isNotEmpty)
        JamendoCatalogProvider(clientId: _jamendoClientId),
      if (_openSubsonicUrl.isNotEmpty && _openSubsonicUser.isNotEmpty)
        OpenSubsonicProvider(
          serverUrl: _openSubsonicUrl,
          username: _openSubsonicUser,
          password: password,
        ),
    ];
    _discovery = DiscoveryEngine(providers: providers, database: _db);
  }

  Future<void> _initializeAndroidPlatform() async {
    try {
      final paths =
          await _audioChannel.invokeMapMethod<String, String>('getStoragePaths');
      final filesDir = paths?['filesDir'];
      _documentsDir = paths?['documentsDir'];
      if (filesDir != null && filesDir.isNotEmpty) {
        final persistentDb = SoundBloomDatabase.openFile(
          '$filesDir${Platform.pathSeparator}soundbloom_mobile.db',
        );
        _background.dispose();
        await _queue.dispose();
        _db.close();
        _db = persistentDb;
        _queue = PlaybackQueueManager(clock: _clock, storage: _db);
        _background = BackgroundSessionCoordinator(
          clock: _clock,
          queueManager: _queue,
          storage: _db,
          adapter: AndroidMedia3Adapter(
            invokeMethod: (method, [args]) async {
              if (!Platform.isAndroid || widget.inMemoryStorage) return;
              await _audioChannel.invokeMethod<void>(method, args);
            },
          ),
        );
        _rebuildDiscovery();
        _restorePersistedAppearance();
        final loaded = _db.getAllTracks();
        final byId = {for (final t in loaded) t.id: t};
        _queue.restoreSession(byId);
        if (mounted) {
          setState(() => _libraryTracks = loaded);
        }
      }
      await _background.initialize(
        onRemoteCommand: (_) {},
        onWindowStateChanged: (_) {},
        onExitRequested: () async {},
      );
      await refreshAudioDevices();
      await scanMediaStore(quietIfDenied: true);
    } catch (e) {
      if (mounted) {
        setState(
          () => _statusMessage = PrivacySafeLogger.redact(e.toString()),
        );
      }
    }
  }

  Future<dynamic> _handleNativeCallback(MethodCall call) async {
    if (!mounted) return;
    switch (call.method) {
      case 'onPlaybackState':
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final isPlaying = args['isPlaying'] == true;
        final posMs = (args['positionMs'] as num?)?.toInt() ?? 0;
        final durMs = (args['durationMs'] as num?)?.toInt() ?? 0;
        final idx = (args['currentIndex'] as num?)?.toInt() ?? -1;
        if (idx >= 0 && idx < _queue.queue.length && idx != _queue.currentIndex) {
          _queue.setQueue(
            List<Track>.from(_queue.queue),
            startIndex: idx,
            playImmediately: isPlaying,
          );
          _loadSidecarLyricsForCurrentTrack();
        }
        _clock.onTrackTransition(
          duration: Duration(milliseconds: durMs),
          playing: isPlaying,
        );
        _clock.seek(Duration(milliseconds: posMs));
        setState(() {});
      case 'onAudioDevicesChanged':
        final list = (call.arguments as List<dynamic>? ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(growable: false);
        setState(() => _audioDevices = list);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hidden = state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    if (_appHidden != hidden) {
      setState(() => _appHidden = hidden);
      if (hidden) {
        _queue.persistSessionNow();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _background.dispose();
    _queue.dispose();
    _clock.dispose();
    _db.close();
    super.dispose();
  }

  Future<void> scanMediaStore({bool quietIfDenied = false}) async {
    if (!Platform.isAndroid || widget.inMemoryStorage) return;
    setState(() {
      _scanning = true;
      _statusMessage = 'Scanning device MediaStore...';
    });
    try {
      final raw =
          await _audioChannel.invokeListMethod<dynamic>('scanMediaStore') ??
              const [];
      final tracks = <Track>[];
      for (final entry in raw) {
        final m = Map<String, dynamic>.from(entry as Map);
        final mime = '${m['mimeType'] ?? 'audio/mpeg'}'.toLowerCase();
        final filePath = '${m['filePath'] ?? ''}';
        if (filePath.isNotEmpty) {
          _trackFilePaths['${m['id']}'] = filePath;
        }
        final ext = filePath.contains('.')
            ? filePath.split('.').last.toUpperCase()
            : (mime.contains('flac')
                ? 'FLAC'
                : mime.contains('wav')
                    ? 'WAV'
                    : mime.contains('ogg')
                        ? 'OGG'
                        : mime.contains('mp4') || mime.contains('aac')
                            ? 'AAC'
                            : 'MP3');
        final lossless =
            ext == 'FLAC' || ext == 'WAV' || ext == 'ALAC' || ext == 'AIFF';
        tracks.add(
          Track(
            id: '${m['id']}',
            providerId: 'local',
            title: '${m['title'] ?? 'Unknown Title'}',
            artist: '${m['artist'] ?? 'Unknown Artist'}',
            album: '${m['album'] ?? 'Unknown Album'}',
            trackNumber: (m['trackNumber'] as num?)?.toInt(),
            duration: Duration(
              milliseconds: (m['durationMs'] as num?)?.toInt() ?? 0,
            ),
            format: AudioFormat(codec: ext, isLossless: lossless),
            sourceUri: '${m['sourceUri']}',
            artworkUri: m['artworkUri'] as String?,
          ),
        );
      }
      _db.upsertTracks(tracks);
      if (mounted) {
        setState(() {
          _libraryTracks = _db.getAllTracks();
          _statusMessage = 'Indexed ${_libraryTracks.length} local track(s).';
        });
      }
    } catch (e) {
      if (mounted && !quietIfDenied) {
        setState(
          () => _statusMessage =
              'MediaStore scan error: ${PrivacySafeLogger.redact(e.toString())}',
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> refreshAudioDevices() async {
    if (!Platform.isAndroid || widget.inMemoryStorage) return;
    try {
      final raw =
          await _audioChannel.invokeListMethod<dynamic>('getAudioDevices') ??
              const [];
      if (mounted) {
        setState(() {
          _audioDevices = raw
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList(growable: false);
        });
      }
    } catch (_) {}
  }

  Future<void> _playFromList(List<Track> list, int index) async {
    if (index < 0 || index >= list.length) return;
    final selected = list[index];
    final uri = selected.sourceUri ?? '';
    if (uri.startsWith('http://') || uri.startsWith('https://')) {
      try {
        await SoundBloomUrlSecurity.validateAndResolveUri(
          uri,
          allowHttpStream: true,
          allowLocalSelfHosted: selected.providerId == 'opensubsonic',
        );
      } catch (e) {
        if (mounted) {
          setState(
            () => _statusMessage =
                'Blocked unsafe stream URL: ${PrivacySafeLogger.redact(e.toString())}',
          );
        }
        return;
      }
    }

    _queue.setQueue(list, startIndex: index);
    _loadSidecarLyricsForCurrentTrack();
    _clock.onTrackTransition(duration: selected.duration, playing: true);
    _db.recordListeningHistory(selected.id, 0);

    if (Platform.isAndroid && !widget.inMemoryStorage) {
      try {
        await _audioChannel.invokeMethod('setQueueAndPlay', <String, Object?>{
          'items': list
              .map(
                (t) => <String, Object?>{
                  'id': t.id,
                  'title': t.title,
                  'artist': t.artist,
                  'album': t.album,
                  'sourceUri': t.sourceUri ?? '',
                  'artworkUri': t.artworkUri ?? '',
                },
              )
              .toList(growable: false),
          'startIndex': index,
          'positionMs': 0,
          'autoPlay': true,
        });
      } catch (e) {
        if (mounted) {
          setState(
            () => _statusMessage =
                'Playback error: ${PrivacySafeLogger.redact(e.toString())}',
          );
        }
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _togglePlayPause() async {
    final next = !_clock.isPlaying;
    _clock.setPlaying(next);
    if (Platform.isAndroid && !widget.inMemoryStorage) {
      await _audioChannel.invokeMethod(next ? 'play' : 'pause');
    }
    if (mounted) setState(() {});
  }

  Future<void> _seek(Duration pos) async {
    _clock.seek(pos);
    if (Platform.isAndroid && !widget.inMemoryStorage) {
      await _audioChannel.invokeMethod('seekTo', {'positionMs': pos.inMilliseconds});
    }
    if (mounted) setState(() {});
  }

  Future<void> _nextTrack() async {
    final next = _queue.next();
    if (next == null) return;
    _loadSidecarLyricsForCurrentTrack();
    if (Platform.isAndroid && !widget.inMemoryStorage) {
      await _audioChannel.invokeMethod('next');
    }
    if (mounted) setState(() {});
  }

  Future<void> _previousTrack() async {
    final prev = _queue.previous();
    if (prev == null) return;
    _loadSidecarLyricsForCurrentTrack();
    if (Platform.isAndroid && !widget.inMemoryStorage) {
      await _audioChannel.invokeMethod('previous');
    }
    if (mounted) setState(() {});
  }

  Future<void> _updateDspConfig(DspChainConfig config) async {
    setState(() => _dspConfig = config);
    if (!widget.inMemoryStorage) {
      try {
        _db.setSetting('dsp_config_json', jsonEncode(config.toJson()));
      } catch (_) {}
    }
    if (Platform.isAndroid && !widget.inMemoryStorage) {
      final bandGains = config.bands.map((b) => b.enabled ? b.gainDb : 0.0).toList();
      await _audioChannel.invokeMethod('setEqualizer', <String, Object?>{
        'bypass': config.bypass,
        'preampDb': config.preampDb,
        'bandGainsDb': bandGains,
      });
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (!mounted) return;
    _syncSystemBrightness(
      WidgetsBinding.instance.platformDispatcher.platformBrightness,
    );
  }

  void _syncSystemBrightness(Brightness b) {
    if (!_matchSystemAppearance) return;
    final next = b == Brightness.dark
        ? SoundBloomThemeConfig.midnightMinimal
        : SoundBloomThemeConfig.softLight;
    if (_activeTheme.brightness != next.brightness) {
      _applyTheme(next);
    }
  }

  void _restorePersistedAppearance() {
    _favoriteThemeIds = _db.getFavoriteWorkshopThemeIds();
    _followedCreatorIds = _db.getFollowedCreatorIds();
    _matchSystemAppearance = _db.getSetting('match_system_appearance') == 'true';

    final customRaw = _db.getSetting('saved_custom_themes');
    if (customRaw != null && customRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(customRaw) as List<Object?>;
        for (final entry in decoded) {
          final parsed = SoundBloomThemeConfig.parseOrDefault(jsonEncode(entry));
          _savedThemes.removeWhere((t) => t.id == parsed.id);
          _savedThemes.add(parsed);
        }
      } catch (_) {}
    }

    final activeRaw = _db.getSetting('active_theme_json');
    if (activeRaw != null && activeRaw.trim().isNotEmpty) {
      final restored = SoundBloomThemeConfig.parseOrDefault(activeRaw);
      _activeTheme = restored;
      _lyricPreset = restored.lyricPreset;
      _layout = restored.nowPlayingLayout;
      _visualEffect = restored.visualEffect;
      _artworkEffect = restored.artworkEffect;
    }

    final draftRaw = _db.getSetting('theme_draft_json');
    if (draftRaw != null && draftRaw.trim().isNotEmpty) {
      _themeDraft = SoundBloomThemeConfig.parseOrDefault(draftRaw);
    }

    final dspRaw = _db.getSetting('dsp_config_json');
    if (dspRaw != null && dspRaw.trim().isNotEmpty) {
      try {
        _dspConfig = DspChainConfig.fromJson(
          jsonDecode(dspRaw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }

    final customEqRaw = _db.getSetting('custom_eq_profiles_json');
    if (customEqRaw != null && customEqRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(customEqRaw) as List<dynamic>;
        for (final item in decoded.whereType<Map<String, dynamic>>()) {
          final id = '${item['id'] ?? ''}';
          final name = '${item['name'] ?? ''}';
          final cfgMap = item['config'] as Map<String, dynamic>?;
          if (id.isEmpty || name.isEmpty || cfgMap == null) continue;
          _customProfiles.add(
            EqProfile(
              id: id,
              name: name,
              deviceType: '${item['deviceType'] ?? 'Custom'}',
              config: DspChainConfig.fromJson(cfgMap),
            ),
          );
        }
      } catch (_) {}
    }
  }

  void _persistAppearance() {
    if (widget.inMemoryStorage) return;
    try {
      _db.setSetting(
        'match_system_appearance',
        _matchSystemAppearance ? 'true' : 'false',
      );
      _db.setSetting('active_theme_json', _activeTheme.exportSbThemeJson());
      final customOnly = _savedThemes
          .where((t) =>
              !SoundBloomThemeConfig.builtInThemes.any((b) => b.id == t.id))
          .map((t) => t.toJson())
          .toList(growable: false);
      _db.setSetting('saved_custom_themes', jsonEncode(customOnly));
    } catch (_) {}
  }

  void _persistCustomProfiles() {
    if (widget.inMemoryStorage) return;
    try {
      final encoded = jsonEncode(
        _customProfiles
            .map(
              (p) => <String, dynamic>{
                'id': p.id,
                'name': p.name,
                'deviceType': p.deviceType,
                'config': p.config.toJson(),
              },
            )
            .toList(growable: false),
      );
      _db.setSetting('custom_eq_profiles_json', encoded);
    } catch (_) {}
  }

  void _applyTheme(SoundBloomThemeConfig theme) {
    setState(() {
      _activeTheme = theme;
      _lyricPreset = theme.lyricPreset;
      _layout = theme.nowPlayingLayout;
      _visualEffect = theme.visualEffect;
      _artworkEffect = theme.artworkEffect;
    });
    _persistAppearance();
  }

  static bool _isLocalTrack(Track? track) {
    if (track == null) return false;
    return track.providerId == 'local' || track.providerId == 'offline';
  }

  void _setParsedLyrics(
    String rawText, {
    Duration offset = Duration.zero,
  }) {
    _currentLyricsRaw = rawText;
    _lyricManualOffset = offset;
    _currentLyrics = rawText.trim().isEmpty
        ? const ParsedLyrics(
            lines: <LyricLine>[],
            precision: LyricSyncPrecision.unsynced,
          )
        : LyricsParser.parseAuto(rawText);
  }

  static String _reconstructRawLyrics(ParsedLyrics parsed) {
    final buf = StringBuffer();
    for (final line in parsed.lines) {
      final ms = line.startTime.inMilliseconds;
      final min = (ms ~/ 60000).toString().padLeft(2, '0');
      final sec = ((ms % 60000) ~/ 1000).toString().padLeft(2, '0');
      final cs = ((ms % 1000) ~/ 10).toString().padLeft(2, '0');
      if (line.startTime > Duration.zero ||
          parsed.precision != LyricSyncPrecision.unsynced) {
        buf.writeln('[$min:$sec.$cs]${line.text}');
      } else {
        buf.writeln(line.text);
      }
    }
    return buf.toString().trimRight();
  }

  void _loadSidecarLyricsForCurrentTrack() {
    final seq = ++_lyricsRequestSeq;
    _lyricsLoading = false;
    _lyricManualOffset = Duration.zero;
    _currentLyricsRaw = '';

    final track = _queue.currentTrack;
    if (track == null) {
      _setParsedLyrics('');
      return;
    }

    final stored = _db.getTrackLyrics(track.id);
    if (stored != null && (stored.isManual || widget.inMemoryStorage) && stored.rawText.trim().isNotEmpty) {
      _setParsedLyrics(stored.rawText, offset: Duration(milliseconds: stored.timingOffsetMs));
      return;
    }
    final candidatePath = _trackFilePaths[track.id] ?? track.sourceUri;
    _setParsedLyrics('');
    if (!widget.inMemoryStorage) {
      unawaited(_loadAsyncLyricsForTrack(track, seq, candidatePath));
    }
  }

  Future<void> _loadAsyncLyricsForTrack(
    Track track,
    int seq,
    String? candidatePath,
  ) async {
    // 3) Embedded audio metadata tags if a direct local path is readable
    if (candidatePath != null &&
        _isLocalTrack(track) &&
        !candidatePath.startsWith('content://') &&
        File(candidatePath).existsSync()) {
      try {
        final meta = await AudioMetadataParser.parseFile(candidatePath);
        final embedded = meta?.embeddedLyrics;
        if (seq != _lyricsRequestSeq || !mounted || _queue.currentTrack?.id != track.id) {
          return;
        }
        if (embedded != null && embedded.trim().isNotEmpty) {
          setState(() => _setParsedLyrics(embedded));
          return;
        }
      } catch (_) {}
    }

    if (!mounted || seq != _lyricsRequestSeq || _queue.currentTrack?.id != track.id) return;
    // Local sidecar .lrc / .ttml / .txt file
    if (_isLocalTrack(track) && candidatePath != null &&
        !candidatePath.startsWith('content://') &&
        !candidatePath.startsWith('http')) {
      final dot = candidatePath.lastIndexOf('.');
      final stem = dot > 0 ? candidatePath.substring(0, dot) : candidatePath;
      for (final ext in const ['.lrc', '.ttml', '.txt']) {
        final f = File('$stem$ext');
        if (f.existsSync()) {
          try {
            if (await f.length() > 512 * 1024) continue;
            final content = await f.readAsString();
            if (!mounted || seq != _lyricsRequestSeq || _queue.currentTrack?.id != track.id) return;
            if (content.trim().isNotEmpty) {
              setState(() => _setParsedLyrics(content));
              return;
            }
          } catch (_) {}
        }
      }
    }


    if (!mounted || seq != _lyricsRequestSeq || _queue.currentTrack?.id != track.id) return;
    final cached = _db.getTrackLyrics(track.id);
    if (cached != null && cached.rawText.trim().isNotEmpty) {
      setState(() => _setParsedLyrics(cached.rawText, offset: Duration(milliseconds: cached.timingOffsetMs)));
      return;
    }
    if (track.providerId != 'radio_browser') {
      await _fetchRemoteLyricsForTrack(track, seq);
    }
  }

  Future<bool> _fetchRemoteLyricsForTrack(
    Track track,
    int seq, {
    bool forceRefresh = false,
  }) async {
    if (mounted) setState(() => _lyricsLoading = true);
    try {
      final fetched = await _lyricsLookup.fetchLyrics(
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration,
        forceRefresh: forceRefresh,
        isCancelled: () => !mounted || seq != _lyricsRequestSeq,
      );
      if (seq != _lyricsRequestSeq || !mounted || _queue.currentTrack?.id != track.id) {
        return false;
      }
      if (fetched != null && fetched.lines.isNotEmpty) {
        setState(() {
          _currentLyrics = fetched;
          _currentLyricsRaw = _reconstructRawLyrics(fetched);
        });
        return true;
      }
      return false;
    } finally {
      if (seq == _lyricsRequestSeq && mounted) {
        setState(() => _lyricsLoading = false);
      }
    }
  }

  Future<void> _retryOnlineLyrics() async {
    final track = _queue.currentTrack;
    if (track == null || track.providerId == 'radio_browser') return;
    if (_db.getTrackLyrics(track.id)?.isManual == true) return;
    final seq = ++_lyricsRequestSeq;
    final found =
        await _fetchRemoteLyricsForTrack(track, seq, forceRefresh: true);
    if (!mounted || seq != _lyricsRequestSeq || _queue.currentTrack?.id != track.id) {
      return;
    }
    if (found && _currentLyrics.lines.isNotEmpty) {
      _db.saveTrackLyrics(
        trackId: track.id,
        rawText: _currentLyricsRaw,
        timingOffsetMs: _lyricManualOffset.inMilliseconds,
        isManual: false,
        sourceLabel: 'LRCLIB',
      );
    }
  }

  Future<void> _findLyricsOnline() async {
    final track = _queue.currentTrack;
    if (track == null || track.providerId == 'radio_browser') return;
    if (_db.getTrackLyrics(track.id)?.isManual == true) return;
    final seq = ++_lyricsRequestSeq;
    final found =
        await _fetchRemoteLyricsForTrack(track, seq, forceRefresh: true);
    if (!mounted || seq != _lyricsRequestSeq || _queue.currentTrack?.id != track.id) return;
    if (found && _currentLyrics.lines.isNotEmpty) {
      _db.saveTrackLyrics(
        trackId: track.id,
        rawText: _currentLyricsRaw,
        timingOffsetMs: _lyricManualOffset.inMilliseconds,
        isManual: false,
        sourceLabel: 'LRCLIB',
      );
    }
  }

  void _saveManualLyrics(String rawText) {
    final track = _queue.currentTrack;
    if (track == null) return;
    final clean = rawText.replaceAll('\u0000', '').trim();
    if (clean.isEmpty) {
      _removeCurrentLyrics();
      return;
    }
    ++_lyricsRequestSeq;
    _lyricsLoading = false;
    _db.saveTrackLyrics(
      trackId: track.id,
      rawText: clean,
      timingOffsetMs: _lyricManualOffset.inMilliseconds,
      isManual: true,
      sourceLabel: 'manual',
    );
    setState(() => _setParsedLyrics(clean, offset: _lyricManualOffset));
  }

  void _removeCurrentLyrics() {
    final track = _queue.currentTrack;
    if (track != null) _db.deleteTrackLyrics(track.id);
    setState(_loadSidecarLyricsForCurrentTrack);
  }

  Future<String?> _pickFileContent() async {
    if (!Platform.isAndroid || widget.inMemoryStorage) return null;
    try {
      return await _audioChannel.invokeMethod<String>('pickOpenFile');
    } catch (_) {
      return null;
    }
  }

  Future<void> _showMobileLyricsDialog(BuildContext context) async {
    final trackId = _queue.currentTrack?.id;
    final ctrl = TextEditingController(text: _currentLyricsRaw);
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Track Lyrics'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final imported = await _pickFileContent();
                    if (ctx.mounted && imported != null && imported.trim().isNotEmpty) {
                      ctrl.text = imported;
                    }
                  },
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Import .lrc or .txt file'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: ctrl,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText: '[00:12.40] Paste LRC or plain lyrics...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (result != null && mounted && _queue.currentTrack?.id == trackId) {
        _saveManualLyrics(result);
      }
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _showMobileTimingDialog(BuildContext context) async {
    final trackId = _queue.currentTrack?.id;
    var offsetMs = _lyricManualOffset.inMilliseconds.toDouble();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Adjust Lyrics Timing'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Offset: ${(offsetMs / 1000).toStringAsFixed(2)}s'),
              Slider(
                value: offsetMs.clamp(-10000, 10000),
                min: -10000,
                max: 10000,
                divisions: 200,
                onChanged: (v) {
                  setDlgState(() => offsetMs = v);
                  if (!mounted || _queue.currentTrack?.id != trackId) return;
                  final dur = Duration(milliseconds: v.round());
                  setState(() => _lyricManualOffset = dur);
                  final track = _queue.currentTrack;
                  if (track != null) {
                    _db.updateTrackLyricsOffset(track.id, dur.inMilliseconds);
                  }
                },
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _searchGlobal(String query) async {
    if (query.trim().isEmpty) return;
    setState(() => _searching = true);
    try {
      final res = await _discovery.searchAll(query.trim());
      if (mounted) setState(() => _searchResult = res);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  static bool _isLocalDevUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final h = uri.host.toLowerCase();
    return h == 'localhost' || h == '127.0.0.1' || h == '::1' || h == '10.0.2.2';
  }

  Future<void> _refreshWorkshop(String backendUrl) async {
    _workshopBackendUrl = backendUrl.trim();
    setState(() {
      _workshopBusy = true;
      _workshopStatusMessage = null;
    });
    try {
      final repo = SoundBloomWorkshopRepository(endpointBaseUrl: _workshopBackendUrl);
      _workshopListings = await repo.fetchWorkshopThemes(
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      _workshopStatusMessage =
          'Loaded ${_workshopListings.length} validated community theme(s).';
    } catch (e) {
      _workshopStatusMessage =
          'Workshop fetch failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      if (mounted) setState(() => _workshopBusy = false);
    }
  }

  Future<void> _publishTheme(String backendUrl) async {
    final auth = _workshopAuth;
    if (auth == null) return;
    _workshopBackendUrl = backendUrl.trim();
    setState(() => _workshopBusy = true);
    try {
      final repo = SoundBloomWorkshopRepository(endpointBaseUrl: _workshopBackendUrl);
      final published = await repo.publishToWorkshop(
        _activeTheme,
        authToken: auth.accessToken,
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      _workshopListings = [published, ..._workshopListings];
      _workshopStatusMessage = 'Published "${published.name}" to Workshop.';
    } catch (e) {
      _workshopStatusMessage =
          'Publish failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      if (mounted) setState(() => _workshopBusy = false);
    }
  }

  Future<void> _downloadTheme(String backendUrl, String themeId) async {
    _workshopBackendUrl = backendUrl.trim();
    setState(() => _workshopBusy = true);
    try {
      final repo = SoundBloomWorkshopRepository(endpointBaseUrl: _workshopBackendUrl);
      final res = await repo.downloadTheme(
        themeId,
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      if (!_savedThemes.any((s) => s.id == res.config.id)) {
        _savedThemes.add(res.config);
      }
      _applyTheme(res.config);
      _workshopStatusMessage = 'Downloaded & applied "${res.config.name}".';
    } catch (e) {
      _workshopStatusMessage =
          'Download failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      if (mounted) setState(() => _workshopBusy = false);
    }
  }

  Future<void> _submitReview(
    String backendUrl,
    String themeId,
    int rating,
    String comment,
  ) async {
    final auth = _workshopAuth;
    if (auth == null) return;
    try {
      final repo = SoundBloomWorkshopRepository(endpointBaseUrl: backendUrl.trim());
      await repo.submitReview(
        themeId: themeId,
        rating: rating,
        comment: comment,
        authToken: auth.accessToken,
        allowLocalTestEndpoint: _isLocalDevUrl(backendUrl),
      );
      if (mounted) {
        setState(() => _workshopStatusMessage = 'Submitted $rating-star rating.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _workshopStatusMessage =
            'Rating failed: ${PrivacySafeLogger.redact(e.toString())}');
      }
    }
  }

  Future<void> _reportTheme(
    String backendUrl,
    String themeId,
    String reason,
  ) async {
    final auth = _workshopAuth;
    if (auth == null) return;
    try {
      final repo = SoundBloomWorkshopRepository(endpointBaseUrl: backendUrl.trim());
      await repo.reportTheme(
        themeId: themeId,
        reason: reason,
        authToken: auth.accessToken,
        allowLocalTestEndpoint: _isLocalDevUrl(backendUrl),
      );
      if (mounted) {
        setState(() => _workshopStatusMessage = 'Report submitted.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _workshopStatusMessage =
            'Report failed: ${PrivacySafeLogger.redact(e.toString())}');
      }
    }
  }

  Future<void> _workshopLogin(
    String backendUrl,
    String email,
    String password,
    String? mfaCode,
  ) async {
    _workshopBackendUrl = backendUrl.trim();
    setState(() => _workshopBusy = true);
    try {
      final auth = SoundBloomAuthClient(endpointBaseUrl: _workshopBackendUrl);
      _workshopAuth = await auth.login(
        email: email,
        password: password,
        mfaCode: mfaCode,
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      _workshopStatusMessage = 'Signed in as ${_workshopAuth!.email}.';
    } catch (e) {
      _workshopStatusMessage =
          'Sign in failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      if (mounted) setState(() => _workshopBusy = false);
    }
  }

  Future<void> _workshopRegister(
    String backendUrl,
    String email,
    String password,
    String displayName,
  ) async {
    _workshopBackendUrl = backendUrl.trim();
    setState(() => _workshopBusy = true);
    try {
      final auth = SoundBloomAuthClient(endpointBaseUrl: _workshopBackendUrl);
      final devToken = await auth.register(
        email: email,
        password: password,
        displayName: displayName.isEmpty ? 'SoundBloom Listener' : displayName,
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      if (devToken.isNotEmpty) {
        await auth.verifyEmail(
          token: devToken,
          allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
        );
        _workshopStatusMessage = 'Registered & verified. You can now Sign In.';
      } else {
        _workshopStatusMessage = 'Registration submitted. Verify via email.';
      }
    } catch (e) {
      _workshopStatusMessage =
          'Registration failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      if (mounted) setState(() => _workshopBusy = false);
    }
  }

  Future<void> _exportSbThemeFile([SoundBloomThemeConfig? themeToExport]) async {
    final target = themeToExport ?? _activeTheme;
    final safeName = target.name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_\-]'), '_');
    final fileName = '${safeName.isEmpty ? 'theme' : safeName}.sbtheme';

    if (Platform.isAndroid && !widget.inMemoryStorage) {
      try {
        final saved = await _audioChannel.invokeMethod<bool>(
          'pickSaveFile',
          <String, Object?>{
            'suggestedName': fileName,
            'content': target.exportSbThemeJson(),
          },
        );
        if (saved == true && mounted) {
          setState(() => _statusMessage = 'Exported "$fileName".');
          return;
        }
      } catch (_) {}
    }

    final dir = _documentsDir ?? Directory.systemTemp.path;
    final file = File('$dir${Platform.pathSeparator}$fileName');
    await SoundBloomWorkshopRepository().exportSbThemeFile(target, file.path);
    if (mounted) {
      setState(() => _statusMessage = 'Exported theme to ${file.path}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final suspendVisuals = _suspendVisualsInBg && _appHidden;
    final tokens = _activeTheme.toGlassTokens(
      lowPowerOpaqueMode: _lowPowerMode || suspendVisuals,
      reducedMotion: _reducedMotion,
    );
    final theme = SoundBloomTheme.build(
      brightness: _activeTheme.brightness,
      tokens: tokens,
    );
    final current = _queue.currentTrack;

    return MaterialApp(
      title: 'SoundBloom',
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Builder(
        builder: (navCtx) => _fullscreen
            ? ImmersiveFullscreenView(
                track: current,
                position: _clock.currentPosition,
                duration: _clock.duration,
                isPlaying: _clock.isPlaying,
                lyrics: _currentLyrics,
                layout: _layout,
                lyricPreset: _lyricPreset,
                visualEffectConfig: _activeTheme.toVisualEffectConfig(),
                artworkEffectConfig: _activeTheme.toArtworkEffectConfig(),
                analysis: AudioAnalysisFrame.unavailable,
                isLiked: current?.isLiked ?? false,
                lyricFontScale: _activeTheme.lyricFontScale,
                lyricLineSpacing: _activeTheme.lyricLineSpacing,
                lyricAlignment: _activeTheme.lyricAlignment,
                lyricHighlightHex: _activeTheme.lyricHighlightHex,
                lyricSoftFocusBlur: _activeTheme.lyricSoftFocusBlur,
                lyricManualOffset: _lyricManualOffset,
                lyricsLoading: _lyricsLoading,
                onTogglePlayPause: () => unawaited(_togglePlayPause()),
                onNext: () => unawaited(_nextTrack()),
                onPrevious: () => unawaited(_previousTrack()),
                onSeek: (pos) => unawaited(_seek(pos)),
                onToggleLike: current == null
                    ? null
                    : () {
                        _db.setTrackLiked(current.id, !current.isLiked);
                        setState(() => _libraryTracks = _db.getAllTracks());
                      },
                onExitFullscreen: () => setState(() => _fullscreen = false),
                onSelectPreset: (p) {
                  _applyTheme(_activeTheme.copyWith(lyricPreset: p));
                },
                onSelectLayout: (l) {
                  _applyTheme(_activeTheme.copyWith(nowPlayingLayout: l));
                },
                onSelectEffect: (e) {
                  _applyTheme(_activeTheme.copyWith(visualEffect: e));
                },
                onAddLocalLyrics: () => _showMobileLyricsDialog(navCtx),
                onEditLocalLyrics: () => _showMobileLyricsDialog(navCtx),
                onReplaceLocalLyrics: () async {
                  final raw = await _pickFileContent();
                  if (raw != null && raw.trim().isNotEmpty) {
                    _saveManualLyrics(raw);
                  }
                },
                onAdjustLyricsTiming: () => _showMobileTimingDialog(navCtx),
                onRemoveLocalLyrics: _removeCurrentLyrics,
                onFindOnlineLyrics: _findLyricsOnline,
                onRetryOnlineLyrics: _retryOnlineLyrics,
                reducedMotion: _reducedMotion,
                lowPowerMode: _lowPowerMode || suspendVisuals,
                suspendVisuals: suspendVisuals,
              )
            : Scaffold(
                appBar: AppBar(
                  title: const Row(
                    children: [
                      SoundBloomBrandMark(size: 26),
                      SizedBox(width: 10),
                      Text('SoundBloom'),
                    ],
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'Lyrics Style',
                      onPressed: () {
                        final nextIdx =
                            (_lyricPreset.index + 1) % LyricStylePreset.values.length;
                        _applyTheme(
                          _activeTheme.copyWith(
                            lyricPreset: LyricStylePreset.values[nextIdx],
                          ),
                        );
                      },
                      icon: const TechnicalIcon(TechnicalIconName.lyrics, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Now Playing',
                      onPressed: () => setState(() => _fullscreen = true),
                      icon: const TechnicalIcon(TechnicalIconName.effects, size: 20),
                    ),
                  ],
                ),
                body: Column(
                  children: [
                    if (_statusMessage != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _statusMessage!,
                                style: theme.textTheme.bodySmall,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              iconSize: 16,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () =>
                                  setState(() => _statusMessage = null),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: IndexedStack(
                        index: _tabIndex,
                        children: [
                          _MobileLibraryTab(
                            tracks: _libraryTracks,
                            scanning: _scanning,
                            currentTrackId: current?.id,
                            onScan: () => unawaited(scanMediaStore()),
                            onPlayTrack: (i) =>
                                unawaited(_playFromList(_libraryTracks, i)),
                            onToggleLike: (t) {
                              _db.setTrackLiked(t.id, !t.isLiked);
                              setState(() => _libraryTracks = _db.getAllTracks());
                            },
                          ),
                          _MobileSearchTab(
                            searching: _searching,
                            result: _searchResult,
                            onSearch: _searchGlobal,
                            onPlayTrack: (list, idx) =>
                                unawaited(_playFromList(list, idx)),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: AudioStudioView(
                              config: _dspConfig,
                              bitPerfectActive: false,
                              onDisableBitPerfect: () {},
                              onConfigChanged: (c) => unawaited(_updateDspConfig(c)),
                              customProfiles: _customProfiles,
                              onSaveProfile: (p) {
                                setState(() => _customProfiles.add(p));
                                _persistCustomProfiles();
                              },
                              sampleRateHz: current?.format.sampleRateHz ?? 48000,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: _tabIndex == 3
                                ? ThemeStudioView(
                                    activeTheme: _activeTheme,
                                    savedThemes: _savedThemes,
                                    initialDraft: _themeDraft,
                                    onSaveDraft: (d) {
                                      setState(() => _themeDraft = d);
                                      if (!widget.inMemoryStorage) {
                                        _db.setSetting(
                                          'theme_draft_json',
                                          d == null ? '' : d.exportSbThemeJson(),
                                        );
                                      }
                                    },
                                    onApplyTheme: _applyTheme,
                                    onSaveTheme: (t) {
                                      setState(() {
                                        _savedThemes.removeWhere((s) => s.id == t.id);
                                        _savedThemes.add(t);
                                      });
                                      _persistAppearance();
                                    },
                                    onDeleteTheme: (id) {
                                      if (SoundBloomThemeConfig.builtInThemes
                                          .any((b) => b.id == id)) {
                                        return;
                                      }
                                      setState(() {
                                        _savedThemes.removeWhere((s) => s.id == id);
                                        if (_activeTheme.id == id) {
                                          _activeTheme =
                                              SoundBloomThemeConfig.softLight;
                                        }
                                      });
                                      _persistAppearance();
                                    },
                                    onResetDefaults: () =>
                                        _applyTheme(SoundBloomThemeConfig.softLight),
                                    workshopListings: _workshopListings,
                                    workshopBusy: _workshopBusy,
                                    workshopAuthEmail: _workshopAuth?.email,
                                    workshopBackendUrl: _workshopBackendUrl,
                                    workshopStatusMessage: _workshopStatusMessage,
                                    favoriteThemeIds: _favoriteThemeIds,
                                    followedCreatorIds: _followedCreatorIds,
                                    onToggleFavoriteTheme: (id) {
                                      _db.toggleFavoriteWorkshopTheme(id);
                                      setState(() {
                                        _favoriteThemeIds =
                                            _db.getFavoriteWorkshopThemeIds();
                                      });
                                    },
                                    onToggleFollowCreator: (authorId, authorName) {
                                      _db.toggleFollowCreator(authorId, authorName);
                                      setState(() {
                                        _followedCreatorIds =
                                            _db.getFollowedCreatorIds();
                                      });
                                    },
                                    onRefreshWorkshop: _refreshWorkshop,
                                    onPublishToWorkshop: _publishTheme,
                                    onDownloadWorkshopTheme: _downloadTheme,
                                    onSubmitReview: _submitReview,
                                    onReportTheme: _reportTheme,
                                    onWorkshopLogin: _workshopLogin,
                                    onWorkshopRegister: _workshopRegister,
                                    onWorkshopLogout: () => setState(() {
                                      _workshopAuth = null;
                                      _workshopStatusMessage = 'Signed out.';
                                    }),
                                    onImportThemeFile: _pickFileContent,
                                    onExportThemeFile: _exportSbThemeFile,
                                  )
                                : const SizedBox.shrink(),
                          ),
                          _MobileSettingsTab(
                            activeTheme: _activeTheme,
                            matchSystemAppearance: _matchSystemAppearance,
                            lowPowerMode: _lowPowerMode,
                            reducedMotion: _reducedMotion,
                            pauseOnDisconnect: _pauseOnDisconnect,
                            suspendVisualsInBg: _suspendVisualsInBg,
                            audioDevices: _audioDevices,
                            lyricPreset: _lyricPreset,
                            layout: _layout,
                            visualEffect: _visualEffect,
                            artworkEffect: _artworkEffect,
                            openSubsonicUrl: _openSubsonicUrl,
                            openSubsonicUser: _openSubsonicUser,
                            onSelectBuiltInTheme: (t) {
                              setState(() => _matchSystemAppearance = false);
                              _applyTheme(t);
                            },
                            onMatchSystemChanged: (val) {
                              setState(() => _matchSystemAppearance = val);
                              if (val) {
                                _syncSystemBrightness(
                                  WidgetsBinding.instance.platformDispatcher
                                      .platformBrightness,
                                );
                              } else {
                                _persistAppearance();
                              }
                            },
                            onLowPowerChanged: (v) =>
                                setState(() => _lowPowerMode = v),
                            onReducedMotionChanged: (v) =>
                                setState(() => _reducedMotion = v),
                            onPauseDisconnectChanged: (v) async {
                              setState(() => _pauseOnDisconnect = v);
                              if (Platform.isAndroid && !widget.inMemoryStorage) {
                                await _audioChannel.invokeMethod(
                                  'updateMedia3Config',
                                  {'pauseOnHeadphonesDisconnected': v},
                                );
                              }
                            },
                            onSuspendVisualsChanged: (v) =>
                                setState(() => _suspendVisualsInBg = v),
                            onLyricPresetChanged: (p) => _applyTheme(
                              _activeTheme.copyWith(lyricPreset: p),
                            ),
                            onLayoutChanged: (l) => _applyTheme(
                              _activeTheme.copyWith(nowPlayingLayout: l),
                            ),
                            onVisualEffectChanged: (e) => _applyTheme(
                              _activeTheme.copyWith(visualEffect: e),
                            ),
                            onArtworkEffectChanged: (a) => _applyTheme(
                              _activeTheme.copyWith(artworkEffect: a),
                            ),
                            onRefreshDevices: refreshAudioDevices,
                            onConfigureOpenSubsonic: (url, user, pass) {
                              setState(() {
                                _openSubsonicUrl = url.trim();
                                _openSubsonicUser = user.trim();
                                _rebuildDiscovery(pass);
                                _statusMessage = _openSubsonicUrl.isEmpty
                                    ? 'OpenSubsonic disconnected.'
                                    : 'OpenSubsonic connected: $_openSubsonicUrl';
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    if (current != null)
                      _MobileMiniPlayer(
                        track: current,
                        isPlaying: _clock.isPlaying,
                        position: _clock.currentPosition,
                        duration: _clock.duration,
                        onTogglePlayPause: () => unawaited(_togglePlayPause()),
                        onNext: () => unawaited(_nextTrack()),
                        onPrevious: () => unawaited(_previousTrack()),
                        onSeek: (d) => unawaited(_seek(d)),
                        onOpenFullscreen: () => setState(() => _fullscreen = true),
                      ),
                  ],
                ),
                bottomNavigationBar: NavigationBar(
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (i) => setState(() => _tabIndex = i),
                  destinations: const [
                    NavigationDestination(
                      icon: TechnicalIcon(TechnicalIconName.library, size: 20),
                      label: 'Library',
                    ),
                    NavigationDestination(
                      icon: TechnicalIcon(TechnicalIconName.search, size: 20),
                      label: 'Search',
                    ),
                    NavigationDestination(
                      icon: TechnicalIcon(TechnicalIconName.eq, size: 20),
                      label: 'Equalizer',
                    ),
                    NavigationDestination(
                      icon: TechnicalIcon(TechnicalIconName.palette, size: 20),
                      label: 'Themes',
                    ),
                    NavigationDestination(
                      icon: TechnicalIcon(TechnicalIconName.settings, size: 20),
                      label: 'Settings',
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _MobileLibraryTab extends StatelessWidget {
  const _MobileLibraryTab({
    required this.tracks,
    required this.scanning,
    required this.currentTrackId,
    required this.onScan,
    required this.onPlayTrack,
    required this.onToggleLike,
  });

  final List<Track> tracks;
  final bool scanning;
  final String? currentTrackId;
  final VoidCallback onScan;
  final ValueChanged<int> onPlayTrack;
  final ValueChanged<Track> onToggleLike;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Phone Music (${tracks.length})',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              FilledButton.tonal(
                onPressed: scanning ? null : onScan,
                child: Text(scanning ? 'Scanning...' : 'Scan MediaStore'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: tracks.isEmpty
                ? const Center(
                    child: Text(
                      'Tap "Scan MediaStore" to index FLAC, ALAC, WAV, and MP3 files on your phone.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    itemCount: tracks.length,
                    itemBuilder: (context, idx) {
                      final t = tracks[idx];
                      final isCur = t.id == currentTrackId;
                      return ListTile(
                        selected: isCur,
                        leading: const TechnicalIcon(TechnicalIconName.play, size: 18),
                        title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${t.artist} • ${t.format.formattedSummary}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          onPressed: () => onToggleLike(t),
                          icon: TechnicalIcon(
                            TechnicalIconName.heart,
                            size: 18,
                            color: t.isLiked ? theme.colorScheme.secondary : null,
                          ),
                        ),
                        onTap: () => onPlayTrack(idx),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _MobileSearchTab extends StatefulWidget {
  const _MobileSearchTab({
    required this.searching,
    required this.result,
    required this.onSearch,
    required this.onPlayTrack,
  });

  final bool searching;
  final UnifiedSearchResult? result;
  final ValueChanged<String> onSearch;
  final void Function(List<Track> list, int index) onPlayTrack;

  @override
  State<_MobileSearchTab> createState() => _MobileSearchTabState();
}

class _MobileSearchTabState extends State<_MobileSearchTab> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tracks = widget.result?.tracks ?? const <Track>[];
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  onSubmitted: widget.onSearch,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Search Audius, Radio Browser, OpenSubsonic, Local...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed:
                    widget.searching ? null : () => widget.onSearch(_ctrl.text),
                child: const Text('Search'),
              ),
            ],
          ),
          if (widget.searching) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final tag in const [
                  'Hindi',
                  'Punjabi',
                  'Tamil',
                  'Telugu',
                  'Spanish',
                  'Arabic',
                  'Japanese',
                  'Korean',
                  'Lo-Fi',
                  'Ambient',
                  'Classical',
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(tag),
                      onPressed: widget.searching
                          ? null
                          : () {
                              _ctrl.text = tag;
                              widget.onSearch(tag);
                            },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: tracks.isEmpty
                ? const Center(
                    child: Text(
                      'Search global music catalogs & live lossless radio above.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    itemCount: tracks.length,
                    itemBuilder: (context, idx) {
                      final t = tracks[idx];
                      return ListTile(
                        title: Text(t.title),
                        subtitle: Text(
                          '${t.artist} • ${t.providerId} • ${t.format.formattedSummary}',
                        ),
                        onTap: () => widget.onPlayTrack(tracks, idx),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _MobileSettingsTab extends StatefulWidget {
  const _MobileSettingsTab({
    required this.activeTheme,
    required this.matchSystemAppearance,
    required this.lowPowerMode,
    required this.reducedMotion,
    required this.pauseOnDisconnect,
    required this.suspendVisualsInBg,
    required this.audioDevices,
    required this.lyricPreset,
    required this.layout,
    required this.visualEffect,
    required this.artworkEffect,
    required this.openSubsonicUrl,
    required this.openSubsonicUser,
    required this.onSelectBuiltInTheme,
    required this.onMatchSystemChanged,
    required this.onLowPowerChanged,
    required this.onReducedMotionChanged,
    required this.onPauseDisconnectChanged,
    required this.onSuspendVisualsChanged,
    required this.onLyricPresetChanged,
    required this.onLayoutChanged,
    required this.onVisualEffectChanged,
    required this.onArtworkEffectChanged,
    required this.onRefreshDevices,
    required this.onConfigureOpenSubsonic,
  });

  final SoundBloomThemeConfig activeTheme;
  final bool matchSystemAppearance;
  final bool lowPowerMode;
  final bool reducedMotion;
  final bool pauseOnDisconnect;
  final bool suspendVisualsInBg;
  final List<Map<String, dynamic>> audioDevices;
  final LyricStylePreset lyricPreset;
  final NowPlayingLayout layout;
  final MusicReactiveEffect visualEffect;
  final ArtworkEffect artworkEffect;
  final String openSubsonicUrl;
  final String openSubsonicUser;
  final ValueChanged<SoundBloomThemeConfig> onSelectBuiltInTheme;
  final ValueChanged<bool> onMatchSystemChanged;
  final ValueChanged<bool> onLowPowerChanged;
  final ValueChanged<bool> onReducedMotionChanged;
  final ValueChanged<bool> onPauseDisconnectChanged;
  final ValueChanged<bool> onSuspendVisualsChanged;
  final ValueChanged<LyricStylePreset> onLyricPresetChanged;
  final ValueChanged<NowPlayingLayout> onLayoutChanged;
  final ValueChanged<MusicReactiveEffect> onVisualEffectChanged;
  final ValueChanged<ArtworkEffect> onArtworkEffectChanged;
  final VoidCallback onRefreshDevices;
  final void Function(String url, String user, String pass)
      onConfigureOpenSubsonic;

  @override
  State<_MobileSettingsTab> createState() => _MobileSettingsTabState();
}

class _MobileSettingsTabState extends State<_MobileSettingsTab> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _userCtrl;
  final TextEditingController _passCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.openSubsonicUrl);
    _userCtrl = TextEditingController(text: widget.openSubsonicUser);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text('Appearance', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final presetTheme in SoundBloomThemeConfig.builtInThemes)
              ChoiceChip(
                label: Text(presetTheme.name),
                selected: widget.activeTheme.preset == presetTheme.preset &&
                    !widget.matchSystemAppearance,
                onSelected: (_) => widget.onSelectBuiltInTheme(presetTheme),
              ),
          ],
        ),
        SwitchListTile(
          title: const Text('Match System Theme (Light / Dark)'),
          value: widget.matchSystemAppearance,
          onChanged: widget.onMatchSystemChanged,
        ),
        const Divider(height: 24),
        Text('Visual Effects & Lyrics', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        DropdownButtonFormField<NowPlayingLayout>(
          value: widget.layout,
          decoration: const InputDecoration(
            labelText: 'Now Playing Layout',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final l in NowPlayingLayout.values)
              DropdownMenuItem(value: l, child: Text(l.label)),
          ],
          onChanged: (v) {
            if (v != null) widget.onLayoutChanged(v);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<MusicReactiveEffect>(
          value: widget.visualEffect,
          decoration: const InputDecoration(
            labelText: 'Music-Reactive Effect',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final e in MusicReactiveEffect.values)
              DropdownMenuItem(value: e, child: Text(e.label)),
          ],
          onChanged: (v) {
            if (v != null) widget.onVisualEffectChanged(v);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<ArtworkEffect>(
          value: widget.artworkEffect,
          decoration: const InputDecoration(
            labelText: 'Album Artwork Effect',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final a in ArtworkEffect.values)
              DropdownMenuItem(value: a, child: Text(a.label)),
          ],
          onChanged: (v) {
            if (v != null) widget.onArtworkEffectChanged(v);
          },
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<LyricStylePreset>(
          value: widget.lyricPreset,
          decoration: const InputDecoration(
            labelText: 'Lyrics Animation Style',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final p in LyricStylePreset.values)
              DropdownMenuItem(value: p, child: Text(p.label)),
          ],
          onChanged: (v) {
            if (v != null) widget.onLyricPresetChanged(v);
          },
        ),
        SwitchListTile(
          title: const Text('Low-Power Opaque Surfaces'),
          value: widget.lowPowerMode,
          onChanged: widget.onLowPowerChanged,
        ),
        SwitchListTile(
          title: const Text('Reduced Motion'),
          value: widget.reducedMotion,
          onChanged: widget.onReducedMotionChanged,
        ),
        const Divider(height: 24),
        Text('Audio & Background Playback', style: theme.textTheme.titleLarge),
        SwitchListTile(
          title: const Text('Pause on Headphones Disconnect'),
          value: widget.pauseOnDisconnect,
          onChanged: widget.onPauseDisconnectChanged,
        ),
        SwitchListTile(
          title: const Text('Suspend Visual Effects in Background'),
          subtitle: const Text('Pauses shaders while audio playback continues cleanly'),
          value: widget.suspendVisualsInBg,
          onChanged: widget.onSuspendVisualsChanged,
        ),
        ListTile(
          title: const Text('Connected Output Hardware'),
          subtitle: Text(
            widget.audioDevices.isEmpty
                ? 'System audio output active'
                : widget.audioDevices
                    .map((d) => '${d['name']} (${d['transport']})')
                    .join(', '),
          ),
          trailing: IconButton(
            onPressed: widget.onRefreshDevices,
            icon: const Icon(Icons.refresh),
          ),
        ),
        const Divider(height: 24),
        Text('Personal Media Server (OpenSubsonic)', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        TextField(
          controller: _urlCtrl,
          decoration: const InputDecoration(
            isDense: true,
            labelText: 'Server URL (HTTPS)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _userCtrl,
          decoration: const InputDecoration(
            isDense: true,
            labelText: 'Username',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _passCtrl,
          obscureText: true,
          decoration: const InputDecoration(
            isDense: true,
            labelText: 'Password',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: () => widget.onConfigureOpenSubsonic(
            _urlCtrl.text,
            _userCtrl.text,
            _passCtrl.text,
          ),
          child: const Text('Connect OpenSubsonic'),
        ),
      ],
    );
  }
}

class _MobileMiniPlayer extends StatelessWidget {
  const _MobileMiniPlayer({
    required this.track,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.onTogglePlayPause,
    required this.onNext,
    required this.onPrevious,
    required this.onSeek,
    required this.onOpenFullscreen,
  });

  final Track track;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onOpenFullscreen;

  @override
  Widget build(BuildContext context) {
    final maxMs = duration.inMilliseconds > 0 ? duration.inMilliseconds.toDouble() : 1.0;
    final valMs = position.inMilliseconds.toDouble().clamp(0.0, maxMs);
    return LiquidGlassSurface(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onOpenFullscreen,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        '${track.artist} • ${track.format.formattedSummary}',
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                onPressed: onPrevious,
                icon: const TechnicalIcon(TechnicalIconName.prev, size: 18),
              ),
              IconButton(
                onPressed: onTogglePlayPause,
                icon: TechnicalIcon(
                  isPlaying ? TechnicalIconName.pause : TechnicalIconName.play,
                  size: 20,
                ),
              ),
              IconButton(
                onPressed: onNext,
                icon: const TechnicalIcon(TechnicalIconName.next, size: 18),
              ),
            ],
          ),
          Slider(
            value: valMs,
            min: 0.0,
            max: maxMs,
            onChanged: (v) => onSeek(Duration(milliseconds: v.round())),
          ),
        ],
      ),
    );
  }
}
