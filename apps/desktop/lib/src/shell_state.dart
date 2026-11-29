import 'dart:async';
import 'dart:io';

import 'package:app_core/app_core.dart';
import 'package:audio_engine/audio_engine.dart';
import 'package:audio_output/audio_output.dart';
import 'package:flutter/material.dart';
import 'package:local_storage/local_storage.dart';
import 'package:music_library/music_library.dart';
import 'package:path/path.dart' as p;
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';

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

/// Coordinates desktop UI shell state with real SQLite storage, background
/// music library scanning, authoritative playback clock, and WASAPI engine.
class SoundBloomShellController extends ChangeNotifier {
  SoundBloomShellController({bool inMemoryStorage = false}) {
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
    _scanner = LocalLibraryScanner(
      database: _database,
      artworkCacheDir: inMemoryStorage ? null : _defaultArtworkCacheDir(),
    );

    _tracks = _database.getAllTracks();
    final byId = {for (final t in _tracks) t.id: t};
    _queueManager.restoreSession(byId);
    _devices = _audioEngine.listOutputDevices();

    _clockSub = _clock.stream.listen((_) => notifyListeners());
    _queueSub = _queueManager.changes.listen((_) => notifyListeners());
  }

  late final SoundBloomDatabase _database;
  late final AuthoritativePlaybackClock _clock;
  late final PlaybackQueueManager _queueManager;
  late final AudioEngineController _audioEngine;
  late final LocalLibraryScanner _scanner;
  StreamSubscription<PlaybackClockSnapshot>? _clockSub;
  StreamSubscription<void>? _queueSub;

  NavDestination _destination = NavDestination.home;
  bool _sidebarCollapsed = false;
  bool _rightPanelVisible = true;
  double _rightPanelWidth = 340;
  RightPanelTab _rightTab = RightPanelTab.nowPlaying;
  bool _isFullscreen = false;

  Brightness _brightness = Brightness.dark;
  bool _lowPowerMode = false;
  bool _reducedMotion = false;

  String _searchQuery = '';
  bool _isScanning = false;
  String? _statusMessage;
  List<Track> _tracks = const <Track>[];
  List<AudioOutputDevice> _devices = const <AudioOutputDevice>[];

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
  bool get reducedMotion => _reducedMotion;

  String get searchQuery => _searchQuery;
  bool get isScanning => _isScanning;
  String? get statusMessage => _statusMessage ?? _audioEngine.lastError;
  List<Track> get tracks => _tracks;
  List<Track> get likedTracks =>
      _tracks.where((t) => t.isLiked).toList(growable: false);
  List<StoredPlaylist> get playlists => _database.getPlaylists();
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

  List<Track> get filteredTracks {
    if (_searchQuery.trim().isEmpty) return _tracks;
    return _database.searchTracks(_searchQuery);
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

  void updateSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  @override
  void dispose() {
    _clockSub?.cancel();
    _queueSub?.cancel();
    _audioEngine.dispose();
    _queueManager.dispose();
    _clock.dispose();
    _database.close();
    super.dispose();
  }
}
