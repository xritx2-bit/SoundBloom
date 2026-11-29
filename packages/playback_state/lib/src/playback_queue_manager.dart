import 'dart:async';
import 'dart:math';

import 'package:app_core/app_core.dart';
import 'package:local_storage/local_storage.dart';
import 'package:playback_clock/playback_clock.dart';

enum QueueRepeatMode { off, queue, track }

/// Manages the active playback queue, shuffle/repeat modes, history,
/// and SQLite session persistence.
class PlaybackQueueManager {
  PlaybackQueueManager({
    required this.clock,
    this.storage,
    Random? random,
  }) : _random = random ?? Random();

  final AuthoritativePlaybackClock clock;
  final SoundBloomDatabase? storage;
  final Random _random;

  final StreamController<void> _changes = StreamController<void>.broadcast();
  final List<Track> _originalQueue = <Track>[];
  final List<Track> _activeQueue = <Track>[];

  int _currentIndex = -1;
  bool _shuffle = false;
  QueueRepeatMode _repeatMode = QueueRepeatMode.off;
  double _volume = 0.75;

  Stream<void> get changes => _changes.stream;
  List<Track> get queue => List<Track>.unmodifiable(_activeQueue);
  int get currentIndex => _currentIndex;
  Track? get currentTrack => (_currentIndex >= 0 && _currentIndex < _activeQueue.length)
      ? _activeQueue[_currentIndex]
      : null;
  bool get shuffle => _shuffle;
  QueueRepeatMode get repeatMode => _repeatMode;
  double get volume => _volume;

  void setQueue(List<Track> tracks, {int startIndex = 0, bool playImmediately = true}) {
    _originalQueue
      ..clear()
      ..addAll(tracks);
    _activeQueue
      ..clear()
      ..addAll(tracks);

    if (tracks.isEmpty) {
      _currentIndex = -1;
      clock.reset();
    } else {
      final safeIndex = startIndex.clamp(0, tracks.length - 1);
      if (_shuffle) {
        final chosen = _activeQueue.removeAt(safeIndex);
        _activeQueue.shuffle(_random);
        _activeQueue.insert(0, chosen);
        _currentIndex = 0;
      } else {
        _currentIndex = safeIndex;
      }
      clock.onTrackTransition(
        duration: currentTrack!.duration,
        playing: playImmediately,
      );
    }
    _persistAndNotify();
  }

  void playNext(Track track) {
    if (_activeQueue.isEmpty) {
      setQueue([track]);
      return;
    }
    final insertAt = (_currentIndex + 1).clamp(0, _activeQueue.length);
    _activeQueue.insert(insertAt, track);
    _originalQueue.add(track);
    _persistAndNotify();
  }

  void addToQueue(Track track) {
    _originalQueue.add(track);
    _activeQueue.add(track);
    if (_currentIndex == -1) {
      _currentIndex = 0;
      clock.onTrackTransition(duration: track.duration, playing: false);
    }
    _persistAndNotify();
  }

  void removeAt(int index) {
    if (index < 0 || index >= _activeQueue.length) return;
    final removed = _activeQueue.removeAt(index);
    _originalQueue.removeWhere((t) => t.id == removed.id);

    if (_activeQueue.isEmpty) {
      _currentIndex = -1;
      clock.reset();
    } else if (index < _currentIndex) {
      _currentIndex--;
    } else if (index == _currentIndex) {
      _currentIndex = _currentIndex.clamp(0, _activeQueue.length - 1);
      clock.onTrackTransition(
        duration: currentTrack!.duration,
        playing: clock.isPlaying,
      );
    }
    _persistAndNotify();
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _activeQueue.length ||
        newIndex < 0 ||
        newIndex >= _activeQueue.length) {
      return;
    }
    final currentId = currentTrack?.id;
    final item = _activeQueue.removeAt(oldIndex);
    _activeQueue.insert(newIndex, item);
    if (currentId != null) {
      _currentIndex = _activeQueue.indexWhere((t) => t.id == currentId);
    }
    _persistAndNotify();
  }

  /// Advances to the next track respecting repeat modes. Returns null at end of queue.
  Track? next({bool automaticAdvance = false}) {
    if (_activeQueue.isEmpty) return null;
    if (automaticAdvance && _repeatMode == QueueRepeatMode.track) {
      clock.onTrackTransition(
        duration: currentTrack!.duration,
        playing: true,
      );
      _persistAndNotify();
      return currentTrack;
    }

    if (_currentIndex + 1 < _activeQueue.length) {
      _currentIndex++;
    } else if (_repeatMode == QueueRepeatMode.queue) {
      _currentIndex = 0;
    } else {
      return null;
    }

    clock.onTrackTransition(
      duration: currentTrack!.duration,
      playing: true,
    );
    _persistAndNotify();
    return currentTrack;
  }

  /// Moves to the previous track or restarts current track if past 3 seconds.
  Track? previous() {
    if (_activeQueue.isEmpty) return null;
    if (clock.currentPosition > const Duration(seconds: 3)) {
      clock.seek(Duration.zero);
      _persistAndNotify();
      return currentTrack;
    }
    if (_currentIndex > 0) {
      _currentIndex--;
    } else if (_repeatMode == QueueRepeatMode.queue) {
      _currentIndex = _activeQueue.length - 1;
    }
    clock.onTrackTransition(
      duration: currentTrack!.duration,
      playing: true,
    );
    _persistAndNotify();
    return currentTrack;
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    final current = currentTrack;
    if (_activeQueue.isNotEmpty) {
      if (_shuffle) {
        final rest = _originalQueue.where((t) => t.id != current?.id).toList()
          ..shuffle(_random);
        _activeQueue
          ..clear()
          ..addAll([if (current != null) current, ...rest]);
        _currentIndex = current != null ? 0 : -1;
      } else {
        _activeQueue
          ..clear()
          ..addAll(_originalQueue);
        _currentIndex = current != null
            ? _activeQueue.indexWhere((t) => t.id == current.id)
            : -1;
      }
    }
    _persistAndNotify();
  }

  void cycleRepeat() {
    _repeatMode = switch (_repeatMode) {
      QueueRepeatMode.off => QueueRepeatMode.queue,
      QueueRepeatMode.queue => QueueRepeatMode.track,
      QueueRepeatMode.track => QueueRepeatMode.off,
    };
    _persistAndNotify();
  }

  void setVolume(double value) {
    _volume = value.clamp(0.0, 1.0);
    _persistAndNotify();
  }

  void restoreSession(Map<String, Track> tracksById) {
    final saved = storage?.loadPlaybackSession();
    if (saved == null) return;
    _shuffle = saved.shuffle;
    _volume = saved.volume.clamp(0.0, 1.0);
    _repeatMode = QueueRepeatMode.values.firstWhere(
      (m) => m.name == saved.repeatMode,
      orElse: () => QueueRepeatMode.off,
    );

    final restoredQueue = saved.queueTrackIds
        .map((id) => tracksById[id])
        .whereType<Track>()
        .toList();
    _originalQueue
      ..clear()
      ..addAll(restoredQueue);
    _activeQueue
      ..clear()
      ..addAll(restoredQueue);

    if (_activeQueue.isNotEmpty) {
      _currentIndex = saved.queueIndex.clamp(0, _activeQueue.length - 1);
      clock.onTrackTransition(
        duration: currentTrack!.duration,
        initialPosition: Duration(milliseconds: saved.positionMs),
        playing: false,
      );
    } else {
      _currentIndex = -1;
    }
    if (!_changes.isClosed) _changes.add(null);
  }

  /// Writes current queue and authoritative clock position to SQLite immediately.
  void persistSessionNow() {
    storage?.savePlaybackSession(
      PersistedPlaybackSession(
        currentTrackId: currentTrack?.id,
        positionMs: clock.currentPosition.inMilliseconds,
        queueTrackIds: _activeQueue.map((t) => t.id).toList(),
        queueIndex: _currentIndex < 0 ? 0 : _currentIndex,
        shuffle: _shuffle,
        repeatMode: _repeatMode.name,
        volume: _volume,
      ),
    );
  }

  void _persistAndNotify() {
    persistSessionNow();
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  Future<void> dispose() => _changes.close();
}
