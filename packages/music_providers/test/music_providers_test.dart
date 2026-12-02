import 'package:app_core/app_core.dart';
import 'package:music_providers/music_providers.dart';
import 'package:test/test.dart';

void main() {
  test('QualityNegotiator selects highest stream up to preference without inflating quality', () {
    const variants = [
      AvailableStreamVariant(
        tier: StreamingQualityTier.dataSaver,
        uri: 'https://example.com/low.opus',
        format: AudioFormat(codec: 'OPUS', isLossless: false, bitrateKbps: 96),
      ),
      AvailableStreamVariant(
        tier: StreamingQualityTier.lossless,
        uri: 'https://example.com/cd.flac',
        format: AudioFormat(
          codec: 'FLAC',
          isLossless: true,
          sampleRateHz: 44100,
          bitDepth: 16,
        ),
      ),
    ];

    final hiResReq = QualityNegotiator.selectBestVariant(
      variants,
      StreamingQualityTier.hiResLossless,
    );
    expect(hiResReq?.tier, StreamingQualityTier.lossless);

    final saverReq = QualityNegotiator.selectBestVariant(
      variants,
      StreamingQualityTier.dataSaver,
    );
    expect(saverReq?.tier, StreamingQualityTier.dataSaver);
  });

  test('OpenSubsonicProvider builds raw FLAC stream URI with token and salt', () {
    final provider = OpenSubsonicProvider(
      serverUrl: 'https://music.example.org',
      username: 'listener',
      password: 'secret',
    );
    final uri = provider.buildStreamUri('song-42');
    expect(uri.path, '/rest/stream');
    expect(uri.queryParameters['format'], 'raw');
    expect(uri.queryParameters['id'], 'song-42');
    expect(uri.queryParameters['t'], isNotEmpty);
    expect(uri.queryParameters['s'], isNotEmpty);

    // Reject metadata SSRF and embedded userinfo in OpenSubsonic serverUrl
    final evilProvider = OpenSubsonicProvider(
      serverUrl: 'http://169.254.169.254/latest',
      username: 'u',
      password: 'p',
    );
    expect(
      () => evilProvider.buildStreamUri('1'),
      throwsA(isA<SecurityValidationException>()),
    );
  });

  test('InternetArchiveCatalogProvider and JamendoCatalogProvider enforce HTTPS/SSRF rules', () async {
    final iaEvil = InternetArchiveCatalogProvider(baseUrl: 'http://127.0.0.1:8080');
    final iaRes = await iaEvil.search('symphony');
    expect(iaRes.tracks, isEmpty);
    expect(iaRes.error, isNotNull);

    final jamNoKey = JamendoCatalogProvider(clientId: '');
    final jamEmpty = await jamNoKey.search('ambient');
    expect(jamEmpty.tracks, isEmpty);
    expect(jamEmpty.error, isNull);

    final jamEvil = JamendoCatalogProvider(
      clientId: 'test',
      apiBase: 'http://169.254.169.254',
    );
    final jamRes = await jamEvil.search('ambient');
    expect(jamRes.tracks, isEmpty);
    expect(jamRes.error, isNotNull);
  });

  test('Provider capability flags and Internet Archive rights checks remain honest', () {
    final radio = RadioBrowserProvider();
    expect(radio.capabilities.supportsLiveRadio, isTrue);
    expect(radio.capabilities.supportsFullTrackPlayback, isFalse);
    expect(radio.capabilities.supportsLosslessStreaming, isFalse);
    expect(radio.capabilities.supportsSeeking, isFalse);
    expect(radio.capabilities.supportsOfflineDownloads, isFalse);

    final audius = AudiusCatalogProvider();
    expect(audius.capabilities.supportsFullTrackPlayback, isTrue);
    expect(audius.capabilities.supportsLosslessStreaming, isFalse);
    expect(audius.capabilities.supportsAudioAnalysis, isFalse);

    expect(
      InternetArchiveCatalogProvider.isOpenLicenseDoc({
        'identifier': 'open-concert',
        'collection': ['etree', 'audio'],
      }),
      isTrue,
    );
    expect(
      InternetArchiveCatalogProvider.isOpenLicenseDoc({
        'identifier': 'cc-track',
        'licenseurl': 'https://creativecommons.org/licenses/by/4.0/',
      }),
      isTrue,
    );
    expect(
      InternetArchiveCatalogProvider.isOpenLicenseDoc({
        'identifier': 'restricted-album',
        'access-restricted-item': 'true',
        'licenseurl': 'https://creativecommons.org/licenses/by/4.0/',
      }),
      isFalse,
    );
    expect(
      InternetArchiveCatalogProvider.isOpenLicenseDoc({
        'identifier': 'unlicensed-upload',
        'collection': ['audio'],
      }),
      isFalse,
    );
  });
}
