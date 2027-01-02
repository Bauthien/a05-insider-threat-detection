import 'package:flutter/material.dart';

import '../api_client.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../models.dart';
import '../widgets.dart';

/// Start a new run, or preview a threshold and time window, then apply it for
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
  bool _applying = false, _running = false;
  String? _scenario, _runError;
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
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Future<void> _run(SystemInfo current, String scenario) async {
    if (scenario != current.scenario) {
      final ok = await confirm(
        context,
        title: tr(context, 'Switch scenario?'),
        message: tr(
          context,
          'Everyone on Web and Mobile will see the new scenario, and its '
          'cases are loaded again from the start.',
        ),
        action: tr(context, 'Switch and run'),
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _running = true;
      _runError = null;
    });
    try {
      await widget.state.startReplay(scenario);
      if (mounted) setState(() => _scenario = null);
    } on ApiException catch (e) {
      if (mounted) setState(() => _runError = e.message);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _resetSandbox(String scenario) async {
    final ok = await confirm(
      context,
      title: tr(context, 'Reset demo sandbox?'),
      message: tr(
        context,
        'Resets threshold to 70, window to 5 days, and regenerates synthetic events.',
      ),
      action: tr(context, 'Reset sandbox'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _running = true;
      _runError = null;
    });
    try {
      await widget.state.resetSandbox(scenario);
      if (!mounted) return;
      setState(() {
        _scenario = null;
        _reset();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(context, 'Sandbox reset cleanly.'))),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _runError = e.message);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Widget _liveReplay(Overview o) {
    final scenario = _scenario ?? o.state.scenario;
    return Section(
      title: tr(context, 'Live replay'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RadioGroup<String>(
            groupValue: scenario,
            onChanged: (v) => setState(() => _scenario = v),
            child: Column(
              children: [
                for (final (id, name, detail) in const [
                  ('scenario_a', 'Scenario A', 'Normal baseline'),
                  ('scenario_b1', 'Scenario B1', 'CERT insider pattern'),
                ])
                  RadioListTile<String>(
                    key: Key(id),
                    value: id,
                    enabled: !_running,
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr(context, name)),
                    subtitle: Text(tr(context, detail)),
                  ),
              ],
            ),
          ),
          if (_runError != null)
            Notice(_runError!, icon: Icons.error_outline, isError: true),
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow),
            onPressed: _running ? null : () => _run(o.state, scenario),
            label: Text(tr(context, _running ? 'Running…' : 'Run replay')),
          ),
          if (o.permissions.canResetDemo) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('reset-sandbox'),
              icon: const Icon(Icons.restart_alt),
              onPressed: _running ? null : () => _resetSandbox(scenario),
              label: Text(tr(context, 'Reset sandbox')),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overview = widget.state.overview!;
    final current = overview.state;
    final c = DwColors.of(context);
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
          title: tr(context, 'Current run'),
          child: Column(
            children: [
              InfoRow(tr(context, 'Run ID'), current.runId),
              InfoRow(tr(context, 'Model version'), current.modelVersion),
              InfoRow(tr(context, 'Scenario'), current.scenarioLabel),
            ],
          ),
        ),
        if (overview.permissions.canRunReplay) _liveReplay(overview),
        if (!overview.permissions.canChangePolicy)
          Notice(
            tr(
              context,
              'Read-only access. Your role cannot run a replay or change the alert policy.',
            ),
            icon: Icons.lock_outline,
          ),
        Section(
          title: tr(context, 'Alert threshold'),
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
              Text(
                tr(
                  context,
                  'Scores at or above the threshold are High / Review. '
                  'The model is not retrained.',
                ),
                style: TextStyle(color: c.muted),
              ),
              const SizedBox(height: 20),
              Text(
                tr(context, 'Time window'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              WindowPicker(
                value: window,
                onChanged: canEdit
                    ? (w) {
                        _window = w;
                        _loadPreview();
                      }
                    : null,
              ),
            ],
          ),
        ),
        Section(
          title: tr(context, changed ? 'Preview' : 'Alerts now'),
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
            child: Text(
              tr(context, _applying ? 'Applying…' : 'Apply to Web and Mobile'),
            ),
          ),
          if (changed)
            TextButton(
              onPressed: _applying ? null : () => setState(_reset),
              child: Text(tr(context, 'Discard changes')),
            ),
        ],
      ],
    );
  }
}
