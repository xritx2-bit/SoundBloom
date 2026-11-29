import 'dart:async';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:audio_engine/audio_engine.dart';
import 'package:audio_output/audio_output.dart';
import 'package:audio_studio/audio_studio.dart';
import 'package:discovery_engine/discovery_engine.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:flutter/material.dart';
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
  audioStudio('Audio Studio'),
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

/// Coordinates desktop UI shell state across audio playback, DSP, lyrics,
/// immersive Aurora/visualizers, Theme Studio, discovery, and background playback.
class SoundBloomShellController extends ChangeNotifier
    with WidgetsBindingObserver {
  SoundBloomShellController({
    bool inMemoryStorage = false,
    PlatformBackgroundAdapter? backgroundAdapter,
  }) {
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
      ],
      database: _database,
    );

    _tracks = _database.getAllTracks();
    final byId = {for (final t in _tracks) t.id: t};
    _queueManager.restoreSession(byId);
    _devices = _audioEngine.listOutputDevices();
    _dspConfig = BuiltInEqPresets.all.first.config;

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

  late final SoundBloomDatabase _database;
  late final AuthoritativePlaybackClock _clock;
  late final PlaybackQueueManager _queueManager;
  late final AudioEngineController _audioEngine;
  late final BackgroundSessionCoordinator _background;
  late final LocalLibraryScanner _scanner;
  late final DiscoveryEngine _discovery;
  final AudioAnalyzer _analyzer = AudioAnalyzer(fftSize: 512);
  StreamSubscription<PlaybackClockSnapshot>? _clockSub;
  StreamSubscription<void>? _queueSub;
  bool _observerRegistered = false;
  bool _appLifecycleHidden = false;
  bool _disposed = false;

  NavDestination _destination = NavDestination.home;
  bool _sidebarCollapsed = false;
  bool _rightPanelVisible = true;
  double _rightPanelWidth = 340;
  RightPanelTab _rightTab = RightPanelTab.nowPlaying;
  bool _isFullscreen = false;

  Brightness _brightness = Brightness.dark;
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
  LyricStylePreset _lyricPreset = LyricStylePreset.fluid;
  VisualizerStyle _visualizerStyle = VisualizerStyle.spectrumBars;
  FullscreenLayout _fullscreenLayout = FullscreenLayout.artworkAndLyrics;
  AudioAnalysisFrame _analysisFrame = AudioAnalysisFrame.unavailable;

  SoundBloomThemeConfig _activeTheme = SoundBloomThemeConfig.defaultDark;
  final List<SoundBloomThemeConfig> _savedThemes = <SoundBloomThemeConfig>[
    SoundBloomThemeConfig.defaultDark,
    SoundBloomThemeConfig.defaultLight,
  ];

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
  LyricStylePreset get lyricPreset => _lyricPreset;
  VisualizerStyle get visualizerStyle => _visualizerStyle;
  FullscreenLayout get fullscreenLayout => _fullscreenLayout;
  AudioAnalysisFrame get analysisFrame => _analysisFrame;
  AuroraSettings get auroraSettings => _activeTheme.toAuroraSettings();
  SoundBloomThemeConfig get activeTheme => _activeTheme;
  List<SoundBloomThemeConfig> get savedThemes => List.unmodifiable(_savedThemes);
  List<DiscoveryMix> get mixes => _discovery.buildLibraryMixes();
  UnifiedSearchResult? get remoteSearchResult => _remoteSearchResult;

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
    _brightness =
        _brightness == Brightness.dark ? Brightness.light : Brightness.dark;
    _activeTheme = _activeTheme.copyWith(brightness: _brightness);
    notifyListeners();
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
    notifyListeners();
  }

  void setOutputMode({required bool exclusive, required bool bitPerfect}) {
    _audioEngine.setOutputMode(exclusive: exclusive, bitPerfect: bitPerfect);
    notifyListeners();
  }

  void updateDspConfig(DspChainConfig config) {
    _dspConfig = config;
    _audioEngine.updateDspConfig(config);
    notifyListeners();
  }

  void saveCustomEqProfile(EqProfile profile) {
    _customEqProfiles.removeWhere((p) => p.id == profile.id);
    _customEqProfiles.add(profile);
    notifyListeners();
  }

  void selectLyricPreset(LyricStylePreset preset) {
    _lyricPreset = preset;
    notifyListeners();
  }

  void selectVisualizerStyle(VisualizerStyle style) {
    _visualizerStyle = style;
    notifyListeners();
  }

  void selectFullscreenLayout(FullscreenLayout layout) {
    _fullscreenLayout = layout;
    notifyListeners();
  }

  void applyTheme(SoundBloomThemeConfig theme) {
    _activeTheme = theme;
    _brightness = theme.brightness;
    _lyricPreset = theme.lyricPreset;
    _visualizerStyle = theme.visualizerStyle;
    _fullscreenLayout = theme.fullscreenLayout;
    notifyListeners();
  }

  void saveTheme(SoundBloomThemeConfig theme) {
    _savedThemes.removeWhere((t) => t.id == theme.id);
    _savedThemes.add(theme);
    notifyListeners();
  }

  void deleteTheme(String id) {
    _savedThemes.removeWhere((t) => t.id == id);
    notifyListeners();
  }

  void resetDefaultTheme() {
    applyTheme(
      _brightness == Brightness.dark
          ? SoundBloomThemeConfig.defaultDark
          : SoundBloomThemeConfig.defaultLight,
    );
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

  void _loadSidecarLyricsForCurrentTrack() {
    final uri = currentTrack?.sourceUri;
    if (uri == null || uri.isEmpty) {
      _currentLyrics = const ParsedLyrics(
        lines: <LyricLine>[],
        precision: LyricSyncPrecision.unsynced,
      );
      return;
    }
    final stem = p.withoutExtension(uri);
    for (final ext in const ['.lrc', '.ttml', '.txt']) {
      final f = File('$stem$ext');
      if (f.existsSync()) {
        _currentLyrics = LyricsParser.parseAuto(f.readAsStringSync());
        return;
      }
    }
    _currentLyrics = const ParsedLyrics(
      lines: <LyricLine>[],
      precision: LyricSyncPrecision.unsynced,
    );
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
