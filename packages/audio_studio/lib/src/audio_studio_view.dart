import 'package:design_system/design_system.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:flutter/material.dart';

import 'frequency_response_chart.dart';
import 'presets.dart';

/// Clean, consumer-friendly 10-band Equalizer UI backed by SoundBloom's
/// 64-bit floating-point audio processing engine, with advanced options collapsed.
class AudioStudioView extends StatefulWidget {
  const AudioStudioView({
    super.key,
    required this.config,
    required this.onConfigChanged,
    required this.bitPerfectActive,
    required this.onDisableBitPerfect,
    this.customProfiles = const <EqProfile>[],
    this.onSaveProfile,
    this.activeDeviceName,
    this.sampleRateHz = 48000,
    this.equalizerSupported = true,
  });

  final DspChainConfig config;
  final ValueChanged<DspChainConfig> onConfigChanged;
  final bool bitPerfectActive;
  final VoidCallback onDisableBitPerfect;
  final List<EqProfile> customProfiles;
  final ValueChanged<EqProfile>? onSaveProfile;
  final String? activeDeviceName;
  final int sampleRateHz;
  final bool equalizerSupported;

  @override
  State<AudioStudioView> createState() => _AudioStudioViewState();
}

class _AudioStudioViewState extends State<AudioStudioView> {
  final TextEditingController _autoEqController = TextEditingController();
  final TextEditingController _profileNameController = TextEditingController();
  bool _parametricMode = false;
  String? _statusNotice;

  @override
  void dispose() {
    _autoEqController.dispose();
    _profileNameController.dispose();
    super.dispose();
  }

  List<EqBand> _ensureTenBandList(DspChainConfig cfg) {
    if (cfg.bands.length == 10 &&
        cfg.bands[0].frequencyHz == DspChainConfig.standard10BandFrequencies[0]) {
      return cfg.bands;
    }
    return BuiltInEqPresets.tenBandFromGains(List<double>.filled(10, 0.0));
  }

  String _matchedPresetId(DspChainConfig cfg, List<EqProfile> profiles) {
    if (cfg.bands.isEmpty ||
        (cfg.bands.length == 10 &&
            cfg.bands.every((b) => b.gainDb.abs() < 0.05))) {
      return 'flat';
    }
    for (final p in profiles) {
      if (p.config.bands.length != cfg.bands.length) continue;
      bool same = true;
      for (int i = 0; i < cfg.bands.length; i++) {
        final a = cfg.bands[i];
        final b = p.config.bands[i];
        if ((a.frequencyHz - b.frequencyHz).abs() > 1.0 ||
            (a.gainDb - b.gainDb).abs() > 0.15) {
          same = false;
          break;
        }
      }
      if (same) return p.id;
    }
    return 'custom';
  }

  void _applyPreset(EqProfile profile) {
    final safePreamp = profile.config.recommendedPreampDb(
      sampleRateHz: widget.sampleRateHz,
    );
    widget.onConfigChanged(
      profile.config.copyWith(
        bypass: widget.config.bypass,
        preampDb: double.parse(safePreamp.toStringAsFixed(1)),
        limiterEnabled: true,
      ),
    );
    setState(() => _parametricMode = false);
  }

  void _updateBandGain(List<EqBand> tenBands, int idx, double gainDb) {
    final updated = List<EqBand>.from(tenBands);
    updated[idx] = updated[idx].copyWith(
      gainDb: double.parse(gainDb.toStringAsFixed(1)),
    );
    final candidate = widget.config.copyWith(bands: updated, limiterEnabled: true);
    final safePreamp = candidate.recommendedPreampDb(
      sampleRateHz: widget.sampleRateHz,
    );
    widget.onConfigChanged(
      candidate.copyWith(
        preampDb: double.parse(safePreamp.toStringAsFixed(1)),
      ),
    );
  }

  void _importAutoEq() {
    final raw = _autoEqController.text.trim();
    if (raw.isEmpty) return;
    final name = _profileNameController.text.trim().isEmpty
        ? 'Imported EQ Profile'
        : _profileNameController.text.trim();
    final parsed = AutoEqParser.parseParametricApoText(
      id: 'autoeq-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      rawText: raw,
    );
    if (parsed.config.bands.isEmpty) {
      setState(() => _statusNotice = 'No valid filter lines found.');
      return;
    }
    widget.onConfigChanged(parsed.config.copyWith(limiterEnabled: true));
    widget.onSaveProfile?.call(parsed);
    setState(() {
      _parametricMode = true;
      _statusNotice = 'Imported ${parsed.config.bands.length} bands.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>() ??
        SoundBloomGlassTokens.softLight();
    final cfg = widget.config;
    final consumerProfiles = [
      ...BuiltInEqPresets.consumerPresets,
      ...widget.customProfiles,
    ];
    final selectedId = _matchedPresetId(cfg, consumerProfiles);
    final tenBands = _ensureTenBandList(cfg);

    return ListView(
      children: [
        // Clean header + single on/off switch
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Equalizer', style: theme.textTheme.headlineMedium),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  cfg.bypass ? 'Off' : 'On',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: cfg.bypass ? tokens.secondaryText : tokens.accentColor,
                  ),
                ),
                const SizedBox(width: 8),
                Switch(
                  value: !cfg.bypass,
                  onChanged: widget.equalizerSupported
                      ? (active) => widget.onConfigChanged(
                            cfg.copyWith(bypass: !active),
                          )
                      : null,
                ),
              ],
            ),
          ],
        ),

        if (!widget.equalizerSupported) ...[
          const SizedBox(height: 12),
          LiquidGlassSurface(
            padding: const EdgeInsets.all(14),
            cornerRadius: 14,
            child: const Text(
              'Equalizer adjustments are unavailable for the current playback source.',
            ),
          ),
        ] else if (widget.bitPerfectActive) ...[
          const SizedBox(height: 12),
          LiquidGlassSurface(
            padding: const EdgeInsets.all(14),
            cornerRadius: 14,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Turn on the equalizer to adjust sound for this device.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.tonal(
                  onPressed: widget.onDisableBitPerfect,
                  child: const Text('Use Equalizer'),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey<String>(selectedId),
                initialValue: selectedId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Preset',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final p in consumerProfiles)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text(p.name, overflow: TextOverflow.ellipsis),
                    ),
                  const DropdownMenuItem(
                    value: 'custom',
                    child: Text('Custom'),
                  ),
                ],
                onChanged: (id) {
                  if (id == null || id == 'custom') return;
                  final match = consumerProfiles.firstWhere((p) => p.id == id);
                  _applyPreset(match);
                },
              ),
            ),
            const SizedBox(width: 12),
            TextButton(
              onPressed: () => widget.onConfigChanged(
                cfg.copyWith(
                  bands: BuiltInEqPresets.tenBandFromGains(
                    List<double>.filled(10, 0.0),
                  ),
                  preampDb: 0.0,
                ),
              ),
              child: const Text('Reset equalizer'),
            ),
          ],
        ),

        const SizedBox(height: 14),
        LiquidGlassSurface(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          cornerRadius: 16,
          child: SizedBox(
            height: 112,
            child: FrequencyResponseChart(
              config: cfg,
              sampleRateHz: widget.sampleRateHz,
            ),
          ),
        ),

        const SizedBox(height: 14),
        LiquidGlassSurface(
          padding: const EdgeInsets.all(14),
          cornerRadius: 16,
          child: SizedBox(
            height: 220,
            child: Row(
              children: [
                for (int i = 0; i < 10; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          tenBands[i].gainDb > 0
                              ? '+${tenBands[i].gainDb.toStringAsFixed(1)}'
                              : tenBands[i].gainDb.toStringAsFixed(1),
                          style: theme.textTheme.bodySmall,
                        ),
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: Slider(
                              value: tenBands[i].gainDb.clamp(-12.0, 12.0),
                              min: -12.0,
                              max: 12.0,
                              onChanged: (v) => _updateBandGain(tenBands, i, v),
                            ),
                          ),
                        ),
                        Text(
                          tenBands[i].frequencyHz >= 1000
                              ? '${(tenBands[i].frequencyHz / 1000).toStringAsFixed(0)}k'
                              : tenBands[i].frequencyHz.toStringAsFixed(0),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 14),
        // Secondary options tucked cleanly out of sight
        ExpansionTile(
          title: const Text('Advanced equalizer'),
          childrenPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('Graphic EQ'),
                  selected: !_parametricMode,
                  onSelected: (_) => setState(() => _parametricMode = false),
                ),
                ChoiceChip(
                  label: const Text('Parametric EQ'),
                  selected: _parametricMode,
                  onSelected: (_) => setState(() => _parametricMode = true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Preamp: ${cfg.preampDb.toStringAsFixed(1)} dB',
                  style: theme.textTheme.bodySmall,
                ),
                Slider(
                  value: cfg.preampDb.clamp(-18.0, 6.0),
                  min: -18.0,
                  max: 6.0,
                  onChanged: (v) => widget.onConfigChanged(
                    cfg.copyWith(preampDb: double.parse(v.toStringAsFixed(1))),
                  ),
                ),
              ],
            ),
            if (_parametricMode) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final adv in BuiltInEqPresets.advancedProfiles)
                    ActionChip(
                      label: Text(adv.name),
                      onPressed: () => _applyPreset(adv),
                    ),
                  ActionChip(
                    label: const Text('+ Add Band'),
                    onPressed: cfg.bands.length >= 16
                        ? null
                        : () {
                            final updated = List<EqBand>.from(cfg.bands)
                              ..add(
                                const EqBand(
                                  frequencyHz: 1000,
                                  gainDb: 0.0,
                                  q: 1.4,
                                ),
                              );
                            widget.onConfigChanged(cfg.copyWith(bands: updated));
                          },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (int i = 0; i < cfg.bands.length; i++)
                _ParametricBandTile(
                  index: i,
                  band: cfg.bands[i],
                  onChanged: (next) {
                    final updated = List<EqBand>.from(cfg.bands);
                    updated[i] = next;
                    widget.onConfigChanged(cfg.copyWith(bands: updated));
                  },
                  onRemove: () {
                    final updated = List<EqBand>.from(cfg.bands)..removeAt(i);
                    widget.onConfigChanged(cfg.copyWith(bands: updated));
                  },
                ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _profileNameController,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Profile name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  onPressed: _importAutoEq,
                  child: const Text('Import AutoEQ'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _autoEqController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText:
                    'Paste EqualizerAPO text (e.g. Preamp: -4.2 dB / Filter 1: ON PK Fc 105 Hz Gain 3.8 dB Q 0.70)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_statusNotice != null) ...[
              const SizedBox(height: 6),
              Text(_statusNotice!, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ],
    );
  }
}

class _ParametricBandTile extends StatelessWidget {
  const _ParametricBandTile({
    required this.index,
    required this.band,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final EqBand band;
  final ValueChanged<EqBand> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'B${index + 1} (${band.frequencyHz.toStringAsFixed(0)}Hz, ${band.gainDb.toStringAsFixed(1)}dB, Q${band.q.toStringAsFixed(2)})',
            style: theme.textTheme.bodySmall,
          ),
          SizedBox(
            width: 150,
            child: Slider(
              value: band.frequencyHz.clamp(20.0, 20000.0),
              min: 20.0,
              max: 20000.0,
              onChanged: (v) => onChanged(band.copyWith(frequencyHz: v.roundToDouble())),
            ),
          ),
          SizedBox(
            width: 140,
            child: Slider(
              value: band.gainDb.clamp(-12.0, 12.0),
              min: -12.0,
              max: 12.0,
              onChanged: (v) => onChanged(
                band.copyWith(gainDb: double.parse(v.toStringAsFixed(1))),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Remove band',
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 16),
          ),
        ],
      ),
    );
  }
}
