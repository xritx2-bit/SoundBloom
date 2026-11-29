import 'package:flutter/material.dart';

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

/// Manages UI navigation, panel visibility, appearance settings, and transport UI state.
class SoundBloomShellController extends ChangeNotifier {
  NavDestination _destination = NavDestination.home;
  bool _sidebarCollapsed = false;
  bool _rightPanelVisible = true;
  double _rightPanelWidth = 320;
  RightPanelTab _rightTab = RightPanelTab.nowPlaying;
  bool _isFullscreen = false;

  Brightness _brightness = Brightness.dark;
  bool _lowPowerMode = false;
  bool _reducedMotion = false;

  bool _isPlaying = false;
  bool _shuffle = false;
  PlaybackRepeatMode _repeat = PlaybackRepeatMode.off;
  double _volume = 0.75;
  bool _muted = false;
  String _searchQuery = '';

  NavDestination get destination => _destination;
  bool get sidebarCollapsed => _sidebarCollapsed;
  bool get rightPanelVisible => _rightPanelVisible;
  double get rightPanelWidth => _rightPanelWidth;
  RightPanelTab get rightTab => _rightTab;
  bool get isFullscreen => _isFullscreen;

  Brightness get brightness => _brightness;
  bool get lowPowerMode => _lowPowerMode;
  bool get reducedMotion => _reducedMotion;

  bool get isPlaying => _isPlaying;
  bool get shuffle => _shuffle;
  PlaybackRepeatMode get repeat => _repeat;
  double get volume => _muted ? 0.0 : _volume;
  bool get muted => _muted;
  String get searchQuery => _searchQuery;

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

  void togglePlayPause() {
    _isPlaying = !_isPlaying;
    notifyListeners();
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    notifyListeners();
  }

  void cycleRepeat() {
    _repeat = switch (_repeat) {
      PlaybackRepeatMode.off => PlaybackRepeatMode.queue,
      PlaybackRepeatMode.queue => PlaybackRepeatMode.track,
      PlaybackRepeatMode.track => PlaybackRepeatMode.off,
    };
    notifyListeners();
  }

  void setVolume(double value) {
    _volume = value.clamp(0.0, 1.0);
    if (_volume > 0 && _muted) {
      _muted = false;
    }
    notifyListeners();
  }

  void adjustVolume(double delta) {
    setVolume((_muted ? 0.0 : _volume) + delta);
  }

  void toggleMute() {
    _muted = !_muted;
    notifyListeners();
  }

  void updateSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }
}
