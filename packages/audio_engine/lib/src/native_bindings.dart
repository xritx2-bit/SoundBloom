import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

final class SbEngine extends Opaque {}

final class SbDeviceInfo extends Struct {
  @Array(256)
  external Array<Uint8> id;

  @Array(256)
  external Array<Uint8> name;

  @Int32()
  external int transportType;

  @Int32()
  external int isDefault;

  @Int32()
  external int supportsExclusive;
}

final class SbDspBand extends Struct {
  @Double()
  external double frequencyHz;

  @Double()
  external double gainDb;

  @Double()
  external double q;

  @Int32()
  external int filterType;

  @Int32()
  external int enabled;
}

final class SbDspSettings extends Struct {
  @Int32()
  external int bypass;

  @Double()
  external double preampDb;

  @Double()
  external double balance;

  @Int32()
  external int crossfeedEnabled;

  @Int32()
  external int limiterEnabled;

  @Int32()
  external int bandCount;

  @Array(32)
  external Array<SbDspBand> bands;
}

final class SbSignalPathReport extends Struct {
  @Array(32)
  external Array<Uint8> sourceCodec;

  @Int32()
  external int sourceSampleRateHz;

  @Int32()
  external int sourceBitDepth;

  @Int32()
  external int sourceChannels;

  @Int32()
  external int sourceIsLossless;

  @Array(256)
  external Array<Uint8> outputDeviceName;

  @Int32()
  external int activeMode;

  @Int32()
  external int outputSampleRateHz;

  @Int32()
  external int outputBitDepth;

  @Int32()
  external int dspBypassed;

  @Int32()
  external int resamplingActive;

  @Int32()
  external int hardwareConfirmedExclusive;

  @Int32()
  external int bitPerfectVerified;
}

final class SbEngineTelemetry extends Struct {
  @Int32()
  external int state;

  @Uint64()
  external int framesConsumed;

  @Int32()
  external int sampleRateHz;

  @Uint64()
  external int durationMs;

  @Double()
  external double outputLatencyMs;

  @Float()
  external double peakLeft;

  @Float()
  external double peakRight;

  @Array(256)
  external Array<Uint8> lastError;
}

final class SbDeviceCapabilities extends Struct {
  @Array(256)
  external Array<Uint8> id;

  @Array(256)
  external Array<Uint8> name;

  @Int32()
  external int transportType;

  @Int32()
  external int exclusiveSupported;

  @Int32()
  external int sharedMixSampleRateHz;

  @Int32()
  external int sharedMixBitDepth;

  @Array(8)
  external Array<Int32> supportedRatesHz;

  @Int32()
  external int supportedRateCount;

  @Array(4)
  external Array<Int32> supportedBitDepths;

  @Int32()
  external int supportedBitDepthCount;
}

typedef _CreateNative = Pointer<SbEngine> Function();
typedef _CreateDart = Pointer<SbEngine> Function();
typedef _DestroyNative = Void Function(Pointer<SbEngine>);
typedef _DestroyDart = void Function(Pointer<SbEngine>);
typedef _EnumDevicesNative = Int32 Function(
    Pointer<SbEngine>, Pointer<SbDeviceInfo>, Int32);
typedef _EnumDevicesDart = int Function(
    Pointer<SbEngine>, Pointer<SbDeviceInfo>, int);
typedef _ProbeCapsNative = Int32 Function(
    Pointer<SbEngine>, Pointer<Utf8>, Pointer<SbDeviceCapabilities>);
typedef _ProbeCapsDart = int Function(
    Pointer<SbEngine>, Pointer<Utf8>, Pointer<SbDeviceCapabilities>);
typedef _SetDeviceNative = Int32 Function(Pointer<SbEngine>, Pointer<Utf8>);
typedef _SetDeviceDart = int Function(Pointer<SbEngine>, Pointer<Utf8>);
typedef _SetModeNative = Int32 Function(Pointer<SbEngine>, Int32, Int32);
typedef _SetModeDart = int Function(Pointer<SbEngine>, int, int);
typedef _SetDspNative = Void Function(
    Pointer<SbEngine>, Pointer<SbDspSettings>);
typedef _SetDspDart = void Function(Pointer<SbEngine>, Pointer<SbDspSettings>);
typedef _SetVolumeNative = Void Function(Pointer<SbEngine>, Double);
typedef _SetVolumeDart = void Function(Pointer<SbEngine>, double);
typedef _OpenFileNative = Int32 Function(Pointer<SbEngine>, Pointer<Utf8>);
typedef _OpenFileDart = int Function(Pointer<SbEngine>, Pointer<Utf8>);
typedef _TransportNative = Int32 Function(Pointer<SbEngine>);
typedef _TransportDart = int Function(Pointer<SbEngine>);
typedef _SeekNative = Int32 Function(Pointer<SbEngine>, Uint64);
typedef _SeekDart = int Function(Pointer<SbEngine>, int);
typedef _GetTelemetryNative = Void Function(
    Pointer<SbEngine>, Pointer<SbEngineTelemetry>);
typedef _GetTelemetryDart = void Function(
    Pointer<SbEngine>, Pointer<SbEngineTelemetry>);
typedef _GetSignalPathNative = Void Function(
    Pointer<SbEngine>, Pointer<SbSignalPathReport>);
typedef _GetSignalPathDart = void Function(
    Pointer<SbEngine>, Pointer<SbSignalPathReport>);
typedef _ReadTapNative = Int32 Function(
    Pointer<SbEngine>, Pointer<Float>, Int32);
typedef _ReadTapDart = int Function(Pointer<SbEngine>, Pointer<Float>, int);

/// Safe `dart:ffi` wrapper around `soundbloom_audio.dll`.
class NativeAudioLibrary {
  NativeAudioLibrary._(DynamicLibrary lib)
      : create = lib.lookupFunction<_CreateNative, _CreateDart>('sb_engine_create'),
        destroy =
            lib.lookupFunction<_DestroyNative, _DestroyDart>('sb_engine_destroy'),
        enumerateDevices = lib
            .lookupFunction<_EnumDevicesNative, _EnumDevicesDart>('sb_enumerate_devices'),
        probeDeviceCapabilities = lib
            .lookupFunction<_ProbeCapsNative, _ProbeCapsDart>('sb_probe_device_capabilities'),
        setOutputDevice = lib
            .lookupFunction<_SetDeviceNative, _SetDeviceDart>('sb_set_output_device'),
        setOutputMode =
            lib.lookupFunction<_SetModeNative, _SetModeDart>('sb_set_output_mode'),
        setDspSettings =
            lib.lookupFunction<_SetDspNative, _SetDspDart>('sb_set_dsp_settings'),
        setVolume =
            lib.lookupFunction<_SetVolumeNative, _SetVolumeDart>('sb_set_volume'),
        openFile =
            lib.lookupFunction<_OpenFileNative, _OpenFileDart>('sb_open_file'),
        queueNextFile =
            lib.lookupFunction<_OpenFileNative, _OpenFileDart>('sb_queue_next_file'),
        play = lib.lookupFunction<_TransportNative, _TransportDart>('sb_play'),
        pause = lib.lookupFunction<_TransportNative, _TransportDart>('sb_pause'),
        stop = lib.lookupFunction<_TransportNative, _TransportDart>('sb_stop'),
        seekMs = lib.lookupFunction<_SeekNative, _SeekDart>('sb_seek_ms'),
        getTelemetry = lib
            .lookupFunction<_GetTelemetryNative, _GetTelemetryDart>('sb_get_telemetry'),
        getSignalPath = lib
            .lookupFunction<_GetSignalPathNative, _GetSignalPathDart>('sb_get_signal_path'),
        readPcmTap =
            lib.lookupFunction<_ReadTapNative, _ReadTapDart>('sb_read_pcm_tap');

  final _CreateDart create;
  final _DestroyDart destroy;
  final _EnumDevicesDart enumerateDevices;
  final _ProbeCapsDart probeDeviceCapabilities;
  final _SetDeviceDart setOutputDevice;
  final _SetModeDart setOutputMode;
  final _SetDspDart setDspSettings;
  final _SetVolumeDart setVolume;
  final _OpenFileDart openFile;
  final _OpenFileDart queueNextFile;
  final _TransportDart play;
  final _TransportDart pause;
  final _TransportDart stop;
  final _SeekDart seekMs;
  final _GetTelemetryDart getTelemetry;
  final _GetSignalPathDart getSignalPath;
  final _ReadTapDart readPcmTap;

  /// Attempts to locate and load `soundbloom_audio.dll` using safe explicit/app paths
  /// (never searching arbitrary working directories first to block CWD DLL preloading).
  static NativeAudioLibrary? tryLoad({String? explicitPath}) {
    if (!Platform.isWindows) return null;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      if (explicitPath != null && explicitPath.isNotEmpty) explicitPath,
      '$exeDir\\soundbloom_audio.dll',
      '${Directory.current.path}\\packages\\audio_engine\\native\\build\\Release\\soundbloom_audio.dll',
      '${Directory.current.path}\\packages\\audio_engine\\native\\build\\Debug\\soundbloom_audio.dll',
      '${Directory.current.path}\\native\\build\\Release\\soundbloom_audio.dll',
      '${Directory.current.path}\\native\\build\\Debug\\soundbloom_audio.dll',
    ];
    for (final path in candidates) {
      if (!File(path).existsSync()) continue;
      try {
        final lib = DynamicLibrary.open(path);
        return NativeAudioLibrary._(lib);
      } catch (_) {
        // Continue probing verified absolute candidate paths.
      }
    }
    return null;
  }

  static String readCString(Array<Uint8> arr, int capacity) {
    final bytes = <int>[];
    for (int i = 0; i < capacity; i++) {
      final b = arr[i];
      if (b == 0) break;
      bytes.add(b);
    }
    return String.fromCharCodes(bytes);
  }

  static void copyStringToUtf8Ptr(Pointer<Utf8> dst, int capacity, String value) {
    final encoded = value.toNativeUtf8();
    try {
      final len = encoded.length < capacity ? encoded.length : capacity - 1;
      dst.cast<Uint8>().asTypedList(capacity).setRange(
            0,
            len,
            encoded.cast<Uint8>().asTypedList(len),
          );
      dst.cast<Uint8>()[len] = 0;
    } finally {
      calloc.free(encoded);
    }
  }
}
