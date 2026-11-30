import 'dart:io';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:playback_state/playback_state.dart';

import 'src/desktop_shell.dart';
import 'src/shell_state.dart';

void main(List<String> args) {
  final audioArgs = args
      .where((a) => !a.startsWith('-') && File(a).existsSync())
      .toList(growable: false);
  runApp(SoundBloomApp(initialAudioPaths: audioArgs));
}

/// Root SoundBloom desktop application.
class SoundBloomApp extends StatefulWidget {
  const SoundBloomApp({
    super.key,
    this.inMemoryStorage = false,
    this.backgroundAdapter,
    this.initialAudioPaths = const <String>[],
  });

  final bool inMemoryStorage;
  final PlatformBackgroundAdapter? backgroundAdapter;
  final List<String> initialAudioPaths;

  @override
  State<SoundBloomApp> createState() => _SoundBloomAppState();
}

class _SoundBloomAppState extends State<SoundBloomApp> {
  late final SoundBloomShellController _controller =
      SoundBloomShellController(
    inMemoryStorage: widget.inMemoryStorage,
    backgroundAdapter: widget.backgroundAdapter,
    initialAudioPaths: widget.initialAudioPaths,
  );
  bool _lastSuspended = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final themeCfg = _controller.activeTheme;
        final suspendOpaque = _controller.effectiveLowPowerMode;
        final suspendMotion =
            _controller.reducedMotion || _controller.isVisualRenderingSuspended;
        final instantTransition = suspendMotion || _lastSuspended;
        _lastSuspended = suspendMotion;
        final darkTokens = themeCfg.copyWith(brightness: Brightness.dark).toGlassTokens(
              lowPowerOpaqueMode: suspendOpaque,
              reducedMotion: suspendMotion,
            );
        final lightTokens = themeCfg.copyWith(brightness: Brightness.light).toGlassTokens(
              lowPowerOpaqueMode: suspendOpaque,
              reducedMotion: suspendMotion,
            );

        return MaterialApp(
          title: 'SoundBloom — Music in its purest form',
          debugShowCheckedModeBanner: false,
          themeAnimationDuration:
              instantTransition ? Duration.zero : const Duration(milliseconds: 180),
          themeMode: _controller.brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          theme: SoundBloomTheme.build(
            brightness: Brightness.light,
            tokens: lightTokens,
          ),
          darkTheme: SoundBloomTheme.build(
            brightness: Brightness.dark,
            tokens: darkTokens,
          ),
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(_controller.textScale),
                highContrast: _controller.highContrast || mq.highContrast,
              ),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: SoundBloomDesktopShell(controller: _controller),
        );
      },
    );
  }
}
