import 'dart:async';

/// Snapshot emitted by [AuthoritativePlaybackClock] when playback timing updates.
class PlaybackClockSnapshot {
  const PlaybackClockSnapshot({
    required this.position,
    required this.duration,
    required this.isPlaying,
    required this.isBuffering,
    required this.outputLatency,
    required this.trackGeneration,
  });

  final Duration position;
  final Duration duration;
  final bool isPlaying;
  final bool isBuffering;
  final Duration outputLatency;
  final int trackGeneration;

  double get progress => duration.inMicroseconds <= 0
      ? 0.0
      : (position.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0);
}

/// Single authoritative playback clock driven by hardware audio frames consumed
/// (never independent UI timers), compensating for output buffer latency.
class AuthoritativePlaybackClock {
  AuthoritativePlaybackClock({
    DateTime Function()? nowProvider,
  }) : _now = nowProvider ?? DateTime.now;

  final DateTime Function() _now;
  final StreamController<PlaybackClockSnapshot> _controller =
      StreamController<PlaybackClockSnapshot>.broadcast();

  int _trackGeneration = 0;
  Duration _duration = Duration.zero;
  Duration _anchorPosition = Duration.zero;
  DateTime? _anchorTimestamp;
  Duration _outputLatency = Duration.zero;
  bool _isPlaying = false;
  bool _isBuffering = false;

  Stream<PlaybackClockSnapshot> get stream => _controller.stream;
  bool get isPlaying => _isPlaying;
  bool get isBuffering => _isBuffering;
  Duration get duration => _duration;
  Duration get outputLatency => _outputLatency;
  int get trackGeneration => _trackGeneration;

  /// Current authoritative playback position compensated for hardware latency.
  Duration get currentPosition {
    if (!_isPlaying || _isBuffering || _anchorTimestamp == null) {
      return _clamp(_anchorPosition);
    }
    final elapsed = _now().difference(_anchorTimestamp!);
    return _clamp(_anchorPosition + elapsed - _outputLatency);
  }

  PlaybackClockSnapshot get snapshot => PlaybackClockSnapshot(
        position: currentPosition,
        duration: _duration,
        isPlaying: _isPlaying,
        isBuffering: _isBuffering,
        outputLatency: _outputLatency,
        trackGeneration: _trackGeneration,
      );

  /// Anchors the clock to an exact sample-frame position reported by the native audio thread.
  void syncFromAudioThread({
    required int framesConsumed,
    required int sampleRateHz,
    Duration outputLatency = Duration.zero,
    bool? isPlaying,
    bool? isBuffering,
  }) {
    if (sampleRateHz <= 0) return;
    final micros = (framesConsumed * 1000000) ~/ sampleRateHz;
    _anchorPosition = Duration(microseconds: micros);
    _anchorTimestamp = _now();
    _outputLatency = outputLatency;
    if (isPlaying != null) _isPlaying = isPlaying;
    if (isBuffering != null) _isBuffering = isBuffering;
    _emit();
  }

  /// Starts or transitions cleanly to a new track (including gapless handoff).
  void onTrackTransition({
    required Duration duration,
    Duration initialPosition = Duration.zero,
    bool playing = true,
  }) {
    _trackGeneration++;
    _duration = duration;
    _anchorPosition = initialPosition;
    _anchorTimestamp = playing ? _now() : null;
    _isPlaying = playing;
    _isBuffering = false;
    _emit();
  }

  void setPlaying(bool playing) {
    if (_isPlaying == playing) return;
    _anchorPosition = currentPosition;
    _isPlaying = playing;
    _anchorTimestamp = playing ? _now() : null;
    _emit();
  }

  void setBuffering(bool buffering) {
    if (_isBuffering == buffering) return;
    _anchorPosition = currentPosition;
    _isBuffering = buffering;
    _anchorTimestamp = (_isPlaying && !buffering) ? _now() : null;
    _emit();
  }

  void seek(Duration target) {
    _anchorPosition = _clamp(target);
    _anchorTimestamp = _isPlaying ? _now() : null;
    _emit();
  }

  void reset() {
    _trackGeneration++;
    _duration = Duration.zero;
    _anchorPosition = Duration.zero;
    _anchorTimestamp = null;
    _outputLatency = Duration.zero;
    _isPlaying = false;
    _isBuffering = false;
    _emit();
  }

  Duration _clamp(Duration value) {
    if (value < Duration.zero) return Duration.zero;
    if (_duration > Duration.zero && value > _duration) return _duration;
    return value;
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(snapshot);
    }
  }

  Future<void> dispose() => _controller.close();
}
