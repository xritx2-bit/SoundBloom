import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

import 'src/desktop_shell.dart';
import 'src/shell_state.dart';

void main() {
  runApp(const SoundBloomApp());
}

/// Root SoundBloom desktop application.
class SoundBloomApp extends StatefulWidget {
  const SoundBloomApp({
    super.key,
    this.inMemoryStorage = false,
  });

  final bool inMemoryStorage;

  @override
  State<SoundBloomApp> createState() => _SoundBloomAppState();
}

class _SoundBloomAppState extends State<SoundBloomApp> {
  late final SoundBloomShellController _controller =
      SoundBloomShellController(inMemoryStorage: widget.inMemoryStorage);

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
        final darkTokens = themeCfg.copyWith(brightness: Brightness.dark).toGlassTokens(
              lowPowerOpaqueMode: _controller.lowPowerMode,
              reducedMotion: _controller.reducedMotion,
            );
        final lightTokens = themeCfg.copyWith(brightness: Brightness.light).toGlassTokens(
              lowPowerOpaqueMode: _controller.lowPowerMode,
              reducedMotion: _controller.reducedMotion,
            );

        return MaterialApp(
          title: 'SoundBloom — Music in its purest form',
          debugShowCheckedModeBanner: false,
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
