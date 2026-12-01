import 'dart:async';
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
  SoundBloomThemeConfig _activeTheme = SoundBloomThemeConfig.defaultDark;
  final List<SoundBloomThemeConfig> _savedThemes = [
    SoundBloomThemeConfig.defaultDark,
    SoundBloomThemeConfig.defaultLight,
  ];
  DspChainConfig _dspConfig = BuiltInEqPresets.all.first.config;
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

  LyricStylePreset _lyricPreset = LyricStylePreset.fluid;
  VisualizerStyle _visualizerStyle = VisualizerStyle.spectrumBars;
  FullscreenLayout _layout = FullscreenLayout.artworkAndLyrics;
  ParsedLyrics _currentLyrics = const ParsedLyrics(
    lines: <LyricLine>[],
    precision: LyricSyncPrecision.unsynced,
  );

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
  final LrclibLyricsClient _lyricsLookup = const LrclibLyricsClient();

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
    if (Platform.isAndroid && !widget.inMemoryStorage) {
      final bandGains = config.bands.map((b) => b.enabled ? b.gainDb : 0.0).toList();
      await _audioChannel.invokeMethod('setEqualizer', <String, Object?>{
        'bypass': config.bypass,
        'preampDb': config.preampDb,
        'bandGainsDb': bandGains,
      });
    }
  }

  void _loadSidecarLyricsForCurrentTrack() {
    final track = _queue.currentTrack;
    final candidatePath = (track != null ? _trackFilePaths[track.id] : null) ??
        track?.sourceUri;
    if (candidatePath != null &&
        !candidatePath.startsWith('content://') &&
        !candidatePath.startsWith('http')) {
      final dot = candidatePath.lastIndexOf('.');
      final stem = dot > 0 ? candidatePath.substring(0, dot) : candidatePath;
      for (final ext in const ['.lrc', '.ttml', '.txt']) {
        final f = File('$stem$ext');
        if (f.existsSync()) {
          _currentLyrics = LyricsParser.parseAuto(f.readAsStringSync());
          return;
        }
      }
    }
    _currentLyrics = const ParsedLyrics(
      lines: <LyricLine>[],
      precision: LyricSyncPrecision.unsynced,
    );
    if (!widget.inMemoryStorage &&
        track != null &&
        track.providerId != 'radio_browser') {
      unawaited(_fetchRemoteLyricsForTrack(track));
    }
  }

  Future<void> _fetchRemoteLyricsForTrack(Track track) async {
    final fetched = await _lyricsLookup.fetchLyrics(
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: track.duration,
    );
    if (fetched != null &&
        mounted &&
        _queue.currentTrack?.id == track.id &&
        fetched.lines.isNotEmpty) {
      setState(() => _currentLyrics = fetched);
    }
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
      _activeTheme = res.config;
      _lyricPreset = res.config.lyricPreset;
      _visualizerStyle = res.config.visualizerStyle;
      _workshopStatusMessage = 'Downloaded & applied "${res.config.name}".';
    } catch (e) {
      _workshopStatusMessage =
          'Download failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      if (mounted) setState(() => _workshopBusy = false);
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

  Future<void> _exportSbThemeFile() async {
    final dir = _documentsDir ?? Directory.systemTemp.path;
    final safeName =
        _activeTheme.name.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final file = File('$dir${Platform.pathSeparator}$safeName.sbtheme');
    await SoundBloomWorkshopRepository().exportSbThemeFile(_activeTheme, file.path);
    if (mounted) {
      setState(() => _statusMessage = 'Exported theme to ${file.path}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final suspendVisuals = _suspendVisualsInBg && _appHidden;
    final tokens = _activeTheme.toGlassTokens().copyWith(
          lowPowerOpaqueMode: _lowPowerMode || suspendVisuals,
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
      home: _fullscreen
          ? ImmersiveFullscreenView(
              track: current,
              position: _clock.currentPosition,
              isPlaying: _clock.isPlaying,
              lyrics: _currentLyrics,
              auroraSettings: _activeTheme.toAuroraSettings(),
              lyricPreset: _lyricPreset,
              visualizerStyle: _visualizerStyle,
              layout: _layout,
              analysis: AudioAnalysisFrame.unavailable,
              onTogglePlayPause: () => unawaited(_togglePlayPause()),
              onNext: () => unawaited(_nextTrack()),
              onPrevious: () => unawaited(_previousTrack()),
              onExitFullscreen: () => setState(() => _fullscreen = false),
              onSelectPreset: (p) => setState(() => _lyricPreset = p),
              onSelectLayout: (l) => setState(() => _layout = l),
              onSelectVisualizer: (v) => setState(() => _visualizerStyle = v),
              reducedMotion: _reducedMotion,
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
                      setState(
                        () => _lyricPreset = LyricStylePreset.values[nextIdx],
                      );
                    },
                    icon: const TechnicalIcon(TechnicalIconName.lyrics, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Immersive Fullscreen',
                    onPressed: () => setState(() => _fullscreen = true),
                    icon: const TechnicalIcon(TechnicalIconName.aurora, size: 20),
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
                            onSaveProfile: (p) =>
                                setState(() => _customProfiles.add(p)),
                            sampleRateHz: current?.format.sampleRateHz ?? 48000,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  FilledButton.tonal(
                                    onPressed: _exportSbThemeFile,
                                    child: const Text('Save .sbtheme File'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: ThemeStudioView(
                                  activeTheme: _activeTheme,
                                  savedThemes: _savedThemes,
                                  onApplyTheme: (t) => setState(() {
                                    _activeTheme = t;
                                    _lyricPreset = t.lyricPreset;
                                    _visualizerStyle = t.visualizerStyle;
                                  }),
                                  onSaveTheme: (t) => setState(() {
                                    if (!_savedThemes.any((s) => s.id == t.id)) {
                                      _savedThemes.add(t);
                                    }
                                  }),
                                  onDeleteTheme: (id) => setState(
                                    () => _savedThemes
                                        .removeWhere((s) => s.id == id),
                                  ),
                                  onResetDefaults: () => setState(
                                    () => _activeTheme =
                                        SoundBloomThemeConfig.defaultDark,
                                  ),
                                  workshopListings: _workshopListings,
                                  workshopBusy: _workshopBusy,
                                  workshopAuthEmail: _workshopAuth?.email,
                                  workshopBackendUrl: _workshopBackendUrl,
                                  workshopStatusMessage: _workshopStatusMessage,
                                  onRefreshWorkshop: _refreshWorkshop,
                                  onPublishToWorkshop: _publishTheme,
                                  onDownloadWorkshopTheme: _downloadTheme,
                                  onWorkshopLogin: _workshopLogin,
                                  onWorkshopRegister: _workshopRegister,
                                  onWorkshopLogout: () => setState(() {
                                    _workshopAuth = null;
                                    _workshopStatusMessage = 'Signed out.';
                                  }),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _MobileSettingsTab(
                          darkMode: _activeTheme.brightness == Brightness.dark,
                          lowPowerMode: _lowPowerMode,
                          reducedMotion: _reducedMotion,
                          pauseOnDisconnect: _pauseOnDisconnect,
                          suspendVisualsInBg: _suspendVisualsInBg,
                          audioDevices: _audioDevices,
                          lyricPreset: _lyricPreset,
                          openSubsonicUrl: _openSubsonicUrl,
                          openSubsonicUser: _openSubsonicUser,
                          onToggleDarkMode: (dark) => setState(() {
                            _activeTheme = dark
                                ? SoundBloomThemeConfig.defaultDark
                                : SoundBloomThemeConfig.defaultLight;
                          }),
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
                          onLyricPresetChanged: (p) =>
                              setState(() => _lyricPreset = p),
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
                    label: 'Audio Studio',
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
    required this.darkMode,
    required this.lowPowerMode,
    required this.reducedMotion,
    required this.pauseOnDisconnect,
    required this.suspendVisualsInBg,
    required this.audioDevices,
    required this.lyricPreset,
    required this.openSubsonicUrl,
    required this.openSubsonicUser,
    required this.onToggleDarkMode,
    required this.onLowPowerChanged,
    required this.onReducedMotionChanged,
    required this.onPauseDisconnectChanged,
    required this.onSuspendVisualsChanged,
    required this.onLyricPresetChanged,
    required this.onRefreshDevices,
    required this.onConfigureOpenSubsonic,
  });

  final bool darkMode;
  final bool lowPowerMode;
  final bool reducedMotion;
  final bool pauseOnDisconnect;
  final bool suspendVisualsInBg;
  final List<Map<String, dynamic>> audioDevices;
  final LyricStylePreset lyricPreset;
  final String openSubsonicUrl;
  final String openSubsonicUser;
  final ValueChanged<bool> onToggleDarkMode;
  final ValueChanged<bool> onLowPowerChanged;
  final ValueChanged<bool> onReducedMotionChanged;
  final ValueChanged<bool> onPauseDisconnectChanged;
  final ValueChanged<bool> onSuspendVisualsChanged;
  final ValueChanged<LyricStylePreset> onLyricPresetChanged;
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
        Text('Audio & Background Playback', style: theme.textTheme.titleLarge),
        SwitchListTile(
          title: const Text('Pause on Headphones / Bluetooth / USB DAC Disconnect'),
          value: widget.pauseOnDisconnect,
          onChanged: widget.onPauseDisconnectChanged,
        ),
        SwitchListTile(
          title: const Text('Battery Optimizer: Suspend Visuals in Background'),
          subtitle: const Text('Pauses glass & Aurora shaders while Media3 audio plays'),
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
        Text('Lyrics & Appearance', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        DropdownButtonFormField<LyricStylePreset>(
          value: widget.lyricPreset,
          decoration: const InputDecoration(
            labelText: 'Animated Lyric Style',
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
          title: const Text('Dark Midnight Glass'),
          value: widget.darkMode,
          onChanged: widget.onToggleDarkMode,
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
        Text('OpenSubsonic / Navidrome Server', style: theme.textTheme.titleLarge),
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
