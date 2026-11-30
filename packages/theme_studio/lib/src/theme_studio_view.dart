import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:immersive_engine/immersive_engine.dart';

import 'sb_theme.dart';
import 'workshop_client.dart';

/// Live-preview Theme Studio for Liquid Glass, Aurora lighting, Lyric presets,
/// validated `.sbtheme` import/export, and Online Community Workshop.
class ThemeStudioView extends StatefulWidget {
  const ThemeStudioView({
    super.key,
    required this.activeTheme,
    required this.savedThemes,
    required this.onApplyTheme,
    required this.onSaveTheme,
    required this.onDeleteTheme,
    required this.onResetDefaults,
    this.workshopListings = const <WorkshopThemeListing>[],
    this.workshopBusy = false,
    this.workshopAuthEmail,
    this.workshopBackendUrl = 'http://127.0.0.1:8000',
    this.workshopStatusMessage,
    this.onRefreshWorkshop,
    this.onPublishToWorkshop,
    this.onDownloadWorkshopTheme,
    this.onWorkshopLogin,
    this.onWorkshopRegister,
    this.onWorkshopLogout,
  });

  final SoundBloomThemeConfig activeTheme;
  final List<SoundBloomThemeConfig> savedThemes;
  final ValueChanged<SoundBloomThemeConfig> onApplyTheme;
  final ValueChanged<SoundBloomThemeConfig> onSaveTheme;
  final ValueChanged<String> onDeleteTheme;
  final VoidCallback onResetDefaults;
  final List<WorkshopThemeListing> workshopListings;
  final bool workshopBusy;
  final String? workshopAuthEmail;
  final String workshopBackendUrl;
  final String? workshopStatusMessage;
  final ValueChanged<String>? onRefreshWorkshop;
  final ValueChanged<String>? onPublishToWorkshop;
  final void Function(String backendUrl, String themeId)? onDownloadWorkshopTheme;
  final Future<void> Function(
    String backendUrl,
    String email,
    String password,
    String? mfaCode,
  )? onWorkshopLogin;
  final Future<void> Function(
    String backendUrl,
    String email,
    String password,
    String displayName,
  )? onWorkshopRegister;
  final VoidCallback? onWorkshopLogout;

  @override
  State<ThemeStudioView> createState() => _ThemeStudioViewState();
}

class _ThemeStudioViewState extends State<ThemeStudioView> {
  final TextEditingController _jsonController = TextEditingController();
  late final TextEditingController _backendUrlController;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _mfaController = TextEditingController();
  final TextEditingController _workshopSearchController = TextEditingController();
  String? _message;

  @override
  void initState() {
    super.initState();
    _backendUrlController =
        TextEditingController(text: widget.workshopBackendUrl);
  }

  @override
  void dispose() {
    _jsonController.dispose();
    _backendUrlController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _displayNameController.dispose();
    _mfaController.dispose();
    _workshopSearchController.dispose();
    super.dispose();
  }

  void _exportToEditor() {
    _jsonController.text = widget.activeTheme.exportSbThemeJson();
    setState(() => _message = 'Exported active .sbtheme JSON below.');
  }

  void _importFromEditor() {
    try {
      final parsed =
          SoundBloomThemeConfig.parseSbThemeJson(_jsonController.text);
      widget.onSaveTheme(parsed);
      widget.onApplyTheme(parsed);
      setState(() => _message = 'Imported & applied "${parsed.name}".');
    } catch (e) {
      setState(() => _message = 'Validation error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = widget.activeTheme;

    return ListView(
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Theme Studio', style: theme.textTheme.headlineMedium),
                Text(
                  'Live Liquid Glass, Aurora, Lyric Presets & .sbtheme Packages',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: widget.onResetDefaults,
                  child: const Text('Reset Defaults'),
                ),
                FilledButton.tonal(
                  onPressed: () {
                    final dup = t.copyWith(
                      id: 'theme-${DateTime.now().millisecondsSinceEpoch}',
                      name: '${t.name} Copy',
                    );
                    widget.onSaveTheme(dup);
                    widget.onApplyTheme(dup);
                  },
                  child: const Text('Duplicate Theme'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final controlsCard = LiquidGlassSurface(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Liquid Glass Parameters',
                      style: theme.textTheme.titleMedium),
                  _SliderRow(
                    label: 'Glass Blur: ${t.glassBlurSigma.toStringAsFixed(0)} px',
                    value: t.glassBlurSigma,
                    min: 0,
                    max: 44,
                    onChanged: (v) =>
                        widget.onApplyTheme(t.copyWith(glassBlurSigma: v)),
                  ),
                  _SliderRow(
                    label:
                        'Glass Tint Opacity: ${(t.glassTintOpacity * 100).toStringAsFixed(0)}%',
                    value: t.glassTintOpacity,
                    min: 0.05,
                    max: 0.80,
                    onChanged: (v) =>
                        widget.onApplyTheme(t.copyWith(glassTintOpacity: v)),
                  ),
                  _SliderRow(
                    label: 'Panel Radius: ${t.panelRadius.toStringAsFixed(0)} px',
                    value: t.panelRadius,
                    min: 10,
                    max: 32,
                    onChanged: (v) =>
                        widget.onApplyTheme(t.copyWith(panelRadius: v)),
                  ),
                  const Divider(height: 24),
                  Text('Lyrics & Immersive Defaults',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      DropdownButton<LyricStylePreset>(
                        value: t.lyricPreset,
                        items: [
                          for (final p in LyricStylePreset.values)
                            DropdownMenuItem(value: p, child: Text(p.label)),
                        ],
                        onChanged: (p) {
                          if (p != null) {
                            widget.onApplyTheme(t.copyWith(lyricPreset: p));
                          }
                        },
                      ),
                      DropdownButton<VisualizerStyle>(
                        value: t.visualizerStyle,
                        items: [
                          for (final v in VisualizerStyle.values)
                            DropdownMenuItem(value: v, child: Text(v.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            widget.onApplyTheme(t.copyWith(visualizerStyle: v));
                          }
                        },
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Aurora Ambient Lighting'),
                    value: t.auroraEnabled,
                    onChanged: (v) =>
                        widget.onApplyTheme(t.copyWith(auroraEnabled: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Aurora Corner-Only Mode'),
                    value: t.auroraCornerOnly,
                    onChanged: (v) =>
                        widget.onApplyTheme(t.copyWith(auroraCornerOnly: v)),
                  ),
                  _SliderRow(
                    label:
                        'Aurora Intensity: ${(t.auroraBrightness * 100).toStringAsFixed(0)}%',
                    value: t.auroraBrightness,
                    min: 0.1,
                    max: 1.0,
                    onChanged: (v) =>
                        widget.onApplyTheme(t.copyWith(auroraBrightness: v)),
                  ),
                ],
              ),
            );

            final previewAndJson = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LiquidGlassSurface(
                  padding: const EdgeInsets.all(16),
                  blurSigma: t.glassBlurSigma,
                  tintOpacity: t.glassTintOpacity,
                  cornerRadius: t.panelRadius,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SoundBloomBrandMark(size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(t.name, style: theme.textTheme.titleMedium),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Live Glass Preview • Lyric: ${t.lyricPreset.label} • Visualizer: ${t.visualizerStyle.label}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                LiquidGlassSurface(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('.sbtheme Package Import / Export',
                          style: theme.textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: _exportToEditor,
                            child: const Text('Export .sbtheme JSON'),
                          ),
                          FilledButton(
                            onPressed: _importFromEditor,
                            child: const Text('Validate & Import'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _jsonController,
                        maxLines: 6,
                        decoration: const InputDecoration(
                          hintText: 'Paste .sbtheme JSON here...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 6),
                        Text(_message!, style: theme.textTheme.bodySmall),
                      ],
                    ],
                  ),
                ),
              ],
            );

            if (constraints.maxWidth < 720) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  previewAndJson,
                  const SizedBox(height: 14),
                  controlsCard,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: controlsCard),
                const SizedBox(width: 14),
                Expanded(flex: 5, child: previewAndJson),
              ],
            );
          },
        ),
        if (widget.onRefreshWorkshop != null) ...[
          const SizedBox(height: 16),
          LiquidGlassSurface(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Online SoundBloom Workshop',
                        style: theme.textTheme.titleMedium),
                    if (widget.workshopBusy)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 300,
                      child: TextField(
                        controller: _backendUrlController,
                        decoration: const InputDecoration(
                          isDense: true,
                          labelText: 'Workshop Backend URL',
                          hintText: 'https://workshop.soundbloom.app or http://127.0.0.1:8000',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    FilledButton.tonal(
                      onPressed: widget.workshopBusy
                          ? null
                          : () => widget.onRefreshWorkshop!(
                                _backendUrlController.text.trim(),
                              ),
                      child: const Text('Browse Workshop'),
                    ),
                    FilledButton(
                      onPressed: (widget.workshopBusy ||
                              widget.workshopAuthEmail == null ||
                              widget.onPublishToWorkshop == null)
                          ? null
                          : () => widget.onPublishToWorkshop!(
                                _backendUrlController.text.trim(),
                              ),
                      child: const Text('Publish Active Theme'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (widget.workshopAuthEmail != null)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Signed in as ${widget.workshopAuthEmail}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onWorkshopLogout,
                        child: const Text('Sign Out'),
                      ),
                    ],
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 210,
                        child: TextField(
                          controller: _emailController,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Email',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 170,
                        child: TextField(
                          controller: _passwordController,
                          obscureText: true,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Password',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 150,
                        child: TextField(
                          controller: _displayNameController,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'Display Name (Register)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: _mfaController,
                          decoration: const InputDecoration(
                            isDense: true,
                            labelText: 'MFA Code',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      FilledButton.tonal(
                        onPressed: widget.workshopBusy || widget.onWorkshopLogin == null
                            ? null
                            : () => widget.onWorkshopLogin!(
                                  _backendUrlController.text.trim(),
                                  _emailController.text,
                                  _passwordController.text,
                                  _mfaController.text,
                                ),
                        child: const Text('Sign In'),
                      ),
                      OutlinedButton(
                        onPressed:
                            widget.workshopBusy || widget.onWorkshopRegister == null
                                ? null
                                : () => widget.onWorkshopRegister!(
                                      _backendUrlController.text.trim(),
                                      _emailController.text,
                                      _passwordController.text,
                                      _displayNameController.text,
                                    ),
                        child: const Text('Register'),
                      ),
                    ],
                  ),
                if (widget.workshopStatusMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(widget.workshopStatusMessage!,
                      style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: 10),
                if (widget.workshopListings.isNotEmpty) ...[
                  TextField(
                    controller: _workshopSearchController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Search community themes or creators',
                      prefixIcon: Icon(Icons.search, size: 18),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (widget.workshopListings.isEmpty)
                  Text(
                    'Click "Browse Workshop" to load validated community .sbtheme packages.',
                    style: theme.textTheme.bodySmall,
                  )
                else
                  Column(
                    children: [
                      for (final item in widget.workshopListings.where((l) {
                        final q = _workshopSearchController.text.trim().toLowerCase();
                        if (q.isEmpty) return true;
                        return l.name.toLowerCase().contains(q) ||
                            l.author.toLowerCase().contains(q);
                      }))
                        ListTile(
                          dense: true,
                          title: Text('${item.name}  v${item.version}'),
                          subtitle: Text(
                            'by ${item.author} • ${item.downloads} downloads'
                            '${item.ratingCount > 0 ? ' • ★ ${item.ratingAvg.toStringAsFixed(1)} (${item.ratingCount})' : ''}',
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: widget.workshopBusy ||
                                    widget.onDownloadWorkshopTheme == null
                                ? null
                                : () => widget.onDownloadWorkshopTheme!(
                                      _backendUrlController.text.trim(),
                                      item.id,
                                    ),
                            child: const Text('Install'),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
