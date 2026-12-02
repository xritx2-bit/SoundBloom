import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:app_core/app_core.dart';
import 'package:audio_output/audio_output.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:ffi/ffi.dart';
import 'package:local_storage/local_storage.dart';
import 'package:playback_clock/playback_clock.dart';
import 'package:playback_state/playback_state.dart';

import 'native_bindings.dart';

/// Coordinates native C++20 WASAPI playback, DSP configuration, output device selection,
/// queue progression, and honest signal-path reporting.
class AudioEngineController {
  AudioEngineController({
    required this.clock,
    required this.queueManager,
    this.storage,
    NativeAudioLibrary? nativeLibrary,
  }) : _native = nativeLibrary ?? NativeAudioLibrary.tryLoad() {
    if (_native != null) {
      _handle = _native.create();
    }
  }

  final AuthoritativePlaybackClock clock;
  final PlaybackQueueManager queueManager;
  final SoundBloomDatabase? storage;
  final NativeAudioLibrary? _native;

  Pointer<SbEngine>? _handle;
  Timer? _telemetryTimer;

  bool _exclusiveRequested = false;
  bool _bitPerfectRequested = false;
  String? _selectedDeviceId;
  DspChainConfig _dspConfig = const DspChainConfig();
  String? _lastError;

  bool get isNativeLibraryLoaded => _native != null && _handle != null;
  bool get exclusiveRequested => _exclusiveRequested;
  bool get bitPerfectRequested => _bitPerfectRequested;
  String? get selectedDeviceId => _selectedDeviceId;
  DspChainConfig get dspConfig => _dspConfig;
  String? get lastError => _lastError;

  List<AudioOutputDevice> listOutputDevices() {
    final lib = _native;
    final h = _handle;
    if (lib == null || h == null) return const <AudioOutputDevice>[];

    const maxCount = 32;
    final ptr = calloc<SbDeviceInfo>(maxCount);
    try {
      final count = lib.enumerateDevices(h, ptr, maxCount);
      final devices = <AudioOutputDevice>[];
      for (int i = 0; i < count; i++) {
        final item = (ptr + i).ref;
        final itemId = NativeAudioLibrary.readCString(item.id, 256);
        final transport = switch (item.transportType) {
          1 => AudioDeviceTransport.usbDac,
          2 => AudioDeviceTransport.bluetooth,
          3 => AudioDeviceTransport.hdmiOrDisplayPort,
          0 => AudioDeviceTransport.builtIn,
          _ => AudioDeviceTransport.virtualOrOther,
        };
        final caps = probeDeviceCapabilities(itemId);
        devices.add(
          AudioOutputDevice(
            id: itemId,
            name: NativeAudioLibrary.readCString(item.name, 256),
            transport: transport,
            isDefault: item.isDefault != 0,
            supportsExclusiveMode: item.supportsExclusive != 0,
            supportedSampleRatesHz: caps?.supportedSampleRatesHz ?? const <int>[],
            supportedBitDepths: caps?.supportedBitDepths ?? const <int>[],
          ),
        );
      }
      return devices;
    } finally {
      calloc.free(ptr);
    }
  }

  /// Queries real WASAPI Shared mix format & Exclusive supported sample rates/bit depths.
  ({
    int sharedMixSampleRateHz,
    int sharedMixBitDepth,
    List<int> supportedSampleRatesHz,
    List<int> supportedBitDepths,
  })? probeDeviceCapabilities(String deviceId) {
    final lib = _native;
    final h = _handle;
    if (lib == null || h == null) return null;
    final idPtr = deviceId.toNativeUtf8();
    final capPtr = calloc<SbDeviceCapabilities>();
    try {
      final rc = lib.probeDeviceCapabilities(h, idPtr, capPtr);
      if (rc != 0) return null;
      final c = capPtr.ref;
      final rates = <int>[
        for (int i = 0; i < c.supportedRateCount.clamp(0, 8); i++)
          c.supportedRatesHz[i],
      ];
      final bits = <int>[
        for (int i = 0; i < c.supportedBitDepthCount.clamp(0, 4); i++)
          c.supportedBitDepths[i],
      ];
      return (
        sharedMixSampleRateHz: c.sharedMixSampleRateHz,
        sharedMixBitDepth: c.sharedMixBitDepth,
        supportedSampleRatesHz: rates,
        supportedBitDepths: bits,
      );
    } finally {
      calloc.free(idPtr);
      calloc.free(capPtr);
    }
  }

  void selectOutputDevice(String? deviceId) {
    _selectedDeviceId = deviceId;
    final lib = _native;
    final h = _handle;
    if (lib != null && h != null) {
      final cstr = (deviceId ?? '').toNativeUtf8();
      try {
        lib.setOutputDevice(h, cstr);
      } finally {
        calloc.free(cstr);
      }
    }
    if (deviceId != null) {
      final saved = storage?.getDevicePreference(deviceId);
      if (saved != null) {
        updateDspConfig(
          _dspConfig.copyWith(
            bypass: saved.dspBypassed,
            preampDb: saved.preampDb,
            balance: saved.balance,
            crossfeedEnabled: saved.crossfeedEnabled,
          ),
        );
        setOutputMode(
          exclusive: saved.wasapiExclusive,
          bitPerfect: saved.bitPerfectRequested,
        );
      }
    }
  }

  void setOutputMode({required bool exclusive, required bool bitPerfect}) {
    _exclusiveRequested = exclusive;
    _bitPerfectRequested = bitPerfect;
    final lib = _native;
    final h = _handle;
    if (lib != null && h != null) {
      lib.setOutputMode(h, exclusive ? 1 : 0, bitPerfect ? 1 : 0);
    }
    _persistDevicePreference();
  }

  void updateDspConfig(DspChainConfig config) {
    _dspConfig = config;
    final lib = _native;
    final h = _handle;
    if (lib != null && h != null) {
      final ptr = calloc<SbDspSettings>();
      try {
        ptr.ref.bypass = (config.bypass || _bitPerfectRequested) ? 1 : 0;
        ptr.ref.preampDb = config.preampDb;
        ptr.ref.balance = config.balance;
        ptr.ref.crossfeedEnabled = config.crossfeedEnabled ? 1 : 0;
        ptr.ref.limiterEnabled = config.limiterEnabled ? 1 : 0;
        final count = config.bands.length.clamp(0, 32);
        ptr.ref.bandCount = count;
        for (int i = 0; i < count; i++) {
          final b = config.bands[i];
          ptr.ref.bands[i].frequencyHz = b.frequencyHz;
          ptr.ref.bands[i].gainDb = b.gainDb;
          ptr.ref.bands[i].q = b.q;
          ptr.ref.bands[i].filterType = b.type.index;
          ptr.ref.bands[i].enabled = b.enabled ? 1 : 0;
        }
        lib.setDspSettings(h, ptr);
      } finally {
        calloc.free(ptr);
      }
    }
    _persistDevicePreference();
  }

  Future<bool> playTrack(Track track) async {
    final uri = track.sourceUri;
    if (uri == null || uri.isEmpty) {
      _lastError = 'Track has no playable source URI.';
      return false;
    }

    final lib = _native;
    final h = _handle;
    if (lib == null || h == null) {
      _lastError =
          'Native audio engine (soundbloom_audio.dll) is not loaded on this build.';
      return false;
    }

    String playablePath = uri;
    if (uri.startsWith('http://') || uri.startsWith('https://')) {
      try {
        playablePath = await _resolveRemoteStreamToLocalFile(track, uri);
      } catch (e) {
        _lastError =
            'Streaming failed: ${PrivacySafeLogger.redact(e.toString())}';
        return false;
      }
    }

    final cPath = playablePath.toNativeUtf8();
    try {
      final rc = lib.openFile(h, cPath);
      if (rc != 0) {
        _lastError = 'Native engine failed to open $playablePath';
        return false;
      }
    } finally {
      calloc.free(cPath);
    }

    // Queue gapless next track if available (local file)
    final nextIdx = queueManager.currentIndex + 1;
    if (nextIdx >= 0 && nextIdx < queueManager.queue.length) {
      final nextUri = queueManager.queue[nextIdx].sourceUri;
      if (nextUri != null &&
          nextUri.isNotEmpty &&
          !nextUri.startsWith('http://') &&
          !nextUri.startsWith('https://')) {
        final nextC = nextUri.toNativeUtf8();
        try {
          lib.queueNextFile(h, nextC);
        } finally {
          calloc.free(nextC);
        }
      }
    }

    lib.setVolume(h, queueManager.volume);
    final playRc = lib.play(h);
    if (playRc == 0) {
      clock.onTrackTransition(duration: track.duration, playing: true);
      _startTelemetryTimer();
      storage?.recordListeningHistory(track.id, 0);
      _lastError = null;
      return true;
    }
    return false;
  }

  void pause() {
    _stopTelemetryTimer();
    _native?.pause(_handle!);
    clock.setPlaying(false);
    queueManager.persistSessionNow();
  }

  void resume() {
    if (_native != null && _handle != null) {
      _native.play(_handle!);
      clock.setPlaying(true);
      _startTelemetryTimer();
    }
  }

  void _startTelemetryTimer() {
    if (_native == null || _handle == null) return;
    _telemetryTimer ??= Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => _pollNativeTelemetry(),
    );
  }

  void _stopTelemetryTimer() {
    _telemetryTimer?.cancel();
    _telemetryTimer = null;
  }

  void seek(Duration position) {
    if (_native != null && _handle != null) {
      _native.seekMs(_handle!, position.inMilliseconds);
    }
    clock.seek(position);
  }

  void setVolume(double volume) {
    queueManager.setVolume(volume);
    if (_native != null && _handle != null) {
      _native.setVolume(_handle!, queueManager.volume);
    }
  }

  /// Reads read-only PCM stereo frames for FFT/visualizers without altering playback.
  Float32List readPcmAnalysisTap({int frames = 512}) {
    final lib = _native;
    final h = _handle;
    if (lib == null || h == null || frames <= 0) {
      return Float32List(0);
    }
    final ptr = calloc<Float>(frames * 2);
    try {
      final read = lib.readPcmTap(h, ptr, frames);
      return Float32List.fromList(ptr.asTypedList(read * 2));
    } finally {
      calloc.free(ptr);
    }
  }

  /// Queries live signal path directly from the native WASAPI engine.
  SignalPath? readCurrentSignalPath() {
    final track = queueManager.currentTrack;
    final lib = _native;
    final h = _handle;
    if (track == null || lib == null || h == null) return null;

    final ptr = calloc<SbSignalPathReport>();
    try {
      lib.getSignalPath(h, ptr);
      final r = ptr.ref;
      final activeMode = r.activeMode == 1
          ? OutputMode.wasapiExclusive
          : OutputMode.wasapiShared;
      final dspBypassed = r.dspBypassed != 0;
      final resamplingActive = r.resamplingActive != 0;
      final outSr = r.outputSampleRateHz > 0 ? r.outputSampleRateHz : null;
      final outBits = r.outputBitDepth > 0 ? r.outputBitDepth : null;
      final hwConfirmed = r.hardwareConfirmedExclusive != 0;

      final status = BitPerfectVerifier.evaluate(
        sourceFormat: track.format,
        activeMode: activeMode,
        bitPerfectRequested: _bitPerfectRequested,
        dspBypassed: dspBypassed,
        resamplingActive: resamplingActive,
        outputSampleRateHz: outSr,
        outputBitDepth: outBits,
        hardwareConfirmedExclusive: hwConfirmed,
      );

      return SignalPath(
        sourceFormat: track.format,
        decoderOutputDescription: '64-bit / Native PCM',
        dspBypassed: dspBypassed,
        activeDspStages: dspBypassed
            ? const <String>[]
            : <String>[
                if (_dspConfig.preampDb.abs() > 0.05)
                  'Preamp ${_dspConfig.preampDb.toStringAsFixed(1)} dB',
                if (_dspConfig.bands.any((b) => b.enabled && b.gainDb.abs() > 0.05))
                  'Parametric EQ',
                if (_dspConfig.crossfeedEnabled) 'Crossfeed',
                if (_dspConfig.limiterEnabled) 'Limiter',
              ],
        resamplingActive: resamplingActive,
        resamplerDescription:
            resamplingActive && outSr != null ? 'WASAPI Mixer ($outSr Hz)' : null,
        outputDeviceName: NativeAudioLibrary.readCString(r.outputDeviceName, 256),
        outputMode: activeMode,
        outputSampleRateHz: outSr,
        outputBitDepth: outBits,
        bitPerfectStatus: status,
      );
    } finally {
      calloc.free(ptr);
    }
  }

  void _pollNativeTelemetry() {
    final lib = _native;
    final h = _handle;
    if (lib == null || h == null) return;
    final ptr = calloc<SbEngineTelemetry>();
    try {
      lib.getTelemetry(h, ptr);
      final t = ptr.ref;
      final wasPlaying = clock.isPlaying;
      if (t.sampleRateHz > 0) {
        clock.syncFromAudioThread(
          framesConsumed: t.framesConsumed,
          sampleRateHz: t.sampleRateHz,
          outputLatency: Duration(
            microseconds: (t.outputLatencyMs * 1000).round(),
          ),
          isPlaying: t.state == 1,
          isBuffering: t.state == 3,
        );
      }
      if (wasPlaying && t.state == 0) {
        final next = queueManager.next(automaticAdvance: true);
        if (next != null) {
          unawaited(playTrack(next));
        } else {
          _stopTelemetryTimer();
          queueManager.persistSessionNow();
        }
      }
      final err = NativeAudioLibrary.readCString(t.lastError, 256);
      if (err.isNotEmpty) _lastError = err;
    } finally {
      calloc.free(ptr);
    }
  }

  Future<String> _resolveRemoteStreamToLocalFile(Track track, String uri) async {
    final baseDir = Platform.environment['LOCALAPPDATA'] ??
        Platform.environment['HOME'] ??
        Directory.systemTemp.path;
    final cacheDir = Directory(
      '$baseDir${Platform.pathSeparator}SoundBloom${Platform.pathSeparator}stream_cache',
    );
    final safeId = track.id.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final codecLower = track.format.codec.toLowerCase();
    final fallbackExt = switch (codecLower) {
      'flac' => '.flac',
      'wav' => '.wav',
      'aac' || 'alac' || 'm4a' => '.m4a',
      'ogg' || 'opus' => '.ogg',
      _ => '.mp3',
    };
    final isLiveStream =
        track.providerId == 'radio_browser' || track.duration == Duration.zero;
    if (!isLiveStream && await cacheDir.exists()) {
      for (final ext in const ['.flac', '.mp3', '.wav', '.m4a', '.ogg']) {
        final candidate = File(
          '${cacheDir.path}${Platform.pathSeparator}$safeId$ext',
        );
        if (await candidate.exists() && await candidate.length() > 1024) {
          return candidate.path;
        }
      }
    }

    final result = await SoundBloomHttpHelper.downloadAudioToFile(
      uri,
      targetDir: cacheDir,
      baseFileName: isLiveStream ? '${safeId}_live' : safeId,
      fallbackExtension: fallbackExt,
      stopAfterBytes: isLiveStream ? 1536 * 1024 : null,
      allowHttpStream: true,
      allowLocalSelfHosted: track.providerId == 'opensubsonic',
    );
    return result.filePath;
  }

  void _persistDevicePreference() {
    final id = _selectedDeviceId;
    if (id == null || storage == null) return;
    storage!.saveDevicePreference(
      DeviceAudioPreference(
        deviceId: id,
        deviceName: id,
        wasapiExclusive: _exclusiveRequested,
        bitPerfectRequested: _bitPerfectRequested,
        preampDb: _dspConfig.preampDb,
        balance: _dspConfig.balance,
        crossfeedEnabled: _dspConfig.crossfeedEnabled,
        dspBypassed: _dspConfig.bypass,
      ),
    );
  }

  void dispose() {
    _telemetryTimer?.cancel();
    final lib = _native;
    final h = _handle;
    if (lib != null && h != null) {
      lib.destroy(h);
      _handle = null;
    }
  }
}
