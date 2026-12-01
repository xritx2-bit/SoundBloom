import 'dart:math' as math;
import 'dart:typed_data';

import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:immersive_engine/immersive_engine.dart';

import 'sb_theme.dart';
import 'workshop_client.dart';

/// Redesigned Basic + Collapsed Advanced Theme Studio with non-destructive
/// draft preview, Undo/Redo, `.sbtheme` import/export, and Theme Workshop.
class ThemeStudioView extends StatefulWidget {
  const ThemeStudioView({
    super.key,
    required this.activeTheme,
    required this.savedThemes,
    required this.onApplyTheme,
    required this.onSaveTheme,
    required this.onDeleteTheme,
    required this.onResetDefaults,
    this.initialDraft,
    this.onSaveDraft,
    this.workshopListings = const <WorkshopThemeListing>[],
    this.workshopBusy = false,
    this.workshopAuthEmail,
    this.workshopBackendUrl = 'http://127.0.0.1:8000',
    this.workshopStatusMessage,
    this.favoriteThemeIds = const <String>{},
    this.followedCreatorIds = const <String>{},
    this.onToggleFavoriteTheme,
    this.onToggleFollowCreator,
    this.onRefreshWorkshop,
    this.onPublishToWorkshop,
    this.onDownloadWorkshopTheme,
    this.onSubmitReview,
    this.onReportTheme,
    this.onWorkshopLogin,
    this.onWorkshopRegister,
    this.onWorkshopLogout,
    this.onImportThemeFile,
    this.onExportThemeFile,
  });

  final SoundBloomThemeConfig activeTheme;
  final List<SoundBloomThemeConfig> savedThemes;
  final ValueChanged<SoundBloomThemeConfig> onApplyTheme;
  final ValueChanged<SoundBloomThemeConfig> onSaveTheme;
  final ValueChanged<String> onDeleteTheme;
  final VoidCallback onResetDefaults;
  final SoundBloomThemeConfig? initialDraft;
  final ValueChanged<SoundBloomThemeConfig?>? onSaveDraft;
  final List<WorkshopThemeListing> workshopListings;
  final bool workshopBusy;
  final String? workshopAuthEmail;
  final String workshopBackendUrl;
  final String? workshopStatusMessage;
  final Set<String> favoriteThemeIds;
  final Set<String> followedCreatorIds;
  final ValueChanged<String>? onToggleFavoriteTheme;
  final void Function(String authorId, String authorName)? onToggleFollowCreator;
  final ValueChanged<String>? onRefreshWorkshop;
  final ValueChanged<String>? onPublishToWorkshop;
  final void Function(String backendUrl, String themeId)? onDownloadWorkshopTheme;
  final Future<void> Function(
    String backendUrl,
    String themeId,
    int rating,
    String comment,
  )? onSubmitReview;
  final Future<void> Function(
    String backendUrl,
    String themeId,
    String reason,
  )? onReportTheme;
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
  final Future<String?> Function()? onImportThemeFile;
  final Future<void> Function(SoundBloomThemeConfig)? onExportThemeFile;

  @override
  State<ThemeStudioView> createState() => _ThemeStudioViewState();
}

class _ThemeStudioViewState extends State<ThemeStudioView> {
  late SoundBloomThemeConfig _draft;
  final List<SoundBloomThemeConfig> _undoStack = <SoundBloomThemeConfig>[];
  final List<SoundBloomThemeConfig> _redoStack = <SoundBloomThemeConfig>[];

  int _previewTab = 0; // 0=Now Playing, 1=Home, 2=Library, 3=Effects, 4=Lyrics
  String _workshopCategory = 'All';
  String _workshopSort = 'recent';
  bool _publishOwnershipConfirmed = false;

  final TextEditingController _jsonController = TextEditingController();
  late final TextEditingController _backendUrlController;
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _mfaController = TextEditingController();
  final TextEditingController _workshopSearchController = TextEditingController();
  final TextEditingController _publishDescController = TextEditingController();
  String? _message;

  static final ParsedLyrics _sampleLyrics = LyricsParser.parseAuto(
    '[00:00.00]<00:00.00>Soft <00:00.80>morning <00:01.60>light\n'
    '[00:03.00]Music in its purest form\n'
    '[00:06.00]Clean typography & motion',
  );

  static final AudioAnalysisFrame _sampleAnalysis = _buildSampleAnalysis();

  static AudioAnalysisFrame _buildSampleAnalysis() {
    final analyzer = AudioAnalyzer(fftSize: 256);
    final pcm = Float32List(256 * 2);
    for (int i = 0; i < 256; i++) {
      final v = 0.55 * math.sin(2 * math.pi * 120 * i / 48000);
      pcm[i * 2] = v;
      pcm[i * 2 + 1] = v;
    }
    return analyzer.analyzeStereoTap(pcm);
  }

  @override
  void initState() {
    super.initState();
    _draft = widget.initialDraft ?? widget.activeTheme;
    _backendUrlController =
        TextEditingController(text: widget.workshopBackendUrl);
  }

  @override
  void didUpdateWidget(covariant ThemeStudioView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTheme.id != widget.activeTheme.id &&
        _undoStack.isEmpty) {
      _draft = widget.activeTheme;
    }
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
    _publishDescController.dispose();
    super.dispose();
  }

  void _updateDraft(SoundBloomThemeConfig next) {
    setState(() {
      _undoStack.add(_draft);
      if (_undoStack.length > 30) _undoStack.removeAt(0);
      _redoStack.clear();
      _draft = next;
    });
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _redoStack.add(_draft);
      _draft = _undoStack.removeLast();
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    setState(() {
      _undoStack.add(_draft);
      _draft = _redoStack.removeLast();
    });
  }

  void _applyDraft() {
    widget.onApplyTheme(_draft);
    widget.onSaveDraft?.call(null);
    setState(() {
      _undoStack.clear();
      _redoStack.clear();
      _message = 'Applied "${_draft.name}".';
    });
  }

  void _discardChanges() {
    setState(() {
      _undoStack.clear();
      _redoStack.clear();
      _draft = widget.activeTheme;
      _message = 'Discarded unsaved changes.';
    });
    widget.onSaveDraft?.call(null);
  }

  Future<void> _saveCustomDialog() async {
    final nameCtrl = TextEditingController(text: _draft.name);
    final savedName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Custom Theme'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Theme name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(nameCtrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (savedName == null || savedName.isEmpty) return;
    final isBuiltIn = SoundBloomThemeConfig.builtInThemes
        .any((b) => b.id == _draft.id);
    final custom = _draft.copyWith(
      id: isBuiltIn
          ? 'custom-${DateTime.now().millisecondsSinceEpoch}'
          : _draft.id,
      name: savedName,
      author: widget.workshopAuthEmail ?? 'Local User',
    );
    setState(() {
      _draft = custom;
      _undoStack.clear();
      _redoStack.clear();
      _message = 'Saved "${custom.name}".';
    });
    widget.onSaveTheme(custom);
    widget.onApplyTheme(custom);
    widget.onSaveDraft?.call(null);
  }

  Future<void> _renameThemeDialog() async {
    final nameCtrl = TextEditingController(text: _draft.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Theme'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Theme name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(nameCtrl.text.trim()),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    if (newName != null && newName.isNotEmpty) {
      _updateDraft(_draft.copyWith(name: newName));
    }
  }

  void _exportToEditor() {
    _jsonController.text = _draft.exportSbThemeJson();
    setState(() => _message = 'Exported "${_draft.name}" .sbtheme JSON.');
  }

  void _importFromEditor() {
    try {
      final parsed = SoundBloomThemeConfig.parseSbThemeJson(_jsonController.text);
      setState(() {
        _draft = parsed;
        _undoStack.clear();
        _redoStack.clear();
        _message = 'Validated "${parsed.name}". Click Apply to activate.';
      });
    } catch (e) {
      setState(() => _message = 'Invalid theme JSON: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>() ??
        SoundBloomGlassTokens.softLight();
    final hasUnsaved = _undoStack.isNotEmpty || _draft.exportSbThemeJson() != widget.activeTheme.exportSbThemeJson();

    return ListView(
      children: [
        // Top Header + Primary Lifecycle Controls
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
                  'Customize appearance, visual effects, artwork motion, and lyrics.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                IconButton(
                  tooltip: 'Undo',
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  icon: const Icon(Icons.undo, size: 19),
                ),
                IconButton(
                  tooltip: 'Redo',
                  onPressed: _redoStack.isEmpty ? null : _redo,
                  icon: const Icon(Icons.redo, size: 19),
                ),
                if (hasUnsaved)
                  TextButton(
                    onPressed: _discardChanges,
                    child: const Text('Discard'),
                  ),
                OutlinedButton(
                  onPressed: widget.onSaveDraft == null
                      ? null
                      : () {
                          widget.onSaveDraft!(_draft);
                          setState(() => _message = 'Draft saved locally.');
                        },
                  child: const Text('Save Draft'),
                ),
                OutlinedButton(
                  onPressed: _saveCustomDialog,
                  child: const Text('Save Custom'),
                ),
                FilledButton(
                  onPressed: _applyDraft,
                  child: const Text('Apply'),
                ),
              ],
            ),
          ],
        ),

        if (_message != null) ...[
          const SizedBox(height: 10),
          LiquidGlassSurface(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            cornerRadius: 12,
            child: Row(
              children: [
                Expanded(child: Text(_message!, style: theme.textTheme.bodySmall)),
                IconButton(
                  onPressed: () => setState(() => _message = null),
                  icon: const Icon(Icons.close, size: 16),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final controls = _buildEditorColumn(theme, tokens);
            final preview = _buildPreviewPanel(theme);
            if (constraints.maxWidth < 760) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  preview,
                  const SizedBox(height: 16),
                  controls,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: controls),
                const SizedBox(width: 16),
                Expanded(flex: 5, child: preview),
              ],
            );
          },
        ),

        const SizedBox(height: 18),
        _buildSavedThemesSection(theme),

        const SizedBox(height: 18),
        _buildImportExportSection(theme),

        const SizedBox(height: 18),
        _buildWorkshopSection(theme, tokens),
      ],
    );
  }

  Widget _buildEditorColumn(ThemeData theme, SoundBloomGlassTokens tokens) {
    final t = _draft;
    return LiquidGlassSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Editing: ${t.name}', style: theme.textTheme.titleMedium),
              ),
              TextButton(onPressed: _renameThemeDialog, child: const Text('Rename')),
              TextButton(
                onPressed: () {
                  final base = SoundBloomThemeConfig.forBuiltInPreset(t.preset);
                  _updateDraft(base.copyWith(id: t.id, name: base.name));
                },
                child: const Text('Reset Theme'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('Built-In Base Theme', style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in BuiltInThemePreset.values)
                ChoiceChip(
                  label: Text(preset.label),
                  selected: t.preset == preset,
                  onSelected: (_) {
                    final next = SoundBloomThemeConfig.forBuiltInPreset(
                      preset,
                      systemBrightness: t.brightness,
                    );
                    _updateDraft(
                      next.copyWith(
                        nowPlayingLayout: t.nowPlayingLayout,
                        visualEffect: t.visualEffect,
                        artworkEffect: t.artworkEffect,
                        lyricPreset: t.lyricPreset,
                      ),
                    );
                  },
                ),
            ],
          ),

          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (t.preset == BuiltInThemePreset.liquidGlass)
                SegmentedButton<Brightness>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: Brightness.light, label: Text('Light')),
                    ButtonSegment(value: Brightness.dark, label: Text('Dark')),
                  ],
                  selected: {t.brightness},
                  onSelectionChanged: (s) {
                    if (s.isNotEmpty) {
                      final next = SoundBloomThemeConfig.forBuiltInPreset(
                        BuiltInThemePreset.liquidGlass,
                        systemBrightness: s.first,
                      );
                      _updateDraft(t.copyWith(
                        brightness: next.brightness,
                        backgroundHex: next.backgroundHex,
                        secondaryBackgroundHex: next.secondaryBackgroundHex,
                        surfaceHex: next.surfaceHex,
                        primaryTextHex: next.primaryTextHex,
                        secondaryTextHex: next.secondaryTextHex,
                      ));
                    }
                  },
                ),
              DropdownButton<String?>(
                value: t.fontFamily,
                hint: const Text('Font'),
                items: const [
                  DropdownMenuItem(value: null, child: Text('Default Sans')),
                  DropdownMenuItem(value: 'Georgia', child: Text('Editorial Serif')),
                  DropdownMenuItem(value: 'monospace', child: Text('Monospace')),
                ],
                onChanged: (v) => _updateDraft(
                  v == null
                      ? t.copyWith(clearFontFamily: true)
                      : t.copyWith(fontFamily: v),
                ),
              ),
              DropdownButton<ArtworkShape>(
                value: t.artworkShape,
                items: [
                  for (final s in ArtworkShape.values)
                    DropdownMenuItem(value: s, child: Text('Art: ${s.label}')),
                ],
                onChanged: (s) {
                  if (s != null) _updateDraft(t.copyWith(artworkShape: s));
                },
              ),
            ],
          ),

          const SizedBox(height: 12),
          Text('Accent Palette', style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          _ColorSwatchRow(
            selectedHex: t.accentHex,
            colors: const [
              0xFF789A88,
              0xFF38BDF8,
              0xFF8B5CF6,
              0xFFE07A5F,
              0xFFD97706,
              0xFF2563EB,
              0xFF10B981,
              0xFFEC4899,
            ],
            onSelected: (hex) => _updateDraft(t.copyWith(accentHex: hex)),
          ),

          if (t.preset != BuiltInThemePreset.amoled) ...[
            const SizedBox(height: 10),
            Text('Background Tone', style: theme.textTheme.bodySmall),
            const SizedBox(height: 6),
            _ColorSwatchRow(
              selectedHex: t.backgroundHex,
              colors: t.brightness == Brightness.light
                  ? const [0xFFF7F6F2, 0xFFF3EFE8, 0xFFEEF2F6, 0xFFF6F2F4]
                  : const [0xFF121212, 0xFF0B111E, 0xFF16131D, 0xFF101815],
              onSelected: (hex) => _updateDraft(t.copyWith(backgroundHex: hex)),
            ),
          ],

          const SizedBox(height: 12),
          _SliderRow(
            label: 'Corner Roundness: ${t.panelRadius.toStringAsFixed(0)} px',
            value: t.panelRadius,
            min: 8,
            max: 28,
            onChanged: (v) => _updateDraft(t.copyWith(panelRadius: v)),
          ),
          _SliderRow(
            label: 'Font Scale: ${(t.fontSizeScale * 100).toStringAsFixed(0)}%',
            value: t.fontSizeScale,
            min: 0.85,
            max: 1.35,
            onChanged: (v) => _updateDraft(t.copyWith(fontSizeScale: v)),
          ),

          const Divider(height: 22),
          Text('Player, Effects & Lyrics', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 220,
                child: DropdownButton<NowPlayingLayout>(
                  isExpanded: true,
                  value: t.nowPlayingLayout,
                  items: [
                    for (final l in NowPlayingLayout.values)
                      DropdownMenuItem(
                        value: l,
                        child: Text(
                          'Layout: ${l.label}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (l) {
                    if (l != null) _updateDraft(t.copyWith(nowPlayingLayout: l));
                  },
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButton<MusicReactiveEffect>(
                  isExpanded: true,
                  value: t.visualEffect,
                  items: [
                    for (final e in MusicReactiveEffect.values)
                      DropdownMenuItem(
                        value: e,
                        child: Text(
                          'Effect: ${e.label}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (e) {
                    if (e != null) _updateDraft(t.copyWith(visualEffect: e));
                  },
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButton<ArtworkEffect>(
                  isExpanded: true,
                  value: t.artworkEffect,
                  items: [
                    for (final a in ArtworkEffect.values)
                      DropdownMenuItem(
                        value: a,
                        child: Text(
                          'Artwork: ${a.label}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (a) {
                    if (a != null) _updateDraft(t.copyWith(artworkEffect: a));
                  },
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButton<LyricStylePreset>(
                  isExpanded: true,
                  value: t.lyricPreset,
                  items: [
                    for (final p in LyricStylePreset.values)
                      DropdownMenuItem(
                        value: p,
                        child: Text(
                          'Lyrics: ${p.label}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (p) {
                    if (p != null) _updateDraft(t.copyWith(lyricPreset: p));
                  },
                ),
              ),
            ],
          ),

          if (t.visualEffect != MusicReactiveEffect.off)
            _SliderRow(
              label:
                  'Effect Intensity: ${(t.effectIntensity * 100).toStringAsFixed(0)}%',
              value: t.effectIntensity,
              min: 0.2,
              max: 1.4,
              onChanged: (v) => _updateDraft(t.copyWith(effectIntensity: v)),
            ),
          if (t.artworkEffect != ArtworkEffect.off)
            _SliderRow(
              label:
                  'Artwork Effect Intensity: ${(t.artworkAnimationIntensity * 100).toStringAsFixed(0)}%',
              value: t.artworkAnimationIntensity,
              min: 0.2,
              max: 1.4,
              onChanged: (v) =>
                  _updateDraft(t.copyWith(artworkAnimationIntensity: v)),
            ),

          const SizedBox(height: 8),
          // Advanced Mode — Collapsed by default & strictly hides unsupported options
          ExpansionTile(
            title: const Text('Advanced customization'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(top: 6),
            children: [
              if (t.preset == BuiltInThemePreset.liquidGlass) ...[
                _SliderRow(
                  label: 'Glass Blur: ${t.glassBlurSigma.toStringAsFixed(0)} px',
                  value: t.glassBlurSigma,
                  min: 0,
                  max: 32,
                  onChanged: (v) => _updateDraft(t.copyWith(glassBlurSigma: v)),
                ),
                _SliderRow(
                  label:
                      'Card Transparency: ${(t.glassTintOpacity * 100).toStringAsFixed(0)}%',
                  value: t.glassTintOpacity,
                  min: 0.08,
                  max: 0.85,
                  onChanged: (v) => _updateDraft(t.copyWith(glassTintOpacity: v)),
                ),
              ],
              if (t.visualEffect != MusicReactiveEffect.off) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Match Album Artwork Colors'),
                  value: t.useArtworkColors,
                  onChanged: (v) => _updateDraft(t.copyWith(useArtworkColors: v)),
                ),
                _SliderRow(
                  label: 'Effect Opacity: ${(t.effectOpacity * 100).toStringAsFixed(0)}%',
                  value: t.effectOpacity,
                  min: 0.15,
                  max: 1.0,
                  onChanged: (v) => _updateDraft(t.copyWith(effectOpacity: v)),
                ),
                _SliderRow(
                  label: 'Effect Speed: ${t.effectSpeed.toStringAsFixed(1)}x',
                  value: t.effectSpeed,
                  min: 0.3,
                  max: 2.0,
                  onChanged: (v) => _updateDraft(t.copyWith(effectSpeed: v)),
                ),
                _SliderRow(
                  label:
                      'Audio Sensitivity: ${(t.effectSensitivity * 100).toStringAsFixed(0)}%',
                  value: t.effectSensitivity,
                  min: 0.4,
                  max: 2.0,
                  onChanged: (v) => _updateDraft(t.copyWith(effectSensitivity: v)),
                ),
              ],
              if (t.visualEffect == MusicReactiveEffect.pulseRing) ...[
                _SliderRow(
                  label: 'Ring Thickness: ${t.ringThickness.toStringAsFixed(1)} px',
                  value: t.ringThickness,
                  min: 1.5,
                  max: 8.0,
                  onChanged: (v) => _updateDraft(t.copyWith(ringThickness: v)),
                ),
                _SliderRow(
                  label: 'Ring Radius: ${(t.ringRadiusFactor * 100).toStringAsFixed(0)}%',
                  value: t.ringRadiusFactor,
                  min: 0.55,
                  max: 0.95,
                  onChanged: (v) => _updateDraft(t.copyWith(ringRadiusFactor: v)),
                ),
              ],
              if (t.visualEffect == MusicReactiveEffect.waveform) ...[
                _SliderRow(
                  label: 'Line Thickness: ${t.waveformThickness.toStringAsFixed(1)} px',
                  value: t.waveformThickness,
                  min: 1.5,
                  max: 6.0,
                  onChanged: (v) => _updateDraft(t.copyWith(waveformThickness: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mirrored Waveform'),
                  value: t.waveformMirrored,
                  onChanged: (v) => _updateDraft(t.copyWith(waveformMirrored: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Filled Waveform'),
                  value: t.waveformFilled,
                  onChanged: (v) => _updateDraft(t.copyWith(waveformFilled: v)),
                ),
              ],
              if (t.visualEffect == MusicReactiveEffect.silkFlow)
                _SliderRow(
                  label: 'Silk Ribbons: ${t.silkRibbonCount}',
                  value: t.silkRibbonCount.toDouble(),
                  min: 2,
                  max: 6,
                  divisions: 4,
                  onChanged: (v) =>
                      _updateDraft(t.copyWith(silkRibbonCount: v.round())),
                ),
              if (t.visualEffect == MusicReactiveEffect.ripple) ...[
                _SliderRow(
                  label: 'Max Ripples: ${t.rippleMaxCount}',
                  value: t.rippleMaxCount.toDouble(),
                  min: 2,
                  max: 8,
                  divisions: 6,
                  onChanged: (v) =>
                      _updateDraft(t.copyWith(rippleMaxCount: v.round())),
                ),
                _SliderRow(
                  label: 'Ripple Thickness: ${t.rippleThickness.toStringAsFixed(1)} px',
                  value: t.rippleThickness,
                  min: 1.5,
                  max: 6.0,
                  onChanged: (v) => _updateDraft(t.copyWith(rippleThickness: v)),
                ),
              ],
              if (t.artworkEffect == ArtworkEffect.floatingArtwork)
                _SliderRow(
                  label:
                      'Floating Distance: ${t.artworkFloatingDistance.toStringAsFixed(0)} px',
                  value: t.artworkFloatingDistance,
                  min: 2,
                  max: 14,
                  onChanged: (v) =>
                      _updateDraft(t.copyWith(artworkFloatingDistance: v)),
                ),
              _SliderRow(
                label: 'Lyrics Text Size: ${(t.lyricFontScale * 100).toStringAsFixed(0)}%',
                value: t.lyricFontScale,
                min: 0.75,
                max: 1.5,
                onChanged: (v) => _updateDraft(t.copyWith(lyricFontScale: v)),
              ),
              _SliderRow(
                label: 'Lyrics Spacing: ${t.lyricLineSpacing.toStringAsFixed(0)} px',
                value: t.lyricLineSpacing,
                min: 6,
                max: 24,
                onChanged: (v) => _updateDraft(t.copyWith(lyricLineSpacing: v)),
              ),
              DropdownButton<TextAlign>(
                value: t.lyricAlignment,
                items: const [
                  DropdownMenuItem(value: TextAlign.left, child: Text('Align: Left')),
                  DropdownMenuItem(value: TextAlign.center, child: Text('Align: Center')),
                  DropdownMenuItem(value: TextAlign.right, child: Text('Align: Right')),
                ],
                onChanged: (a) {
                  if (a != null) _updateDraft(t.copyWith(lyricAlignment: a));
                },
              ),
              if (t.lyricPreset == LyricStylePreset.softFocus)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Soft Focus Blur on Inactive Lines'),
                  value: t.lyricSoftFocusBlur,
                  onChanged: (v) =>
                      _updateDraft(t.copyWith(lyricSoftFocusBlur: v)),
                ),
              if (t.lyricPreset == LyricStylePreset.poetry)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Editorial Serif Font'),
                  value: t.poetrySerif,
                  onChanged: (v) => _updateDraft(t.copyWith(poetrySerif: v)),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Compact Layout Density'),
                value: t.compactDensity,
                onChanged: (v) => _updateDraft(t.copyWith(compactDensity: v)),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: widget.onResetDefaults,
                  child: const Text('Restore All Built-In Defaults'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewPanel(ThemeData outerTheme) {
    final previewTokens = _draft.toGlassTokens();
    final previewTheme = SoundBloomTheme.build(
      brightness: _draft.brightness,
      tokens: previewTokens,
    );

    return Theme(
      data: previewTheme,
      child: Container(
        decoration: BoxDecoration(
          color: previewTokens.mainBackground,
          borderRadius: BorderRadius.circular(previewTokens.panelRadius),
          border: Border.all(color: previewTokens.borderColor),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Live Theme Preview',
                    style: previewTheme.textTheme.titleMedium,
                  ),
                ),
                Chip(
                  label: const Text('Sample Preview'),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in const [
                    (0, 'Now Playing'),
                    (1, 'Home'),
                    (2, 'Library'),
                    (3, 'Effects'),
                    (4, 'Lyrics'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(entry.$2),
                        selected: _previewTab == entry.$1,
                        onSelected: (_) => setState(() => _previewTab = entry.$1),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 250,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(previewTokens.panelRadius * 0.75),
                child: Container(
                  color: previewTokens.secondaryBackground,
                  padding: const EdgeInsets.all(12),
                  child: switch (_previewTab) {
                    1 => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Recently Played',
                              style: previewTheme.textTheme.titleMedium),
                          const SizedBox(height: 10),
                          Expanded(
                            child: Row(
                              children: [
                                for (final title in const ['Morning Bloom', 'Quiet River'])
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: LiquidGlassSurface(
                                        padding: const EdgeInsets.all(10),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const SoundBloomBrandMark(size: 38),
                                            const SizedBox(height: 8),
                                            Text(
                                              title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: previewTheme.textTheme.bodyMedium,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    2 => ListView(
                        children: [
                          for (final item in const [
                            ('Golden Hour', 'Acoustic Duo'),
                            ('Monsoon Rain', 'Strings Ensemble'),
                            ('Soft Horizon', 'Ambient Quartet'),
                          ])
                            ListTile(
                              dense: true,
                              leading: const SoundBloomBrandMark(size: 28),
                              title: Text(item.$1),
                              subtitle: Text(item.$2),
                            ),
                        ],
                      ),
                    3 => Stack(
                        children: [
                          SoundBloomVisualEffectCanvas(
                            config: _draft.toVisualEffectConfig(),
                            analysis: _sampleAnalysis,
                            isPlaying: true,
                            isPreviewSample: true,
                          ),
                          Align(
                            alignment: Alignment.topLeft,
                            child: Text(
                              _draft.visualEffect.label,
                              style: previewTheme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    4 => SynchronizedLyricsView(
                        lyrics: _sampleLyrics,
                        position: const Duration(milliseconds: 900),
                        preset: _draft.lyricPreset,
                        fontSizeScale: _draft.lyricFontScale,
                        lineSpacing: _draft.lyricLineSpacing,
                        alignment: _draft.lyricAlignment,
                        softFocusBlur: _draft.lyricSoftFocusBlur,
                        poetrySerif: _draft.poetrySerif,
                      ),
                    _ => Stack(
                        children: [
                          SoundBloomVisualEffectCanvas(
                            config: _draft.toVisualEffectConfig(),
                            analysis: _sampleAnalysis,
                            isPlaying: true,
                            isPreviewSample: true,
                          ),
                          Center(
                            child: _draft.nowPlayingLayout ==
                                    NowPlayingLayout.lyricsFocus
                                ? SynchronizedLyricsView(
                                    lyrics: _sampleLyrics,
                                    position: const Duration(milliseconds: 900),
                                    preset: _draft.lyricPreset,
                                    fontSizeScale: 0.85,
                                  )
                                : Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      SoundBloomArtworkPresenter(
                                        size: 112,
                                        config: _draft.toArtworkEffectConfig(),
                                        isPlaying: true,
                                        child: Container(
                                          width: 112,
                                          height: 112,
                                          color: previewTokens.surfaceColor,
                                          child: const Center(
                                            child: SoundBloomBrandMark(size: 56),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        'Morning Bloom',
                                        style: previewTheme.textTheme.titleMedium,
                                      ),
                                      Text(
                                        '${_draft.preset.label} • ${_draft.visualEffect.label}',
                                        style: previewTheme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                          ),
                        ],
                      ),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedThemesSection(ThemeData theme) {
    final themes = widget.savedThemes;
    if (themes.isEmpty) return const SizedBox.shrink();
    final builtInIds = SoundBloomThemeConfig.builtInThemes.map((e) => e.id).toSet();

    return LiquidGlassSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Saved Themes', style: theme.textTheme.titleLarge),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in themes)
                InputChip(
                  selected: item.id == widget.activeTheme.id,
                  label: Text('${item.name} (${item.preset.label})'),
                  onPressed: () {
                    setState(() => _draft = item);
                    widget.onApplyTheme(item);
                  },
                  onDeleted: builtInIds.contains(item.id)
                      ? null
                      : () => widget.onDeleteTheme(item.id),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildImportExportSection(ThemeData theme) {
    return LiquidGlassSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('.sbtheme Package Import & Export',
              style: theme.textTheme.titleLarge),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: _exportToEditor,
                child: const Text('Export .sbtheme JSON'),
              ),
              if (widget.onExportThemeFile != null)
                OutlinedButton(
                  onPressed: () => widget.onExportThemeFile!(_draft),
                  child: const Text('Save .sbtheme File'),
                ),
              FilledButton(
                onPressed: _importFromEditor,
                child: const Text('Validate & Import'),
              ),
              if (widget.onImportThemeFile != null)
                OutlinedButton(
                  onPressed: () async {
                    final content = await widget.onImportThemeFile!();
                    if (content != null && mounted) {
                      _jsonController.text = content;
                      _importFromEditor();
                    }
                  },
                  child: const Text('Open .sbtheme File'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _jsonController,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: 'Paste .sbtheme JSON here...',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkshopSection(ThemeData theme, SoundBloomGlassTokens tokens) {
    final listings = widget.workshopListings.where((item) {
      if (_workshopCategory == 'All') return true;
      if (_workshopCategory == 'Favorites') {
        return widget.favoriteThemeIds.contains(item.id);
      }
      return item.category.toLowerCase() == _workshopCategory.toLowerCase();
    }).toList();

    return LiquidGlassSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              Text('Theme Workshop', style: theme.textTheme.titleLarge),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 190,
                    child: TextField(
                      controller: _workshopSearchController,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Search themes',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  DropdownButton<String>(
                    value: _workshopSort,
                    items: const [
                      DropdownMenuItem(value: 'recent', child: Text('Recent')),
                      DropdownMenuItem(value: 'popular', child: Text('Popular')),
                      DropdownMenuItem(value: 'featured', child: Text('Featured')),
                    ],
                    onChanged: (s) {
                      if (s != null) {
                        setState(() => _workshopSort = s);
                        widget.onRefreshWorkshop?.call(_backendUrlController.text);
                      }
                    },
                  ),
                  SizedBox(
                    width: 210,
                    child: TextField(
                      controller: _backendUrlController,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Workshop Server URL',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: widget.workshopBusy
                        ? null
                        : () => widget.onRefreshWorkshop?.call(_backendUrlController.text),
                    child: Text(widget.workshopBusy ? 'Loading...' : 'Refresh'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final cat in const ['All', 'Favorites', 'Light', 'Dark', 'Glass', 'AMOLED'])
                ChoiceChip(
                  label: Text(cat),
                  selected: _workshopCategory == cat,
                  onSelected: (_) => setState(() => _workshopCategory = cat),
                ),
            ],
          ),
          if (widget.workshopStatusMessage != null) ...[
            const SizedBox(height: 8),
            Text(widget.workshopStatusMessage!, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 12),

          if (widget.workshopAuthEmail == null) ...[
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: 170,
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
                  width: 140,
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
                  width: 130,
                  child: TextField(
                    controller: _displayNameController,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Creator name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                SizedBox(
                  width: 100,
                  child: TextField(
                    controller: _mfaController,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: '2FA (opt)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                FilledButton.tonal(
                  onPressed: widget.workshopBusy
                      ? null
                      : () => widget.onWorkshopLogin?.call(
                            _backendUrlController.text,
                            _emailController.text,
                            _passwordController.text,
                            _mfaController.text,
                          ),
                  child: const Text('Sign In'),
                ),
                OutlinedButton(
                  onPressed: widget.workshopBusy
                      ? null
                      : () => widget.onWorkshopRegister?.call(
                            _backendUrlController.text,
                            _emailController.text,
                            _passwordController.text,
                            _displayNameController.text,
                          ),
                  child: const Text('Register'),
                ),
              ],
            ),
          ] else ...[
            Text('Signed in as ${widget.workshopAuthEmail}',
                style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            TextField(
              controller: _publishDescController,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Theme description for Workshop',
                border: OutlineInputBorder(),
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _publishOwnershipConfirmed,
              onChanged: (v) =>
                  setState(() => _publishOwnershipConfirmed = v ?? false),
              title: const Text(
                'I confirm this theme is my original work or permitted under a free sharing license.',
              ),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: widget.workshopBusy || !_publishOwnershipConfirmed
                      ? null
                      : () => widget.onPublishToWorkshop?.call(_backendUrlController.text),
                  child: const Text('Publish Active Theme'),
                ),
                OutlinedButton(
                  onPressed: widget.onWorkshopLogout,
                  child: const Text('Sign Out'),
                ),
              ],
            ),
          ],

          const SizedBox(height: 12),
          if (listings.isEmpty)
            Text(
              'No community themes loaded yet. Click Refresh to browse online Workshop themes.',
              style: theme.textTheme.bodySmall,
            )
          else
            for (final item in listings)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${item.name} • v${item.version}'),
                subtitle: Text(
                  'by ${item.author} • ${item.category} • ${item.downloads} downloads'
                  '${item.ratingCount > 0 ? ' • ${item.ratingAvg.toStringAsFixed(1)}★ (${item.ratingCount})' : ''}',
                ),
                trailing: Wrap(
                  spacing: 6,
                  children: [
                    if (widget.onToggleFavoriteTheme != null)
                      IconButton(
                        tooltip: 'Favorite',
                        onPressed: () => widget.onToggleFavoriteTheme!(item.id),
                        icon: Icon(
                          widget.favoriteThemeIds.contains(item.id)
                              ? Icons.bookmark
                              : Icons.bookmark_border,
                          size: 19,
                        ),
                      ),
                    if (widget.onToggleFollowCreator != null &&
                        item.authorId.isNotEmpty)
                      TextButton(
                        onPressed: () =>
                            widget.onToggleFollowCreator!(item.authorId, item.author),
                        child: Text(
                          widget.followedCreatorIds.contains(item.authorId)
                              ? 'Following'
                              : 'Follow',
                        ),
                      ),
                    FilledButton.tonal(
                      onPressed: widget.workshopBusy
                          ? null
                          : () => widget.onDownloadWorkshopTheme?.call(
                                _backendUrlController.text,
                                item.id,
                              ),
                      child: const Text('Install'),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _ColorSwatchRow extends StatelessWidget {
  const _ColorSwatchRow({
    required this.selectedHex,
    required this.colors,
    required this.onSelected,
  });

  final int selectedHex;
  final List<int> colors;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = Theme.of(context).extension<SoundBloomGlassTokens>() ??
        SoundBloomGlassTokens.softLight();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final hex in colors)
          GestureDetector(
            onTap: () => onSelected(hex),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: Color(hex),
                shape: BoxShape.circle,
                border: Border.all(
                  color: selectedHex == hex ? tokens.primaryText : tokens.borderColor,
                  width: selectedHex == hex ? 2.5 : 1.0,
                ),
              ),
            ),
          ),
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
    this.divisions,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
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
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
