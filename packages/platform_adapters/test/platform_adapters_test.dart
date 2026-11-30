import 'package:playback_state/playback_state.dart';
import 'package:platform_adapters/platform_adapters.dart';
import 'package:test/test.dart';

void main() {
  test('PlatformAudioCapabilities detects current OS accurately', () {
    final caps = PlatformAudioCapabilities.detectCurrent();
    expect(caps.platform, isNotNull);
    if (caps.platform == SoundBloomPlatformKind.windows) {
      expect(caps.supportsWasapiExclusive, isTrue);
      expect(caps.supportsSystemTray, isTrue);
    }
  });

  test('AndroidMedia3Adapter invokes expected Media3 methods', () async {
    final calls = <String>[];
    final adapter = AndroidMedia3Adapter(
      invokeMethod: (method, [args]) async {
        calls.add(method);
      },
    );
    await adapter.initialize(
      config: const BackgroundPlaybackConfig(),
      onRemoteCommand: (_) {},
      onWindowStateChanged: (_) {},
      onExitRequested: () async {},
    );
    await adapter.publishMediaSession(
      const MediaSessionSnapshot(
        trackId: 't1',
        title: 'Test Track',
        artist: 'Artist',
        album: 'Album',
        duration: Duration(seconds: 120),
        position: Duration(seconds: 5),
        isPlaying: true,
        canGoNext: true,
        canGoPrevious: false,
      ),
    );
    await adapter.updateConfig(const BackgroundPlaybackConfig());
    adapter.dispose();

    expect(calls, [
      'initializeMedia3Session',
      'updateMedia3Config',
      'updateMedia3Metadata',
      'updateMedia3Config',
      'releaseMedia3Session',
    ]);
  });
}
