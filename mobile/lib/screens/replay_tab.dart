import 'package:flutter/material.dart';

import '../api_client.dart';
import '../app_state.dart';
import '../models.dart';
import '../widgets.dart';

/// What-if policy: preview a threshold and time window, then apply it for
/// everyone (Web included).
class ReplayTab extends StatefulWidget {
  const ReplayTab({super.key, required this.state});
  final AppState state;

  @override
  State<ReplayTab> createState() => _ReplayTabState();
}

class _ReplayTabState extends State<ReplayTab> {
  // Null means "same as the server", so Web changes keep flowing in until
  // the user starts editing.
  int? _threshold, _window;
  Overview? _preview;
  String? _error;
  bool _applying = false;
  int _previewSeq = 0;

  void _reset() {
    _previewSeq++;
    _threshold = null;
    _window = null;
    _preview = null;
    _error = null;
  }

  Future<void> _loadPreview() async {
    final current = widget.state.overview!.state;
    final threshold = _threshold ?? current.threshold;
    final window = _window ?? current.windowDays;
    if (threshold == current.threshold && window == current.windowDays) {
      setState(_reset);
      return;
    }
    final seq = ++_previewSeq;
    setState(() {
      _preview = null;
      _error = null;
    });
    try {
      final preview = await widget.state.preview(threshold, window);
      if (mounted && seq == _previewSeq) setState(() => _preview = preview);
    } on ApiException catch (e) {
      if (mounted && seq == _previewSeq) setState(() => _error = e.message);
    }
  }

  Future<void> _apply(int threshold, int window) async {
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      await widget.state.applyPolicy(threshold, window);
      if (!mounted) return;
      setState(_reset);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Applied on Web and Mobile.')),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overview = widget.state.overview!;
    final current = overview.state;
    final threshold = _threshold ?? current.threshold;
    final window = _window ?? current.windowDays;
    final changed =
        threshold != current.threshold || window != current.windowDays;
    final canEdit = overview.permissions.canChangePolicy && !_applying;

    return ListView(
      key: const PageStorageKey('replay'),
      padding: const EdgeInsets.all(16),
      children: [
        Section(
          title: 'Current run',
          child: Column(
            children: [
              InfoRow('Run ID', current.runId),
              InfoRow('Model version', current.modelVersion),
              InfoRow('Scenario', current.scenarioLabel),
            ],
          ),
        ),
        if (!overview.permissions.canChangePolicy)
          const Notice(
            'Read-only access. Your role cannot change the alert policy.',
            icon: Icons.lock_outline,
          ),
        Section(
          title: 'Alert threshold',
          trailing: Text(
            '$threshold',
            key: const Key('threshold-value'),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Slider(
                value: threshold.clamp(50, 90).toDouble(),
                min: 50,
                max: 90,
                divisions: 40,
                label: '$threshold',
                onChanged: canEdit
                    ? (v) => setState(() {
                        _threshold = v.round();
                        _previewSeq++; // an older preview no longer applies
                        _preview = null;
                      })
                    : null,
                onChangeEnd: canEdit ? (_) => _loadPreview() : null,
              ),
              const Text(
                'Scores at or above the threshold are High / Review. '
                'The model is not retrained.',
                style: TextStyle(color: kMuted),
              ),
              const SizedBox(height: 20),
              const Text(
                'Time window',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<int>(
                  segments: [
                    for (final d in const [1, 5, 7])
                      ButtonSegment(value: d, label: Text(windowLabel(d))),
                  ],
                  selected: {window},
                  onSelectionChanged: canEdit
                      ? (s) {
                          _window = s.first;
                          _loadPreview();
                        }
                      : null,
                ),
              ),
            ],
          ),
        ),
        Section(
          title: changed ? 'Preview' : 'Alerts now',
          child: Column(
            children: [
              for (final (label, now, next) in [
                ('High', overview.high, _preview?.high),
                ('Medium', overview.medium, _preview?.medium),
                ('Low', overview.low, _preview?.low),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      StatusBadge(label, level: label),
                      const Spacer(),
                      Text(
                        changed ? '$now → ${next ?? '…'}' : '$now',
                        key: Key('count-$label'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (_error != null)
          Notice(_error!, icon: Icons.error_outline, isError: true),
        if (overview.permissions.canChangePolicy) ...[
          FilledButton(
            onPressed: changed && canEdit && _preview != null
                ? () => _apply(threshold, window)
                : null,
            child: Text(_applying ? 'Applying…' : 'Apply to Web and Mobile'),
          ),
          if (changed)
            TextButton(
              onPressed: _applying ? null : () => setState(_reset),
              child: const Text('Discard changes'),
            ),
        ],
      ],
    );
  }
}
