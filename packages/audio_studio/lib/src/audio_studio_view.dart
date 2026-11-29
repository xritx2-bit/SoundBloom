import 'package:design_system/design_system.dart';
import 'package:dsp_engine/dsp_engine.dart';
import 'package:flutter/material.dart';

import 'frequency_response_chart.dart';
import 'presets.dart';

/// Complete IEM & Headphone Audio Studio UI driving real 64-bit DSP settings.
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
  });

  final DspChainConfig config;
  final ValueChanged<DspChainConfig> onConfigChanged;
  final bool bitPerfectActive;
  final VoidCallback onDisableBitPerfect;
  final List<EqProfile> customProfiles;
  final ValueChanged<EqProfile>? onSaveProfile;
  final String? activeDeviceName;
  final int sampleRateHz;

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

  void _applyPreset(EqProfile profile) {
    widget.onConfigChanged(
      profile.config.copyWith(
        bypass: widget.config.bypass,
        balance: widget.config.balance,
        crossfeedEnabled: widget.config.crossfeedEnabled,
      ),
    );
    setState(() => _statusNotice = 'Applied preset: ${profile.name}');
  }

  void _importAutoEq() {
    final raw = _autoEqController.text.trim();
    if (raw.isEmpty) return;
    final name = _profileNameController.text.trim().isEmpty
        ? 'Imported AutoEQ Profile'
        : _profileNameController.text.trim();
    final parsed = AutoEqParser.parseParametricApoText(
      id: 'autoeq-${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      rawText: raw,
    );
    if (parsed.config.bands.isEmpty) {
      setState(() => _statusNotice = 'No valid EqualizerAPO Filter lines found.');
      return;
    }
    widget.onConfigChanged(parsed.config);
    widget.onSaveProfile?.call(parsed);
    setState(() {
      _parametricMode = true;
      _statusNotice =
          'Imported ${parsed.config.bands.length} bands (${parsed.config.preampDb} dB preamp).';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<SoundBloomGlassTokens>()!;
    final cfg = widget.config;
    final allProfiles = [...BuiltInEqPresets.all, ...widget.customProfiles];
    final tenBands = _ensureTenBandList(cfg);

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
                Text('Audio Studio', style: theme.textTheme.headlineMedium),
                Text(
                  widget.activeDeviceName != null
                      ? 'Active Endpoint: ${widget.activeDeviceName}'
                      : '64-bit Float Parametric DSP & IEM Profiles',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('10-Band GEQ'),
                  selected: !_parametricMode,
                  onSelected: (_) => setState(() => _parametricMode = false),
                ),
                ChoiceChip(
                  label: const Text('Parametric EQ'),
                  selected: _parametricMode,
                  onSelected: (_) => setState(() => _parametricMode = true),
                ),
                FilterChip(
                  label: Text(cfg.bypass ? 'DSP Bypassed' : 'DSP Active'),
                  selected: !cfg.bypass,
                  onSelected: (active) =>
                      widget.onConfigChanged(cfg.copyWith(bypass: !active)),
                ),
              ],
            ),
          ],
        ),
        if (widget.bitPerfectActive) ...[
          const SizedBox(height: 12),
          LiquidGlassSurface(
            padding: const EdgeInsets.all(12),
            cornerRadius: 14,
            child: Row(
              children: [
                TechnicalIcon(
                  TechnicalIconName.bitPerfect,
                  size: 18,
                  color: tokens.iceBlueAccent,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Bit-Perfect mode is enabled: EQ, preamp, balance, and crossfeed are bypassed to preserve unmodified PCM.',
                  ),
                ),
                TextButton(
                  onPressed: widget.onDisableBitPerfect,
                  child: const Text('Enable DSP'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        LiquidGlassSurface(
          padding: const EdgeInsets.all(14),
          cornerRadius: 16,
          child: FrequencyResponseChart(
            config: cfg,
            sampleRateHz: widget.sampleRateHz,
          ),
        ),
        const SizedBox(height: 14),
        // Presets + Safe Preamp + Balance + Crossfeed
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'EQ / IEM Target Preset',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final p in allProfiles)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text(
                        '${p.name} (${p.deviceType})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) {
                  if (id == null) return;
                  final match = allProfiles.firstWhere((p) => p.id == id);
                  _applyPreset(match);
                },
              ),
            ),
            FilledButton.tonal(
              onPressed: () {
                final rec = cfg.recommendedPreampDb(sampleRateHz: widget.sampleRateHz);
                widget.onConfigChanged(
                  cfg.copyWith(preampDb: double.parse(rec.toStringAsFixed(1))),
                );
              },
              child: Text(
                'Auto Headroom (${cfg.recommendedPreampDb(sampleRateHz: widget.sampleRateHz).toStringAsFixed(1)} dB)',
              ),
            ),
            FilterChip(
              label: const Text('Crossfeed'),
              selected: cfg.crossfeedEnabled,
              onSelected: (v) =>
                  widget.onConfigChanged(cfg.copyWith(crossfeedEnabled: v)),
            ),
            FilterChip(
              label: const Text('Clipping Limiter'),
              selected: cfg.limiterEnabled,
              onSelected: (v) =>
                  widget.onConfigChanged(cfg.copyWith(limiterEnabled: v)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _LabeledSlider(
                label: 'Preamp: ${cfg.preampDb.toStringAsFixed(1)} dB',
                value: cfg.preampDb,
                min: -18.0,
                max: 6.0,
                onChanged: (v) => widget.onConfigChanged(
                  cfg.copyWith(preampDb: double.parse(v.toStringAsFixed(1))),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _LabeledSlider(
                label: 'L/R Balance: ${cfg.balance.toStringAsFixed(2)}',
                value: cfg.balance,
                min: -1.0,
                max: 1.0,
                onChanged: (v) => widget.onConfigChanged(
                  cfg.copyWith(balance: double.parse(v.toStringAsFixed(2))),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (!_parametricMode)
          LiquidGlassSurface(
            padding: const EdgeInsets.all(14),
            cornerRadius: 16,
            child: SizedBox(
              height: 210,
              child: Row(
                children: [
                  for (int i = 0; i < 10; i++)
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            '${tenBands[i].gainDb.toStringAsFixed(1)}',
                            style: theme.textTheme.bodySmall,
                          ),
                          Expanded(
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: Slider(
                                value: tenBands[i].gainDb.clamp(-12.0, 12.0),
                                min: -12.0,
                                max: 12.0,
                                onChanged: (v) {
                                  final updated = List<EqBand>.from(tenBands);
                                  updated[i] = updated[i].copyWith(
                                    gainDb: double.parse(v.toStringAsFixed(1)),
                                  );
                                  widget.onConfigChanged(
                                    cfg.copyWith(bands: updated),
                                  );
                                },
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
          )
        else
          LiquidGlassSurface(
            padding: const EdgeInsets.all(14),
            cornerRadius: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Parametric Bands (${cfg.bands.length})',
                        style: theme.textTheme.titleMedium),
                    FilledButton.tonal(
                      onPressed: cfg.bands.length >= 20
                          ? null
                          : () {
                              final updated = List<EqBand>.from(cfg.bands)
                                ..add(const EqBand(
                                  frequencyHz: 1000,
                                  gainDb: 0,
                                  q: 1.41,
                                ));
                              widget.onConfigChanged(cfg.copyWith(bands: updated));
                            },
                      child: const Text('Add Band'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (int i = 0; i < cfg.bands.length; i++)
                  _ParametricBandRow(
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
            ),
          ),
        const SizedBox(height: 14),
        LiquidGlassSurface(
          padding: const EdgeInsets.all(14),
          cornerRadius: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('AutoEQ / EqualizerAPO Import',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _profileNameController,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'IEM / Headphone Profile Name',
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
        ),
      ],
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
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

class _ParametricBandRow extends StatelessWidget {
  const _ParametricBandRow({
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Checkbox(
            value: band.enabled,
            onChanged: (v) => onChanged(band.copyWith(enabled: v ?? true)),
          ),
          DropdownButton<BiquadFilterType>(
            value: band.type,
            items: const [
              DropdownMenuItem(value: BiquadFilterType.peak, child: Text('Peak')),
              DropdownMenuItem(
                  value: BiquadFilterType.lowShelf, child: Text('Low Shelf')),
              DropdownMenuItem(
                  value: BiquadFilterType.highShelf, child: Text('High Shelf')),
            ],
            onChanged: (t) {
              if (t != null) onChanged(band.copyWith(type: t));
            },
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _LabeledSlider(
              label: 'Fc: ${band.frequencyHz.toStringAsFixed(0)} Hz',
              value: band.frequencyHz,
              min: 20,
              max: 20000,
              onChanged: (v) =>
                  onChanged(band.copyWith(frequencyHz: v.roundToDouble())),
            ),
          ),
          Expanded(
            child: _LabeledSlider(
              label: 'Gain: ${band.gainDb.toStringAsFixed(1)} dB',
              value: band.gainDb,
              min: -15,
              max: 15,
              onChanged: (v) => onChanged(
                band.copyWith(gainDb: double.parse(v.toStringAsFixed(1))),
              ),
            ),
          ),
          Expanded(
            child: _LabeledSlider(
              label: 'Q: ${band.q.toStringAsFixed(2)}',
              value: band.q,
              min: 0.2,
              max: 10.0,
              onChanged: (v) => onChanged(
                band.copyWith(q: double.parse(v.toStringAsFixed(2))),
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
