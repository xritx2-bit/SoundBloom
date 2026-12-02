import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:audio_engine/audio_engine.dart';
import 'package:audio_output/audio_output.dart';
import 'package:audio_studio/audio_studio.dart';
import 'package:discovery_engine/discovery_engine.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:immersive_engine/immersive_engine.dart';
import 'package:local_storage/local_storage.dart';
import 'package:music_library/music_library.dart';
import 'package:music_providers/music_providers.dart';
import 'package:path/path.dart' as p;
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';
import 'package:theme_studio/theme_studio.dart';

import 'windows_background_adapter.dart';

enum NavDestination {
  home('Home'),
  discover('Discover'),
  search('Search'),
  library('Library'),
  likedSongs('Liked Songs'),
  playlists('Playlists'),
  downloads('Downloads'),
  history('History'),
  equalizer('Equalizer'),
  themeStudio('Theme Studio'),
  settings('Settings');

  const NavDestination(this.label);
  final String label;
}

enum RightPanelTab {
  nowPlaying('Now Playing'),
  queue('Queue'),
  lyrics('Lyrics');

  const RightPanelTab(this.label);
  final String label;
}

enum PlaybackRepeatMode { off, queue, track }

/// Coordinates desktop UI shell state across audio playback, equalizer DSP,
/// visual effects, lyrics, Theme Studio/Workshop, discovery, and background playback.
class SoundBloomShellController extends ChangeNotifier
    with WidgetsBindingObserver {
  SoundBloomShellController({
    bool inMemoryStorage = false,
    PlatformBackgroundAdapter? backgroundAdapter,
    List<String> initialAudioPaths = const <String>[],
    LrclibLyricsClient? lyricsLookup,
  })  : _inMemoryStorage = inMemoryStorage,
        _lyricsLookup = lyricsLookup ?? LrclibLyricsClient() {
    _database = inMemoryStorage
        ? SoundBloomDatabase.openInMemory()
        : SoundBloomDatabase.openFile(_defaultDatabasePath());
    _clock = AuthoritativePlaybackClock();
    _queueManager = PlaybackQueueManager(clock: _clock, storage: _database);
    _audioEngine = AudioEngineController(
      clock: _clock,
      queueManager: _queueManager,
      storage: _database,
    );
    _background = BackgroundSessionCoordinator(
      clock: _clock,
      queueManager: _queueManager,
      storage: _database,
      adapter: backgroundAdapter ?? WindowsBackgroundAdapter(),
    );
    _scanner = LocalLibraryScanner(
      database: _database,
      artworkCacheDir: inMemoryStorage ? null : _defaultArtworkCacheDir(),
    );
    _discovery = DiscoveryEngine(
      providers: <MusicCatalogProvider>[
        LocalCatalogProvider(_database),
        RadioBrowserProvider(),
        AudiusCatalogProvider(),
        InternetArchiveCatalogProvider(),
        if (_jamendoClientId.isNotEmpty)
          JamendoCatalogProvider(clientId: _jamendoClientId),
      ],
      database: _database,
    );

    _tracks = _database.getAllTracks();
    final byId = {for (final t in _tracks) t.id: t};
    _queueManager.restoreSession(byId);
    _devices = _audioEngine.listOutputDevices();
    _dspConfig = BuiltInEqPresets.consumerPresets.first.config;
    _restorePersistedAppearance();

    try {
      WidgetsBinding.instance.addObserver(this);
      _observerRegistered = true;
    } catch (_) {
      // Safe if controller is instantiated before WidgetsBinding in pure tests.
    }

    unawaited(_background.initialize(
      onRemoteCommand: handleMediaCommand,
      onWindowStateChanged: (_) => notifyListeners(),
      onExitRequested: _prepareCleanExit,
    ));

    if (initialAudioPaths.isNotEmpty) {
      unawaited(_openInitialAudioFile(initialAudioPaths.first));
    }

    if (!inMemoryStorage) {
      unawaited(_autoDiscoverStandardMusicFolders());
      unawaited(loadGlobalTrending());
    }

    _clockSub = _clock.stream.listen((_) {
      if (isVisualRenderingSuspended) {
        // Keep audio + SMTC progress synchronized while skipping FFT and UI repaints.
        unawaited(_background.publishCurrentSession(force: false));
        return;
      }
      if (_clock.isPlaying && _audioEngine.isNativeLibraryLoaded) {
        final tap = _audioEngine.readPcmAnalysisTap(frames: 512);
        if (tap.isNotEmpty) {
          _analysisFrame = _analyzer.analyzeStereoTap(
            tap,
            sampleRateHz: currentTrack?.format.sampleRateHz ?? 48000,
          );
        }
      }
      unawaited(_background.publishCurrentSession(force: false));
      notifyListeners();
    });
    _queueSub = _queueManager.changes.listen((_) {
      _loadSidecarLyricsForCurrentTrack();
      unawaited(_background.publishCurrentSession(force: true));
      notifyListeners();
    });
  }

  static const String _jamendoClientId =
      String.fromEnvironment('JAMENDO_CLIENT_ID');
  static const MethodChannel _bgChannel =
      MethodChannel('soundbloom/background');
  final bool _inMemoryStorage;
  final LrclibLyricsClient _lyricsLookup;

  late final SoundBloomDatabase _database;
  late final AuthoritativePlaybackClock _clock;
  late final PlaybackQueueManager _queueManager;
  late final AudioEngineController _audioEngine;
  late final BackgroundSessionCoordinator _background;
  late final LocalLibraryScanner _scanner;
  late DiscoveryEngine _discovery;
  final AudioAnalyzer _analyzer = AudioAnalyzer(fftSize: 512);
  StreamSubscription<PlaybackClockSnapshot>? _clockSub;
  StreamSubscription<void>? _queueSub;
  final List<StreamSubscription<FileSystemEvent>> _folderWatchers =
      <StreamSubscription<FileSystemEvent>>[];
  Timer? _rescanDebounce;
  bool _observerRegistered = false;
  bool _appLifecycleHidden = false;
  bool _disposed = false;

  NavDestination _destination = NavDestination.home;
  bool _sidebarCollapsed = false;
  bool _rightPanelVisible = true;
  double _rightPanelWidth = 340;
  RightPanelTab _rightTab = RightPanelTab.nowPlaying;
  bool _isFullscreen = false;

  Brightness _brightness = Brightness.light;
  bool _matchSystemAppearance = false;
  bool _lowPowerMode = false;
  bool _reducedMotion = false;
  bool _highContrast = false;
  double _textScale = 1.0;
  int _targetFps = 60;

  String _searchQuery = '';
  bool _isScanning = false;
  bool _isSearchingRemote = false;
  String? _statusMessage;
  List<Track> _tracks = const <Track>[];
  List<AudioOutputDevice> _devices = const <AudioOutputDevice>[];
  UnifiedSearchResult? _remoteSearchResult;

  DspChainConfig _dspConfig = const DspChainConfig();
  final List<EqProfile> _customEqProfiles = <EqProfile>[];

  ParsedLyrics _currentLyrics = const ParsedLyrics(
    lines: <LyricLine>[],
    precision: LyricSyncPrecision.unsynced,
  );
  String _currentLyricsRaw = '';
  bool _currentLyricsIsManual = false;
  Duration _lyricManualOffset = Duration.zero;
  bool _lyricsLoading = false;
  int _lyricsRequestSeq = 0;
  LyricStylePreset _lyricPreset = LyricStylePreset.wordFlow;
  NowPlayingLayout _nowPlayingLayout = NowPlayingLayout.immersiveArtwork;
  MusicReactiveEffect _visualEffect = MusicReactiveEffect.liquidMotion;
  ArtworkEffect _artworkEffect = ArtworkEffect.artworkDiffusion;
  AudioAnalysisFrame _analysisFrame = AudioAnalysisFrame.unavailable;

  SoundBloomThemeConfig _activeTheme = SoundBloomThemeConfig.softLight;
  SoundBloomThemeConfig? _themeDraft;
  final List<SoundBloomThemeConfig> _savedThemes = List<SoundBloomThemeConfig>.from(
    SoundBloomThemeConfig.builtInThemes,
  );
  Set<String> _favoriteThemeIds = <String>{};
  Set<String> _followedCreatorIds = <String>{};
  List<WorkshopThemeListing> _workshopListings = const <WorkshopThemeListing>[];
  bool _workshopBusy = false;
  SoundBloomAuthSession? _workshopAuth;
  String _workshopBackendUrl = 'http://127.0.0.1:8000';
  String? _workshopStatusMessage;
  String _openSubsonicUrl = '';
  String _openSubsonicUser = '';
  List<Track> _trendingTracks = const <Track>[];
  bool _isLoadingTrending = false;
  String _trendingTag = 'Global';

  static String _defaultDatabasePath() {
    final appData =
        Platform.environment['LOCALAPPDATA'] ?? Directory.current.path;
    final dir = Directory(p.join(appData, 'SoundBloom'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return p.join(dir.path, 'soundbloom.db');
  }

  static String _defaultArtworkCacheDir() {
    final appData =
        Platform.environment['LOCALAPPDATA'] ?? Directory.current.path;
    return p.join(appData, 'SoundBloom', 'artwork_cache');
  }

  NavDestination get destination => _destination;
  bool get sidebarCollapsed => _sidebarCollapsed;
  bool get rightPanelVisible => _rightPanelVisible;
  double get rightPanelWidth => _rightPanelWidth;
  RightPanelTab get rightTab => _rightTab;
  bool get isFullscreen => _isFullscreen;

  Brightness get brightness => _brightness;
  bool get lowPowerMode => _lowPowerMode;
  bool get effectiveLowPowerMode =>
      _lowPowerMode || _highContrast || isVisualRenderingSuspended;
  bool get reducedMotion => _reducedMotion;
  bool get highContrast => _highContrast;
  double get textScale => _textScale;
  int get targetFps => _targetFps;

  BackgroundPlaybackConfig get backgroundConfig => _background.config;
  BackgroundWindowState get backgroundWindowState => _background.windowState;
  bool get isVisualRenderingSuspended =>
      _background.isVisualRenderingSuspended ||
      (_background.config.suspendVisualsWhenHidden && _appLifecycleHidden);

  String get searchQuery => _searchQuery;
  bool get isScanning => _isScanning;
  bool get isSearchingRemote => _isSearchingRemote;
  String? get statusMessage => _statusMessage ?? _audioEngine.lastError;
  List<Track> get tracks => _tracks;
  List<Track> get likedTracks =>
      _tracks.where((t) => t.isLiked).toList(growable: false);
  List<StoredPlaylist> get playlists => _database.getPlaylists();
  List<ListeningHistoryEntry> get historyEntries =>
      _database.getRecentHistory(limit: 50);
  List<String> get watchedFolders => _database.getWatchedFolders();
  List<AudioOutputDevice> get outputDevices => _devices;
  bool get isNativeAudioLoaded => _audioEngine.isNativeLibraryLoaded;

  Track? get currentTrack => _queueManager.currentTrack;
  List<Track> get queue => _queueManager.queue;
  int get queueIndex => _queueManager.currentIndex;
  Duration get position => _clock.currentPosition;
  Duration get duration => _clock.duration;
  double get progress => _clock.snapshot.progress;
  bool get isPlaying => _clock.isPlaying;
  bool get shuffle => _queueManager.shuffle;
  PlaybackRepeatMode get repeat => switch (_queueManager.repeatMode) {
        QueueRepeatMode.off => PlaybackRepeatMode.off,
        QueueRepeatMode.queue => PlaybackRepeatMode.queue,
        QueueRepeatMode.track => PlaybackRepeatMode.track,
      };
  double get volume => _queueManager.volume;
  bool get muted => _queueManager.volume <= 0.001;
  bool get exclusiveRequested => _audioEngine.exclusiveRequested;
  bool get bitPerfectRequested => _audioEngine.bitPerfectRequested;
  String? get selectedDeviceId => _audioEngine.selectedDeviceId;
  SignalPath? get currentSignalPath => _audioEngine.readCurrentSignalPath();

  DspChainConfig get dspConfig => _dspConfig;
  List<EqProfile> get customEqProfiles => List.unmodifiable(_customEqProfiles);
  ParsedLyrics get currentLyrics => _currentLyrics;
  String get currentLyricsRaw => _currentLyricsRaw;
  bool get currentLyricsIsManual => _currentLyricsIsManual;
  Duration get lyricManualOffset => _lyricManualOffset;
  bool get lyricsLoading => _lyricsLoading;
  LyricStylePreset get lyricPreset => _lyricPreset;
  NowPlayingLayout get nowPlayingLayout => _nowPlayingLayout;
  MusicReactiveEffect get visualEffect => _visualEffect;
  ArtworkEffect get artworkEffect => _artworkEffect;
  bool get matchSystemAppearance => _matchSystemAppearance;
  AudioAnalysisFrame get analysisFrame => _analysisFrame;
  SoundBloomThemeConfig get activeTheme => _activeTheme;
  SoundBloomThemeConfig? get themeDraft => _themeDraft;
  List<SoundBloomThemeConfig> get savedThemes => List.unmodifiable(_savedThemes);
  Set<String> get favoriteThemeIds => Set.unmodifiable(_favoriteThemeIds);
  Set<String> get followedCreatorIds => Set.unmodifiable(_followedCreatorIds);
  List<DiscoveryMix> get mixes => _discovery.buildLibraryMixes();
  UnifiedSearchResult? get remoteSearchResult => _remoteSearchResult;
  List<WorkshopThemeListing> get workshopListings => _workshopListings;
  bool get workshopBusy => _workshopBusy;
  String? get workshopAuthEmail => _workshopAuth?.email;
  String get workshopBackendUrl => _workshopBackendUrl;
  String? get workshopStatusMessage => _workshopStatusMessage;
  String get openSubsonicUrl => _openSubsonicUrl;
  String get openSubsonicUser => _openSubsonicUser;
  List<Track> get trendingTracks => _trendingTracks;
  bool get isLoadingTrending => _isLoadingTrending;
  String get trendingTag => _trendingTag;
  List<Track> get offlineTracks => _tracks
      .where((t) =>
          t.providerId == 'offline' ||
          (t.sourceUri?.contains('offline_downloads') ?? false))
      .toList(growable: false);

  List<Track> get filteredTracks {
    if (_searchQuery.trim().isEmpty) return _tracks;
    return DiscoveryEngine.fuzzyMatchTracks(_tracks, _searchQuery);
  }

  void selectDestination(NavDestination value) {
    if (_destination == value) return;
    _destination = value;
    notifyListeners();
  }

  void toggleSidebar() {
    _sidebarCollapsed = !_sidebarCollapsed;
    notifyListeners();
  }

  void toggleRightPanel([RightPanelTab? tab]) {
    if (tab != null) {
      if (_rightPanelVisible && _rightTab == tab) {
        _rightPanelVisible = false;
      } else {
        _rightPanelVisible = true;
        _rightTab = tab;
      }
    } else {
      _rightPanelVisible = !_rightPanelVisible;
    }
    notifyListeners();
  }

  void selectRightTab(RightPanelTab tab) {
    _rightTab = tab;
    _rightPanelVisible = true;
    notifyListeners();
  }

  void resizeRightPanel(double deltaDx) {
    _rightPanelWidth = (_rightPanelWidth - deltaDx).clamp(260.0, 460.0);
    notifyListeners();
  }

  void toggleFullscreen() {
    _isFullscreen = !_isFullscreen;
    notifyListeners();
  }

  void exitFullscreen() {
    if (!_isFullscreen) return;
    _isFullscreen = false;
    notifyListeners();
  }

  void toggleBrightness() {
    _matchSystemAppearance = false;
    final next = _brightness == Brightness.dark
        ? SoundBloomThemeConfig.softLight
        : SoundBloomThemeConfig.midnightMinimal;
    applyTheme(next);
  }

  void setMatchSystemAppearance(bool match, {Brightness? systemBrightness}) {
    _matchSystemAppearance = match;
    if (match && systemBrightness != null) {
      syncSystemBrightness(systemBrightness);
      return;
    }
    _persistAppearance();
    notifyListeners();
  }

  void syncSystemBrightness(Brightness systemBrightness) {
    if (!_matchSystemAppearance) return;
    if (systemBrightness == Brightness.dark &&
        _activeTheme.brightness != Brightness.dark) {
      applyTheme(SoundBloomThemeConfig.midnightMinimal);
    } else if (systemBrightness == Brightness.light &&
        _activeTheme.brightness != Brightness.light) {
      applyTheme(SoundBloomThemeConfig.softLight);
    }
  }

  void setLowPowerMode(bool value) {
    _lowPowerMode = value;
    notifyListeners();
  }

  void setReducedMotion(bool value) {
    _reducedMotion = value;
    notifyListeners();
  }

  void setHighContrast(bool value) {
    _highContrast = value;
    if (value) _lowPowerMode = true;
    notifyListeners();
  }

  void setTextScale(double value) {
    _textScale = value.clamp(0.85, 1.35);
    notifyListeners();
  }

  void setTargetFps(int fps) {
    _targetFps = fps;
    if (fps <= 30) {
      _lowPowerMode = true;
    }
    notifyListeners();
  }

  Future<void> scanFolder(String folderPath) async {
    final trimmed = folderPath.trim();
    if (trimmed.isEmpty) return;
    _isScanning = true;
    _statusMessage = 'Scanning $trimmed...';
    notifyListeners();
    try {
      final result = await _scanner.scanFolders([trimmed]);
      _tracks = _database.getAllTracks();
      _statusMessage =
          'Imported ${result.scannedFiles} audio files (${result.removedMissingCount} missing removed).';
    } finally {
      _isScanning = false;
      notifyListeners();
    }
  }

  Future<void> playFromList(List<Track> list, int index) async {
    _queueManager.setQueue(list, startIndex: index, playImmediately: true);
    final track = _queueManager.currentTrack;
    if (track != null) {
      await _audioEngine.playTrack(track);
      _loadSidecarLyricsForCurrentTrack();
    }
    notifyListeners();
  }

  Future<void> togglePlayPause() async {
    final track = _queueManager.currentTrack;
    if (track == null) return;
    if (_clock.isPlaying) {
      _audioEngine.pause();
    } else {
      if (_audioEngine.isNativeLibraryLoaded) {
        _audioEngine.resume();
      } else {
        await _audioEngine.playTrack(track);
      }
    }
    unawaited(_background.publishCurrentSession(force: true));
    notifyListeners();
  }

  Future<void> nextTrack() async {
    final next = _queueManager.next();
    if (next != null) {
      await _audioEngine.playTrack(next);
    }
    notifyListeners();
  }

  Future<void> previousTrack() async {
    final prev = _queueManager.previous();
    if (prev != null) {
      await _audioEngine.playTrack(prev);
    }
    notifyListeners();
  }

  void seek(Duration target) {
    _audioEngine.seek(target);
    unawaited(_background.publishCurrentSession(force: true));
    notifyListeners();
  }

  void toggleShuffle() {
    _queueManager.toggleShuffle();
    notifyListeners();
  }

  void cycleRepeat() {
    _queueManager.cycleRepeat();
    notifyListeners();
  }

  void setVolume(double value) {
    _audioEngine.setVolume(value);
    notifyListeners();
  }

  void adjustVolume(double delta) {
    setVolume(_queueManager.volume + delta);
  }

  double _preMuteVolume = 0.75;
  void toggleMute() {
    if (_queueManager.volume > 0.001) {
      _preMuteVolume = _queueManager.volume;
      setVolume(0.0);
    } else {
      setVolume(_preMuteVolume);
    }
  }

  void toggleLike(Track track) {
    _database.setTrackLiked(track.id, !track.isLiked);
    _tracks = _database.getAllTracks();
    notifyListeners();
  }

  void addToQueue(Track track) {
    _queueManager.addToQueue(track);
    notifyListeners();
  }

  void playNext(Track track) {
    _queueManager.playNext(track);
    notifyListeners();
  }

  void createPlaylist(String name, List<String> trackIds) {
    if (name.trim().isEmpty) return;
    final id = 'pl-${DateTime.now().millisecondsSinceEpoch}';
    _database.createPlaylist(id, name.trim());
    if (trackIds.isNotEmpty) {
      _database.setPlaylistTracks(id, trackIds);
    }
    notifyListeners();
  }

  void refreshOutputDevices() {
    _devices = _audioEngine.listOutputDevices();
    notifyListeners();
  }

  void selectOutputDevice(String? deviceId) {
    _audioEngine.selectOutputDevice(deviceId);
    _dspConfig = _audioEngine.dspConfig;
    notifyListeners();
  }

  void setOutputMode({required bool exclusive, required bool bitPerfect}) {
    _audioEngine.setOutputMode(exclusive: exclusive, bitPerfect: bitPerfect);
    notifyListeners();
  }

  void updateDspConfig(DspChainConfig config) {
    _dspConfig = config;
    _audioEngine.updateDspConfig(config);
    if (!_inMemoryStorage) {
      try {
        _database.setSetting('dsp_config_json', jsonEncode(config.toJson()));
      } catch (_) {}
    }
    notifyListeners();
  }

  void saveCustomEqProfile(EqProfile profile) {
    _customEqProfiles.removeWhere((p) => p.id == profile.id);
    _customEqProfiles.add(profile);
    if (!_inMemoryStorage) {
      try {
        final serialized = _customEqProfiles
            .map((p) => <String, Object?>{
                  'id': p.id,
                  'name': p.name,
                  'deviceType': p.deviceType,
                  'config': p.config.toJson(),
                })
            .toList(growable: false);
        _database.setSetting('custom_eq_profiles_json', jsonEncode(serialized));
      } catch (_) {}
    }
    notifyListeners();
  }

  void _restorePersistedAppearance() {
    _favoriteThemeIds = _database.getFavoriteWorkshopThemeIds();
    _followedCreatorIds = _database.getFollowedCreatorIds();
    _matchSystemAppearance =
        _database.getSetting('match_system_appearance') == 'true';

    final dspRaw = _database.getSetting('dsp_config_json');
    if (dspRaw != null && dspRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(dspRaw) as Map<String, dynamic>;
        final restoredDsp = DspChainConfig.fromJson(decoded);
        _dspConfig = restoredDsp;
        _audioEngine.updateDspConfig(restoredDsp);
      } catch (_) {}
    }

    final customEqRaw = _database.getSetting('custom_eq_profiles_json');
    if (customEqRaw != null && customEqRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(customEqRaw) as List<dynamic>;
        for (final item in decoded.whereType<Map<String, dynamic>>()) {
          final id = '${item['id'] ?? ''}';
          final name = '${item['name'] ?? ''}';
          final cfgMap = item['config'] as Map<String, dynamic>?;
          if (id.isEmpty || name.isEmpty || cfgMap == null) continue;
          _customEqProfiles.add(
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

    final customThemesRaw = _database.getSetting('saved_custom_themes');
    if (customThemesRaw != null && customThemesRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(customThemesRaw) as List<Object?>;
        for (final entry in decoded) {
          final parsed = SoundBloomThemeConfig.parseOrDefault(
            jsonEncode(entry),
          );
          _savedThemes.removeWhere((t) => t.id == parsed.id);
          _savedThemes.add(parsed);
        }
      } catch (_) {}
    }

    final activeThemeRaw = _database.getSetting('active_theme_json');
    if (activeThemeRaw != null && activeThemeRaw.trim().isNotEmpty) {
      final restored = SoundBloomThemeConfig.parseOrDefault(activeThemeRaw);
      _activeTheme = restored;
      _brightness = restored.brightness;
      _lyricPreset = restored.lyricPreset;
      _nowPlayingLayout = restored.nowPlayingLayout;
      _visualEffect = restored.visualEffect;
      _artworkEffect = restored.artworkEffect;
    }

    final draftRaw = _database.getSetting('theme_draft_json');
    if (draftRaw != null && draftRaw.trim().isNotEmpty) {
      _themeDraft = SoundBloomThemeConfig.parseOrDefault(draftRaw);
    }
  }

  void _persistAppearance() {
    if (_inMemoryStorage) return;
    try {
      _database.setSetting(
        'match_system_appearance',
        _matchSystemAppearance ? 'true' : 'false',
      );
      _database.setSetting('active_theme_json', _activeTheme.exportSbThemeJson());
      final customOnly = _savedThemes
          .where((t) =>
              !SoundBloomThemeConfig.builtInThemes.any((b) => b.id == t.id))
          .map((t) => t.toJson())
          .toList(growable: false);
      _database.setSetting('saved_custom_themes', jsonEncode(customOnly));
    } catch (_) {}
  }

  void selectLyricPreset(LyricStylePreset preset) {
    _lyricPreset = preset;
    _activeTheme = _activeTheme.copyWith(lyricPreset: preset);
    _persistAppearance();
    notifyListeners();
  }

  void selectNowPlayingLayout(NowPlayingLayout layout) {
    _nowPlayingLayout = layout;
    _activeTheme = _activeTheme.copyWith(nowPlayingLayout: layout);
    _persistAppearance();
    notifyListeners();
  }

  void selectVisualEffect(MusicReactiveEffect effect) {
    _visualEffect = effect;
    _activeTheme = _activeTheme.copyWith(visualEffect: effect);
    _persistAppearance();
    notifyListeners();
  }

  void selectArtworkEffect(ArtworkEffect effect) {
    _artworkEffect = effect;
    _activeTheme = _activeTheme.copyWith(artworkEffect: effect);
    _persistAppearance();
    notifyListeners();
  }

  void applyTheme(SoundBloomThemeConfig theme) {
    _activeTheme = theme;
    _brightness = theme.brightness;
    _lyricPreset = theme.lyricPreset;
    _nowPlayingLayout = theme.nowPlayingLayout;
    _visualEffect = theme.visualEffect;
    _artworkEffect = theme.artworkEffect;
    _persistAppearance();
    notifyListeners();
  }

  void saveThemeDraft(SoundBloomThemeConfig? draft) {
    _themeDraft = draft;
    if (!_inMemoryStorage) {
      _database.setSetting(
        'theme_draft_json',
        draft == null ? '' : draft.exportSbThemeJson(),
      );
    }
    notifyListeners();
  }

  void saveTheme(SoundBloomThemeConfig theme) {
    _savedThemes.removeWhere((t) => t.id == theme.id);
    _savedThemes.add(theme);
    _persistAppearance();
    notifyListeners();
  }

  void deleteTheme(String id) {
    if (SoundBloomThemeConfig.builtInThemes.any((b) => b.id == id)) return;
    _savedThemes.removeWhere((t) => t.id == id);
    if (_activeTheme.id == id) {
      applyTheme(SoundBloomThemeConfig.softLight);
      return;
    }
    _persistAppearance();
    notifyListeners();
  }

  void resetDefaultTheme() {
    applyTheme(SoundBloomThemeConfig.softLight);
  }

  void updateSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  Future<void> runGlobalSearch(String query) async {
    _searchQuery = query;
    if (query.trim().isEmpty) return;
    _isSearchingRemote = true;
    notifyListeners();
    try {
      _remoteSearchResult = await _discovery.searchAll(query);
    } finally {
      _isSearchingRemote = false;
      notifyListeners();
    }
  }

  static bool isTrackLocal(Track? track) {
    if (track == null) return false;
    return track.providerId == 'local' || track.providerId == 'offline';
  }

  void _setParsedLyrics(
    String rawText, {
    required bool isManual,
    Duration offset = Duration.zero,
  }) {
    _currentLyricsRaw = rawText;
    _currentLyricsIsManual = isManual;
    _lyricManualOffset = offset;
    _currentLyrics = rawText.trim().isEmpty
        ? const ParsedLyrics(
            lines: <LyricLine>[],
            precision: LyricSyncPrecision.unsynced,
          )
        : LyricsParser.parseAuto(rawText);
  }

  void _loadSidecarLyricsForCurrentTrack() {
    final seq = ++_lyricsRequestSeq;
    _lyricsLoading = false;
    _lyricManualOffset = Duration.zero;
    _currentLyricsIsManual = false;
    _currentLyricsRaw = '';

    final track = currentTrack;
    if (track == null) {
      _setParsedLyrics('', isManual: false);
      return;
    }

    // 1) Manually imported or edited lyrics take highest priority.
    final stored = _database.getTrackLyrics(track.id);
    if (stored != null && stored.isManual && stored.rawText.trim().isNotEmpty) {
      _setParsedLyrics(
        stored.rawText,
        isManual: true,
        offset: Duration(milliseconds: stored.timingOffsetMs),
      );
      return;
    }

    _setParsedLyrics('', isManual: false);
    unawaited(_loadAsyncLyricsForTrack(track, seq, cachedFallback: stored));
  }

  Future<void> _loadAsyncLyricsForTrack(
    Track track,
    int seq, {
    StoredTrackLyrics? cachedFallback,
  }) async {
    final uri = track.sourceUri;

    // 2) Embedded audio metadata tags (ID3v2 USLT / Vorbis LYRICS / MP4 ©lyr).
    if (uri != null && isTrackLocal(track) && File(uri).existsSync()) {
      try {
        final parsedMeta = await AudioMetadataParser.parseFile(uri);
        final embedded = parsedMeta?.embeddedLyrics;
        if (seq != _lyricsRequestSeq ||
            _disposed ||
            currentTrack?.id != track.id) {
          return;
        }
        if (embedded != null && embedded.trim().isNotEmpty) {
          _setParsedLyrics(embedded, isManual: false);
          notifyListeners();
          return;
        }
      } catch (_) {}
    }

    if (seq != _lyricsRequestSeq || _disposed || currentTrack?.id != track.id) {
      return;
    }

    // 3) Local sidecar .lrc / .ttml / .txt next to local audio file.
    if (uri != null &&
        uri.isNotEmpty &&
        isTrackLocal(track) &&
        !uri.startsWith('http')) {
      final stem = p.withoutExtension(uri);
      for (final ext in const ['.lrc', '.ttml', '.txt']) {
        final f = File('$stem$ext');
        if (f.existsSync()) {
          try {
            if (await f.length() > 512 * 1024) continue;
            final content = await f.readAsString();
            if (seq != _lyricsRequestSeq ||
                _disposed ||
                currentTrack?.id != track.id) {
              return;
            }
            if (content.trim().isNotEmpty) {
              _setParsedLyrics(content, isManual: false);
              notifyListeners();
              return;
            }
          } catch (_) {}
        }
      }
    }

    if (seq != _lyricsRequestSeq || _disposed || currentTrack?.id != track.id) {
      return;
    }

    // 4) Valid cached non-manual lyrics in SQLite.
    if (cachedFallback != null && cachedFallback.rawText.trim().isNotEmpty) {
      _setParsedLyrics(
        cachedFallback.rawText,
        isManual: false,
        offset: Duration(milliseconds: cachedFallback.timingOffsetMs),
      );
      notifyListeners();
      return;
    }

    // 5) Automatic online lookup (skip live radio and test-only custom URLs if desired).
    if (track.providerId != 'radio_browser' &&
        (!_inMemoryStorage ||
            _lyricsLookup.baseUrl != 'https://lrclib.net')) {
      final found = await _fetchRemoteLyricsForTrack(track, seq);
      if (found &&
          !_disposed &&
          seq == _lyricsRequestSeq &&
          currentTrack?.id == track.id &&
          _currentLyrics.lines.isNotEmpty &&
          _database.getTrackLyrics(track.id)?.isManual != true) {
        _database.saveTrackLyrics(
          trackId: track.id,
          rawText: _currentLyricsRaw,
          timingOffsetMs: _lyricManualOffset.inMilliseconds,
          isManual: false,
          sourceLabel: 'LRCLIB',
        );
      }
    }
  }

  Future<bool> _fetchRemoteLyricsForTrack(
    Track track,
    int seq, {
    bool forceRefresh = false,
  }) async {
    _lyricsLoading = true;
    notifyListeners();
    try {
      final fetched = await _lyricsLookup.fetchLyrics(
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: track.duration,
        forceRefresh: forceRefresh,
        isCancelled: () => _disposed || seq != _lyricsRequestSeq,
      );
      if (seq != _lyricsRequestSeq || _disposed || currentTrack?.id != track.id) {
        return false;
      }
      if (fetched != null && fetched.lines.isNotEmpty) {
        _currentLyrics = fetched;
        _currentLyricsRaw = _reconstructRawLyrics(fetched);
        _currentLyricsIsManual = false;
        return true;
      }
      return false;
    } finally {
      if (seq == _lyricsRequestSeq && !_disposed) {
        _lyricsLoading = false;
        notifyListeners();
      }
    }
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

  Future<void> retryOnlineLyricsLookup() async {
    final track = currentTrack;
    if (track == null || track.providerId == 'radio_browser') return;
    if (_database.getTrackLyrics(track.id)?.isManual == true) return;
    final seq = ++_lyricsRequestSeq;
    final found =
        await _fetchRemoteLyricsForTrack(track, seq, forceRefresh: true);
    if (found &&
        !_disposed &&
        seq == _lyricsRequestSeq &&
        currentTrack?.id == track.id &&
        _currentLyrics.lines.isNotEmpty &&
        _database.getTrackLyrics(track.id)?.isManual != true) {
      _database.saveTrackLyrics(
        trackId: track.id,
        rawText: _currentLyricsRaw,
        timingOffsetMs: _lyricManualOffset.inMilliseconds,
        isManual: false,
        sourceLabel: 'LRCLIB',
      );
    }
  }

  Future<bool> findLyricsOnlineForCurrentTrack() async {
    final track = currentTrack;
    if (track == null || track.providerId == 'radio_browser') return false;
    if (_database.getTrackLyrics(track.id)?.isManual == true) return false;
    final seq = ++_lyricsRequestSeq;
    final found =
        await _fetchRemoteLyricsForTrack(track, seq, forceRefresh: true);
    if (_disposed || seq != _lyricsRequestSeq || currentTrack?.id != track.id) {
      return false;
    }
    if (found && _currentLyrics.lines.isNotEmpty) {
      _database.saveTrackLyrics(
        trackId: track.id,
        rawText: _currentLyricsRaw,
        timingOffsetMs: _lyricManualOffset.inMilliseconds,
        isManual: false,
        sourceLabel: 'LRCLIB',
      );
      return true;
    }
    return false;
  }

  void saveManualLyrics(String rawText, {String? expectedTrackId}) {
    final track = currentTrack;
    if (track == null) return;
    if (expectedTrackId != null && track.id != expectedTrackId) return;
    final clean = rawText.replaceAll('\u0000', '').trim();
    if (clean.isEmpty) {
      removeCurrentTrackLyrics();
      return;
    }
    ++_lyricsRequestSeq;
    _lyricsLoading = false;
    _database.saveTrackLyrics(
      trackId: track.id,
      rawText: clean,
      timingOffsetMs: _lyricManualOffset.inMilliseconds,
      isManual: true,
      sourceLabel: 'manual',
    );
    _setParsedLyrics(clean, isManual: true, offset: _lyricManualOffset);
    notifyListeners();
  }

  void setLyricTimingOffset(Duration offset, {String? expectedTrackId}) {
    final track = currentTrack;
    if (expectedTrackId != null && track?.id != expectedTrackId) return;
    final clampedMs = offset.inMilliseconds.clamp(-30000, 30000);
    _lyricManualOffset = Duration(milliseconds: clampedMs);
    if (track != null) {
      _database.updateTrackLyricsOffset(track.id, clampedMs);
    }
    notifyListeners();
  }

  void removeCurrentTrackLyrics() {
    final track = currentTrack;
    if (track != null) {
      _database.deleteTrackLyrics(track.id);
    }
    _loadSidecarLyricsForCurrentTrack();
    notifyListeners();
  }

  Future<String?> pickAndImportLyricsFile({bool applyToCurrent = true}) async {
    final trackId = currentTrack?.id;
    try {
      final path = await _bgChannel.invokeMethod<String>(
        'pickOpenFile',
        <String, Object?>{'mode': 'lyrics'},
      );
      if (path == null || path.trim().isEmpty || _disposed) return null;
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.length > 512 * 1024) {
        _statusMessage = 'Lyrics file exceeds 512 KB limit.';
        notifyListeners();
        return null;
      }
      final raw = utf8.decode(bytes, allowMalformed: false);
      if (applyToCurrent &&
          !_disposed &&
          raw.trim().isNotEmpty &&
          trackId != null &&
          currentTrack?.id == trackId) {
        saveManualLyrics(raw, expectedTrackId: trackId);
      }
      return raw;
    } catch (e) {
      if (!_disposed) {
        _statusMessage =
            'Unable to import lyrics file: ${PrivacySafeLogger.redact(e.toString())}';
        notifyListeners();
      }
      return null;
    }
  }

  Future<String?> pickAndImportThemeFile() async {
    try {
      final path = await _bgChannel.invokeMethod<String>(
        'pickOpenFile',
        <String, Object?>{'mode': 'theme'},
      );
      if (path == null || path.trim().isEmpty) return null;
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.length > 512 * 1024) {
        _workshopStatusMessage = 'Theme file exceeds 512 KB limit.';
        notifyListeners();
        return null;
      }
      return utf8.decode(bytes, allowMalformed: false);
    } catch (e) {
      _workshopStatusMessage =
          'Unable to read theme file: ${PrivacySafeLogger.redact(e.toString())}';
      notifyListeners();
      return null;
    }
  }

  Future<void> exportThemeToFile(SoundBloomThemeConfig theme) async {
    try {
      final safeName = theme.name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9_\-]'), '_');
      final path = await _bgChannel.invokeMethod<String>(
        'pickSaveFile',
        <String, Object?>{
          'suggestedName': '${safeName.isEmpty ? 'theme' : safeName}.sbtheme',
        },
      );
      if (path == null || path.trim().isEmpty) return;
      final outFile = File(path.endsWith('.sbtheme') ? path : '$path.sbtheme');
      await outFile.writeAsString(theme.exportSbThemeJson());
      _workshopStatusMessage = 'Exported "${theme.name}" to ${outFile.path}.';
    } catch (e) {
      _workshopStatusMessage =
          'Export failed: ${PrivacySafeLogger.redact(e.toString())}';
    }
    notifyListeners();
  }

  Future<void> setMinimizeToTray(bool value) async {
    await _background.updateConfig(
      _background.config.copyWith(minimizeToTray: value),
    );
    notifyListeners();
  }

  Future<void> setCloseToTray(bool value) async {
    await _background.updateConfig(
      _background.config.copyWith(closeToTray: value),
    );
    notifyListeners();
  }

  Future<void> setSuspendVisualsWhenHidden(bool value) async {
    await _background.updateConfig(
      _background.config.copyWith(suspendVisualsWhenHidden: value),
    );
    notifyListeners();
  }

  Future<void> setPauseOnHeadphonesDisconnected(bool value) async {
    await _background.updateConfig(
      _background.config.copyWith(pauseOnHeadphonesDisconnected: value),
    );
    notifyListeners();
  }

  Future<void> hideToTray() => _background.hideToTray();
  Future<void> showMainWindow() => _background.showMainWindow();
  Future<void> quitApplication() => _background.requestCleanQuit();

  /// Updates simulated or native window visibility state cleanly.
  void updateBackgroundWindowState(BackgroundWindowState state) {
    _background.updateWindowState(state);
    if (!state.isBackgrounded) {
      unawaited(_background.publishCurrentSession(force: true));
    }
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hidden = state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached;
    if (_appLifecycleHidden != hidden) {
      _appLifecycleHidden = hidden;
      if (hidden) {
        _queueManager.persistSessionNow();
      }
      notifyListeners();
    }
  }

  Future<void> handleMediaCommand(MediaRemoteEvent event) async {
    switch (event.command) {
      case MediaRemoteCommand.play:
        if (!_clock.isPlaying) await togglePlayPause();
      case MediaRemoteCommand.pause:
        if (_clock.isPlaying) await togglePlayPause();
      case MediaRemoteCommand.togglePlayPause:
        await togglePlayPause();
      case MediaRemoteCommand.next:
        await nextTrack();
      case MediaRemoteCommand.previous:
        await previousTrack();
      case MediaRemoteCommand.stop:
        if (_clock.isPlaying) {
          _audioEngine.pause();
        }
        seek(Duration.zero);
      case MediaRemoteCommand.seek:
        if (event.seekPosition != null) {
          seek(event.seekPosition!);
        }
    }
    unawaited(_background.publishCurrentSession(force: true));
  }

  static bool _isLocalDevUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final h = uri.host.toLowerCase();
    return h == 'localhost' || h == '127.0.0.1' || h == '::1';
  }

  void configureOpenSubsonic(String url, String username, String password) {
    _openSubsonicUrl = url.trim();
    _openSubsonicUser = username.trim();
    final providers = <MusicCatalogProvider>[
      LocalCatalogProvider(_database),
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
    _discovery = DiscoveryEngine(providers: providers, database: _database);
    _statusMessage = _openSubsonicUrl.isNotEmpty
        ? 'Connected OpenSubsonic server: $_openSubsonicUrl'
        : 'OpenSubsonic server disconnected.';
    notifyListeners();
  }

  Future<void> refreshWorkshop(
    String backendUrl, {
    String sort = 'popular',
  }) async {
    _workshopBackendUrl = backendUrl.trim();
    _workshopBusy = true;
    _workshopStatusMessage = null;
    notifyListeners();
    try {
      final repo = SoundBloomWorkshopRepository(
        endpointBaseUrl: _workshopBackendUrl,
      );
      _workshopListings = await repo.fetchWorkshopThemes(
        sort: sort,
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      _workshopStatusMessage =
          'Loaded ${_workshopListings.length} validated community theme(s).';
    } catch (e) {
      _workshopStatusMessage =
          'Workshop fetch failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      _workshopBusy = false;
      notifyListeners();
    }
  }

  void toggleFavoriteWorkshopTheme(String themeId) {
    _database.toggleFavoriteWorkshopTheme(themeId);
    _favoriteThemeIds = _database.getFavoriteWorkshopThemeIds();
    notifyListeners();
  }

  void toggleFollowCreator(String authorId, String displayName) {
    _database.toggleFollowCreator(authorId, displayName);
    _followedCreatorIds = _database.getFollowedCreatorIds();
    notifyListeners();
  }

  Future<void> submitWorkshopReview(
    String backendUrl,
    String themeId,
    int rating,
    String comment,
  ) async {
    final auth = _workshopAuth;
    if (auth == null) {
      _workshopStatusMessage = 'Sign in before rating a theme.';
      notifyListeners();
      return;
    }
    _workshopBackendUrl = backendUrl.trim();
    try {
      final repo = SoundBloomWorkshopRepository(
        endpointBaseUrl: _workshopBackendUrl,
      );
      await repo.submitReview(
        themeId: themeId,
        rating: rating,
        comment: comment,
        authToken: auth.accessToken,
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      _workshopStatusMessage = 'Submitted $rating-star rating.';
    } catch (e) {
      _workshopStatusMessage =
          'Rating failed: ${PrivacySafeLogger.redact(e.toString())}';
    }
    notifyListeners();
  }

  Future<void> reportWorkshopTheme(
    String backendUrl,
    String themeId,
    String reason,
  ) async {
    final auth = _workshopAuth;
    if (auth == null) {
      _workshopStatusMessage = 'Sign in before reporting a theme.';
      notifyListeners();
      return;
    }
    _workshopBackendUrl = backendUrl.trim();
    try {
      final repo = SoundBloomWorkshopRepository(
        endpointBaseUrl: _workshopBackendUrl,
      );
      await repo.reportTheme(
        themeId: themeId,
        reason: reason,
        authToken: auth.accessToken,
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      _workshopStatusMessage = 'Report submitted for moderation.';
    } catch (e) {
      _workshopStatusMessage =
          'Report failed: ${PrivacySafeLogger.redact(e.toString())}';
    }
    notifyListeners();
  }

  Future<void> publishActiveThemeToWorkshop(String backendUrl) async {
    final auth = _workshopAuth;
    if (auth == null) {
      _workshopStatusMessage = 'Sign in before publishing to the Workshop.';
      notifyListeners();
      return;
    }
    _workshopBackendUrl = backendUrl.trim();
    _workshopBusy = true;
    notifyListeners();
    try {
      final repo = SoundBloomWorkshopRepository(
        endpointBaseUrl: _workshopBackendUrl,
      );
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
      _workshopBusy = false;
      notifyListeners();
    }
  }

  Future<void> downloadWorkshopTheme(String backendUrl, String themeId) async {
    _workshopBackendUrl = backendUrl.trim();
    _workshopBusy = true;
    notifyListeners();
    try {
      final repo = SoundBloomWorkshopRepository(
        endpointBaseUrl: _workshopBackendUrl,
      );
      final result = await repo.downloadTheme(
        themeId,
        allowLocalTestEndpoint: _isLocalDevUrl(_workshopBackendUrl),
      );
      saveTheme(result.config);
      applyTheme(result.config);
      _workshopListings = _workshopListings
          .map((item) => item.id == themeId ? result.listing : item)
          .toList(growable: false);
      _workshopStatusMessage =
          'Downloaded & applied "${result.config.name}".';
    } catch (e) {
      _workshopStatusMessage =
          'Download failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      _workshopBusy = false;
      notifyListeners();
    }
  }

  Future<void> workshopLogin(
    String backendUrl,
    String email,
    String password,
    String? mfaCode,
  ) async {
    _workshopBackendUrl = backendUrl.trim();
    _workshopBusy = true;
    notifyListeners();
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
      _workshopBusy = false;
      notifyListeners();
    }
  }

  Future<void> workshopRegister(
    String backendUrl,
    String email,
    String password,
    String displayName,
  ) async {
    _workshopBackendUrl = backendUrl.trim();
    _workshopBusy = true;
    notifyListeners();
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
        _workshopStatusMessage =
            'Account registered & verified. You can now Sign In.';
      } else {
        _workshopStatusMessage =
            'Registration submitted. Check your email to verify.';
      }
    } catch (e) {
      _workshopStatusMessage =
          'Registration failed: ${PrivacySafeLogger.redact(e.toString())}';
    } finally {
      _workshopBusy = false;
      notifyListeners();
    }
  }

  Future<void> _autoDiscoverStandardMusicFolders() async {
    if (_disposed || _inMemoryStorage) return;
    final candidates = <String>{
      ..._database.getWatchedFolders(),
    };
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null && userProfile.isNotEmpty) {
      final musicDir = p.join(userProfile, 'Music');
      if (Directory(musicDir).existsSync()) {
        candidates.add(musicDir);
      }
    }
    if (candidates.isEmpty) return;

    try {
      await _scanner.scanFolders(
        candidates.toList(growable: false),
        excludeDevTestMedia: true,
      );
      if (!_disposed) {
        _tracks = _database.getAllTracks();
        notifyListeners();
        _startWatchingMusicFolders(candidates);
      }
    } catch (_) {}
  }

  void _startWatchingMusicFolders(Set<String> folders) {
    for (final sub in _folderWatchers) {
      unawaited(sub.cancel());
    }
    _folderWatchers.clear();
    for (final path in folders) {
      final dir = Directory(path);
      if (!dir.existsSync()) continue;
      try {
        final sub = dir.watch(recursive: true).listen((event) {
          if (event.path.toLowerCase().contains('test-media')) return;
          _rescanDebounce?.cancel();
          _rescanDebounce = Timer(const Duration(seconds: 2), () {
            if (!_disposed && !_isScanning) {
              unawaited(_autoDiscoverStandardMusicFolders());
            }
          });
        });
        _folderWatchers.add(sub);
      } catch (_) {}
    }
  }

  Future<void> loadGlobalTrending({String tag = 'Global'}) async {
    if (_inMemoryStorage || _disposed) return;
    _trendingTag = tag;
    _isLoadingTrending = true;
    notifyListeners();
    try {
      final langOrTag = tag == 'Global' ? null : tag.toLowerCase();
      final results = <Track>[];
      final audius = AudiusCatalogProvider();
      final ia = InternetArchiveCatalogProvider();
      final radio = RadioBrowserProvider();

      if (langOrTag == null) {
        final batches = await Future.wait(<Future<List<Track>>>[
          audius
              .fetchTrending(limit: 12)
              .timeout(const Duration(seconds: 8))
              .catchError((_) => const <Track>[]),
          ia
              .fetchTrending(limit: 6)
              .timeout(const Duration(seconds: 8))
              .catchError((_) => const <Track>[]),
          radio
              .fetchTrending(limit: 8)
              .timeout(const Duration(seconds: 8))
              .catchError((_) => const <Track>[]),
        ]);
        for (final batch in batches) {
          results.addAll(batch);
        }
      } else {
        // Regional, international & genre-filtered discovery across authorized global providers
        final batches = await Future.wait(<Future<List<Track>>>[
          audius
              .search(tag, limit: 10)
              .then((res) => res.tracks)
              .timeout(const Duration(seconds: 8))
              .catchError((_) => const <Track>[]),
          ia
              .search(tag, limit: 4)
              .then((res) => res.tracks)
              .timeout(const Duration(seconds: 8))
              .catchError((_) => const <Track>[]),
          radio
              .fetchTrending(languageOrTag: langOrTag, limit: 8)
              .timeout(const Duration(seconds: 8))
              .catchError((_) => const <Track>[]),
        ]);
        for (final batch in batches) {
          results.addAll(batch);
        }
      }
      if (!_disposed) {
        _trendingTracks = results;
      }
    } catch (_) {
    } finally {
      if (!_disposed) {
        _isLoadingTrending = false;
        notifyListeners();
      }
    }
  }

  bool canDownloadOffline(Track track) {
    if (track.duration == Duration.zero) return false;
    final matching = _discovery.providers.where(
      (p) => p.capabilities.providerId == track.providerId,
    );
    if (matching.isEmpty) {
      return track.providerId == 'internet_archive' ||
          track.providerId == 'jamendo' ||
          track.providerId == 'opensubsonic';
    }
    return matching.first.capabilities.supportsOfflineDownloads;
  }

  Future<void> downloadTrackForOffline(Track track) async {
    final uri = track.sourceUri;
    if (uri == null ||
        (!uri.startsWith('http://') && !uri.startsWith('https://'))) {
      _statusMessage = 'Track is already stored locally.';
      notifyListeners();
      return;
    }
    if (track.providerId == 'radio_browser' || track.duration == Duration.zero) {
      _statusMessage = 'Live broadcast radio cannot be saved as a finite file.';
      notifyListeners();
      return;
    }
    if (!canDownloadOffline(track)) {
      _statusMessage =
          'Offline download is disabled for ${track.providerId} streams.';
      notifyListeners();
      return;
    }

    _statusMessage = 'Downloading "${track.title}" for offline listening...';
    notifyListeners();
    try {
      final appData =
          Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path;
      final dlDir = Directory(p.join(appData, 'SoundBloom', 'offline_downloads'));
      final safeId = track.id.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
      final res = await SoundBloomHttpHelper.downloadAudioToFile(
        uri,
        targetDir: dlDir,
        baseFileName: safeId,
        allowHttpStream: true,
        allowLocalSelfHosted: track.providerId == 'opensubsonic',
      );
      final offlineTrack = Track(
        id: 'offline:$safeId',
        providerId: 'offline',
        title: track.title,
        artist: track.artist,
        album: track.album,
        genre: track.genre,
        duration: track.duration,
        format: track.format,
        sourceUri: res.filePath,
        artworkUri: track.artworkUri,
        isLiked: track.isLiked,
      );
      _database.upsertTracks([offlineTrack]);
      _tracks = _database.getAllTracks();
      _statusMessage = 'Saved "${track.title}" to Downloads.';
    } catch (e) {
      _statusMessage =
          'Offline download failed: ${PrivacySafeLogger.redact(e.toString())}';
    }
    notifyListeners();
  }

  Future<void> removeOfflineTrack(Track track) async {
    final uri = track.sourceUri;
    if (uri != null && uri.contains('offline_downloads')) {
      final f = File(uri);
      if (await f.exists()) {
        await f.delete();
      }
      _database.deleteMissingTracksByUris([uri]);
      _tracks = _database.getAllTracks();
      _statusMessage = 'Removed "${track.title}" from Downloads.';
      notifyListeners();
    }
  }

  void workshopLogout() {
    _workshopAuth = null;
    _workshopStatusMessage = 'Signed out of SoundBloom Workshop.';
    notifyListeners();
  }

  Future<void> _openInitialAudioFile(String filePath) async {
    const allowedExt = <String>{'.flac', '.wav', '.mp3', '.m4a', '.aac', '.ogg', '.opus', '.aiff'};
    final ext = p.extension(filePath).toLowerCase();
    if (!allowedExt.contains(ext) || !File(filePath).existsSync()) return;

    final track = Track(
      id: 'cli:${filePath.hashCode}',
      providerId: 'local',
      title: p.basenameWithoutExtension(filePath),
      artist: 'Local Audio File',
      album: p.basename(p.dirname(filePath)),
      duration: Duration.zero,
      format: AudioFormat(
        codec: ext.substring(1).toUpperCase(),
        isLossless: ext == '.flac' || ext == '.wav' || ext == '.aiff',
      ),
      sourceUri: filePath,
    );
    _database.upsertTracks([track]);
    _tracks = _database.getAllTracks();
    await playFromList([track], 0);
  }

  Future<void> _prepareCleanExit() async {
    _queueManager.persistSessionNow();
    if (_clock.isPlaying) {
      _audioEngine.pause();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_observerRegistered) {
      WidgetsBinding.instance.removeObserver(this);
      _observerRegistered = false;
    }
    _rescanDebounce?.cancel();
    for (final sub in _folderWatchers) {
      unawaited(sub.cancel());
    }
    _folderWatchers.clear();
    _clockSub?.cancel();
    _queueSub?.cancel();
    _background.dispose();
    _audioEngine.dispose();
    _queueManager.dispose();
    _clock.dispose();
    _database.close();
    super.dispose();
  }
}
