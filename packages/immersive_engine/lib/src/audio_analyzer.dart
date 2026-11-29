import 'dart:math' as math;
import 'dart:typed_data';

/// Real-time spectral, band-energy, and beat-onset snapshot derived strictly
/// from live decoded PCM samples.
class AudioAnalysisFrame {
  const AudioAnalysisFrame({
    required this.isLivePcmAvailable,
    required this.rms,
    required this.bassEnergy,
    required this.midEnergy,
    required this.trebleEnergy,
    required this.beatPulse,
    required this.spectrumBins,
    required this.waveform,
  });

  static const AudioAnalysisFrame unavailable = AudioAnalysisFrame(
    isLivePcmAvailable: false,
    rms: 0.0,
    bassEnergy: 0.0,
    midEnergy: 0.0,
    trebleEnergy: 0.0,
    beatPulse: 0.0,
    spectrumBins: <double>[],
    waveform: <double>[],
  );

  final bool isLivePcmAvailable;
  final double rms;
  final double bassEnergy;
  final double midEnergy;
  final double trebleEnergy;
  final double beatPulse;
  final List<double> spectrumBins;
  final List<double> waveform;
}

/// Real-time Radix-2 Cooley-Tukey FFT & energy analyzer operating on read-only PCM taps.
class AudioAnalyzer {
  AudioAnalyzer({this.fftSize = 512})
      : assert((fftSize & (fftSize - 1)) == 0 && fftSize >= 64);

  final int fftSize;
  double _prevBass = 0.0;
  double _beatDecay = 0.0;
  List<double> _smoothedBins = const <double>[];

  AudioAnalysisFrame analyzeStereoTap(
    Float32List interleavedStereo, {
    int sampleRateHz = 48000,
    int binCount = 32,
  }) {
    if (interleavedStereo.length < 4) {
      return AudioAnalysisFrame.unavailable;
    }

    final frameCount = interleavedStereo.length ~/ 2;
    final mono = Float64List(fftSize);
    double sumSq = 0.0;

    final copyCount = math.min(frameCount, fftSize);
    for (int i = 0; i < copyCount; i++) {
      final sample = 0.5 *
          (interleavedStereo[i * 2] + interleavedStereo[i * 2 + 1]);
      sumSq += sample * sample;
      // Hann window
      final w = 0.5 * (1.0 - math.cos(2.0 * math.pi * i / (fftSize - 1)));
      mono[i] = sample * w;
    }
    final rms = math.sqrt(sumSq / math.max(1, copyCount)).clamp(0.0, 1.0);

    final re = Float64List.fromList(mono);
    final im = Float64List(fftSize);
    _fftInPlace(re, im);

    final half = fftSize ~/ 2;
    final binHz = sampleRateHz / fftSize;

    double bassSum = 0.0, midSum = 0.0, trebleSum = 0.0;
    int bassN = 0, midN = 0, trebleN = 0;

    final mags = Float64List(half);
    for (int k = 1; k < half; k++) {
      final mag = math.sqrt(re[k] * re[k] + im[k] * im[k]) / (fftSize * 0.5);
      final norm = (math.log(1.0 + mag * 18.0) / math.ln10).clamp(0.0, 1.0);
      mags[k] = norm;
      final hz = k * binHz;
      if (hz <= 250.0) {
        bassSum += norm;
        bassN++;
      } else if (hz <= 4000.0) {
        midSum += norm;
        midN++;
      } else {
        trebleSum += norm;
        trebleN++;
      }
    }

    final bass = bassN > 0 ? (bassSum / bassN).clamp(0.0, 1.0) : 0.0;
    final mid = midN > 0 ? (midSum / midN).clamp(0.0, 1.0) : 0.0;
    final treble = trebleN > 0 ? (trebleSum / trebleN).clamp(0.0, 1.0) : 0.0;

    // Onset / beat detection
    final onset = (bass - _prevBass).clamp(0.0, 1.0);
    _prevBass = _prevBass * 0.8 + bass * 0.2;
    _beatDecay = math.max(_beatDecay * 0.82, onset > 0.08 ? (onset * 3.0).clamp(0.0, 1.0) : 0.0);

    // Log-spaced spectrum bins
    final bins = List<double>.filled(binCount, 0.0);
    if (_smoothedBins.length != binCount) {
      _smoothedBins = List<double>.filled(binCount, 0.0);
    }
    for (int b = 0; b < binCount; b++) {
      final f0 = 30.0 * math.pow(16000.0 / 30.0, b / binCount);
      final f1 = 30.0 * math.pow(16000.0 / 30.0, (b + 1) / binCount);
      final k0 = (f0 / binHz).floor().clamp(1, half - 1);
      final k1 = (f1 / binHz).ceil().clamp(k0 + 1, half);
      double acc = 0.0;
      for (int k = k0; k < k1; k++) {
        acc += mags[k];
      }
      final rawVal = (acc / (k1 - k0)).clamp(0.0, 1.0);
      _smoothedBins[b] = _smoothedBins[b] * 0.55 + rawVal * 0.45;
      bins[b] = _smoothedBins[b];
    }

    final waveStep = math.max(1, copyCount ~/ 64);
    final waveform = <double>[
      for (int i = 0; i < copyCount && i < 64 * waveStep; i += waveStep)
        0.5 * (interleavedStereo[i * 2] + interleavedStereo[i * 2 + 1]),
    ];

    return AudioAnalysisFrame(
      isLivePcmAvailable: true,
      rms: rms,
      bassEnergy: bass,
      midEnergy: mid,
      trebleEnergy: treble,
      beatPulse: _beatDecay,
      spectrumBins: bins,
      waveform: waveform,
    );
  }

  static void _fftInPlace(Float64List re, Float64List im) {
    final n = re.length;
    for (int i = 1, j = 0; i < n; i++) {
      int bit = n >> 1;
      for (; (j & bit) != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }

    for (int len = 2; len <= n; len <<= 1) {
      final ang = -2.0 * math.pi / len;
      final wlenRe = math.cos(ang);
      final wlenIm = math.sin(ang);
      for (int i = 0; i < n; i += len) {
        double wRe = 1.0;
        double wIm = 0.0;
        final halfLen = len >> 1;
        for (int j = 0; j < halfLen; j++) {
          final uRe = re[i + j];
          final uIm = im[i + j];
          final vRe = re[i + j + halfLen] * wRe - im[i + j + halfLen] * wIm;
          final vIm = re[i + j + halfLen] * wIm + im[i + j + halfLen] * wRe;
          re[i + j] = uRe + vRe;
          im[i + j] = uIm + vIm;
          re[i + j + halfLen] = uRe - vRe;
          im[i + j + halfLen] = uIm - vIm;
          final nextWRe = wRe * wlenRe - wIm * wlenIm;
          wIm = wRe * wlenIm + wIm * wlenRe;
          wRe = nextWRe;
        }
      }
    }
  }
}
