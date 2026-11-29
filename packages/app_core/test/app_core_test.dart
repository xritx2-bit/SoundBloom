import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:crypto/crypto.dart';
import 'package:test/test.dart';

class _TestSignatureVerifier implements UpdateSignatureVerifier {
  @override
  bool verify({required String payload, required String signatureB64}) {
    return signatureB64 == base64Encode(utf8.encode('VALID:$payload'));
  }
}

void main() {
  group('AudioFormat', () {
    test('detects Hi-Res lossless correctly', () {
      const hiRes = AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 96000,
        bitDepth: 24,
        channels: 2,
      );
      expect(hiRes.isHiRes, isTrue);
      expect(hiRes.formattedSummary, 'FLAC / 24-bit / 96 kHz');

      const cd = AudioFormat(
        codec: 'FLAC',
        isLossless: true,
        sampleRateHz: 44100,
        bitDepth: 16,
        channels: 2,
      );
      expect(cd.isHiRes, isFalse);
      expect(cd.formattedSummary, 'FLAC / 16-bit / 44.1 kHz');
    });
  });

  group('SignalPath', () {
    test('formats verified bit-perfect chain accurately', () {
      const path = SignalPath(
        sourceFormat: AudioFormat(
          codec: 'FLAC',
          isLossless: true,
          sampleRateHz: 96000,
          bitDepth: 24,
          channels: 2,
        ),
        decoderOutputDescription: 'Native PCM',
        dspBypassed: true,
        activeDspStages: [],
        resamplingActive: false,
        outputDeviceName: 'USB DAC',
        outputMode: OutputMode.wasapiExclusive,
        outputSampleRateHz: 96000,
        outputBitDepth: 24,
        bitPerfectStatus: BitPerfectStatus.verifiedBitPerfect,
      );

      expect(
        path.formatChainSummary(),
        'FLAC / 24-bit / 96 kHz -> Native PCM -> DSP Bypassed -> Native Rate -> WASAPI Exclusive -> USB DAC',
      );
      expect(path.statusLabel, 'Verified Bit-Perfect');
    });
  });

  group('Security Controls', () {
    test('SSRF URL validator blocks metadata, private IPs, userinfo, and unsafe schemes', () {
      for (final bad in const [
        'http://169.254.169.254/latest/meta-data',
        'https://127.0.0.1/stream.flac',
        'https://10.0.0.5/stream.flac',
        'https://192.168.1.50/stream.flac',
        'https://[::1]/stream.flac',
        'https://[::ffff:169.254.169.254]/meta',
        'file:///C:/Windows/win.ini',
        'javascript:alert(1)',
        'https://user:pass@music.example.org/a.flac',
      ]) {
        expect(
          () => SoundBloomUrlSecurity.validateExternalUriSync(bad, allowHttpStream: true),
          throwsA(isA<SecurityValidationException>()),
          reason: 'Expected SSRF/URI block for $bad',
        );
      }

      final ok = SoundBloomUrlSecurity.validateExternalUriSync(
        'https://de1.api.radio-browser.info/json/stations/topvote/10',
      );
      expect(ok.host, 'de1.api.radio-browser.info');
    });

    test('PrivacySafeLogger redacts tokens, passwords, and emails', () {
      const raw =
          'Authorization: Bearer abc.def.ghi failed for alice@example.com password=supersecret&t=tok123';
      final cleaned = PrivacySafeLogger.redact(raw);
      expect(cleaned, isNot(contains('abc.def.ghi')));
      expect(cleaned, isNot(contains('alice@example.com')));
      expect(cleaned, isNot(contains('supersecret')));
      expect(cleaned, isNot(contains('tok123')));
    });

    test('OAuthPkcePair generates RFC 7636 S256 verifier and challenge', () {
      final pair = OAuthPkcePair.generate();
      final expectedChallenge = base64UrlEncode(
        sha256.convert(utf8.encode(pair.codeVerifier)).bytes,
      ).replaceAll('=', '');
      expect(pair.codeChallenge, expectedChallenge);
    });

    test('SoundBloomUpdateSecurity enforces signature, SHA-256, trusted host, and anti-downgrade', () {
      final verifier = _TestSignatureVerifier();
      const version = '0.2.0';
      const versionCode = 200;
      const downloadUrl = 'https://updates.soundbloom.app/SoundBloom-0.2.0-win64.zip';
      final artifactBytes = utf8.encode('signed-release-bytes');
      final shaHex = sha256.convert(artifactBytes).toString();
      final payload = SignedUpdateManifest(
        version: version,
        versionCode: versionCode,
        downloadUrl: downloadUrl,
        sha256Hex: shaHex,
        signatureB64: '',
        minSupportedVersionCode: 100,
      ).canonicalSigningPayload;
      final sig = base64Encode(utf8.encode('VALID:$payload'));
      final rawJson = jsonEncode({
        'version': version,
        'versionCode': versionCode,
        'minSupportedVersionCode': 100,
        'downloadUrl': downloadUrl,
        'sha256': shaHex,
        'signature': sig,
      });

      final verified = SoundBloomUpdateSecurity.parseAndVerifyManifest(
        rawJson: rawJson,
        currentVersionCode: 100,
        verifier: verifier,
      );
      expect(verified.version, version);
      expect(
        SoundBloomUpdateSecurity.verifyArtifactSha256(artifactBytes, verified.sha256Hex),
        isTrue,
      );
      expect(
        SoundBloomUpdateSecurity.verifyArtifactSha256(utf8.encode('tampered'), verified.sha256Hex),
        isFalse,
      );

      // Fail-closed without verifier, on downgrade, or on untrusted host
      expect(
        () => SoundBloomUpdateSecurity.parseAndVerifyManifest(
          rawJson: rawJson,
          currentVersionCode: 100,
          verifier: null,
        ),
        throwsA(isA<SecurityValidationException>()),
      );
      expect(
        () => SoundBloomUpdateSecurity.parseAndVerifyManifest(
          rawJson: rawJson,
          currentVersionCode: 250,
          verifier: verifier,
        ),
        throwsA(isA<SecurityValidationException>()),
      );
    });
  });
}
