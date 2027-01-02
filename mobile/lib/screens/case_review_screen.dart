import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api_client.dart';
import '../app_state.dart';
import '../charts.dart';
import '../i18n.dart';
import '../models.dart';
import '../widgets.dart';
import 'behavior_screen.dart';

void openCase(BuildContext context, AppState state, String id) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CaseReviewScreen(state: state, caseId: id),
      ),
    );

/// Turns a 0–100 model signal into the wording used in the A05M design.
String signalLevel(int value) => value >= 80
    ? 'Elevated'
    : value >= 40
    ? 'Check'
    : 'Normal';

/// Openers that prompt for the facts; the reviewer still writes them.
const _noteStarters = [
  'Verified with:',
  'Business reason:',
  'Still unclear:',
  'Next step:',
];

class CaseReviewScreen extends StatefulWidget {
  const CaseReviewScreen({
    super.key,
    required this.state,
    required this.caseId,
  });
  final AppState state;
  final String caseId;

  @override
  State<CaseReviewScreen> createState() => _CaseReviewScreenState();
}

class _CaseReviewScreenState extends State<CaseReviewScreen> {
  final _note = TextEditingController();
  final _noteFocus = FocusNode();
  CaseDetail? _detail;
  String? _loadError, _noteError, _submitError;
  bool _submitting = false;
  late int _seenRevision = widget.state.revision;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onStateChanged);
    _load();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (widget.state.isSignedIn && widget.state.revision != _seenRevision) {
      _seenRevision = widget.state.revision;
      _load();
    }
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    try {
      final detail = await widget.state.loadCase(widget.caseId);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _detail = detail;
        _loadError = null;
      });
    } on ApiException catch (e) {
      if (mounted && seq == _loadSeq) setState(() => _loadError = e.message);
    }
  }

  void _addStarter(String starter) {
    final text = _note.text.trimRight();
    final next = text.isEmpty ? '$starter ' : '$text\n$starter ';
    _note.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _noteFocus.requestFocus();
    setState(() => _noteError = null);
  }

  void _openBehavior(String userId) {
    _noteFocus.unfocus(); // or the keyboard would reopen on return
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BehaviorScreen(state: widget.state, userId: userId),
      ),
    );
  }

  Future<void> _confirmAction({
    required String action,
    required String title,
    required String message,
    required String confirmLabel,
    required String doneMessage,
  }) async {
    if (_isUnfinished(_note.text)) {
      setState(() => _noteError = tr(context, _noteRequired));
      return;
    }
    final ok = await confirm(
      context,
      title: tr(context, title),
      message: tr(context, message),
      action: tr(context, confirmLabel),
    );
    if (ok && mounted) await _submit(action, tr(context, doneMessage));
  }

  static const _noteRequired = 'Enter a reason before saving.';

  /// Empty, or a starter such as "Verified with:" that was never completed.
  static bool _isUnfinished(String note) =>
      note.trim().isEmpty || note.trim().endsWith(':');

  Future<void> _submit(String action, String doneMessage) async {
    if (_isUnfinished(_note.text)) {
      setState(() => _noteError = tr(context, _noteRequired));
      return;
    }
    _noteFocus.unfocus();
    setState(() {
      _submitting = true;
      _noteError = null;
      _submitError = null;
    });
    try {
      await widget.state.decide(widget.caseId, action, _note.text);
      if (!mounted) return;
      _note.clear();
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(doneMessage)));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () => _submitError = e.status == null
            // The request may still have been saved, and audit entries are permanent.
            ? '${e.message} Check the case status before trying again.'
            : e.message,
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    return Scaffold(
      appBar: AppBar(
        title: Text(d?.event.userId ?? tr(context, 'Case review')),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: StatusBadge('DEMO CASE'),
          ),
        ],
      ),
      body: d == null
          ? Center(
              child: _loadError == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _load,
                          child: Text(tr(context, 'Try again')),
                        ),
                      ],
                    ),
            )
          : SafeArea(child: _content(d)),
    );
  }

  Widget _content(CaseDetail d) {
    final e = d.event;
    final p = d.permissions;
    final c = DwColors.of(context);
    final threshold = widget.state.overview?.state.threshold ?? 70;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loadError != null)
            Notice(
              'Showing older data. $_loadError',
              icon: Icons.cloud_off,
              isError: true,
            ),
          Section(
            title: tr(context, 'Anomaly score'),
            trailing: StatusBadge.risk(e),
            child: Column(
              children: [
                Center(
                  child: ScoreGauge(
                    score: e.score,
                    threshold: threshold,
                    color: riskColor(e.risk, isDark: c.isDark),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  trHighStartsAt(
                    context,
                    threshold,
                    tr(context, kDisclaimer),
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.muted),
                ),
              ],
            ),
          ),
          Section(
            title: tr(context, 'Evidence / model signals'),
            child: Column(
              children: [
                _signal(
                  tr(context, 'Activity deviation'),
                  e.signals['file'] ?? 0,
                  c,
                ),
                _signal(
                  tr(context, 'Timeline gap'),
                  e.signals['time'] ?? 0,
                  c,
                ),
                _signal(
                  tr(context, 'Device pattern'),
                  e.signals['device'] ?? 0,
                  c,
                ),
                Row(
                  children: [
                    Expanded(child: Text(tr(context, 'Decision status'))),
                    StatusBadge(
                      e.caseStatus == 'Pending' ? 'Unverified' : e.caseStatus,
                    ),
                  ],
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.insights),
            label: Text(tr(context, 'Compare with normal behavior')),
            onPressed: () => _openBehavior(e.userId),
          ),
          const SizedBox(height: 12),
          if (p.canDecide) _decision(p) else _readOnlyNotice(p),
          Section(
            title: tr(context, 'Case details'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow(tr(context, 'Event'), e.id),
                InfoRow(tr(context, 'Department'), e.department),
                InfoRow(tr(context, 'Pattern'), e.pattern),
                InfoRow(tr(context, 'Occurred'), e.occurredAt),
                InfoRow(tr(context, 'Assigned to'), e.assignedTo),
                InfoRow(tr(context, 'Run ID'), e.runId),
                InfoRow(tr(context, 'Model version'), e.modelVersion),
                // The summary names real departments, so masked roles skip it.
                if (!p.isAnonymized) ...[
                  const SizedBox(height: 8),
                  Text(e.summary),
                ],
              ],
            ),
          ),
          if (p.canViewLogs) _logs(d.logs, c),
          if (p.canViewHistory) _history(d.history),
        ],
      ),
    );
  }

  Widget _signal(String label, int value, DwColors c) {
    final level = signalLevel(value);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text('$value', style: TextStyle(color: c.muted)),
              const SizedBox(width: 8),
              StatusBadge(level, level: level),
            ],
          ),
          const SizedBox(height: 6),
          ScoreBar(value: value, color: riskColor(level, isDark: c.isDark)),
        ],
      ),
    );
  }

  Widget _readOnlyNotice(Permissions p) => Notice(
    tr(
      context,
      p.isAnonymized
          ? 'Read-only access. Case details and activity logs are hidden for your role.'
          : 'Read-only access. Your role cannot record case decisions.',
    ),
    icon: Icons.lock_outline,
  );

  Widget _decision(Permissions p) => Section(
    title: tr(context, 'Decision note'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final s in _noteStarters)
              ActionChip(
                label: Text(s.substring(0, s.length - 1)),
                onPressed: _submitting ? null : () => _addStarter(s),
              ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          key: const Key('decision-note'),
          focusNode: _noteFocus,
          controller: _note,
          minLines: 3,
          maxLines: 6,
          enabled: !_submitting,
          onChanged: (_) {
            if (_noteError != null) setState(() => _noteError = null);
          },
          decoration: InputDecoration(
            hintText: tr(
              context,
              'What did you verify, and why this decision?',
            ),
            helperText: tr(
              context,
              'Required. Saved permanently in the audit trail.',
            ),
            errorText: _noteError,
          ),
        ),
        const SizedBox(height: 14),
        if (_submitError != null)
          Notice(_submitError!, icon: Icons.error_outline, isError: true),
        FilledButton(
          onPressed: _submitting
              ? null
              : () => _submit('open_review', tr(context, 'Review opened.')),
          child: Text(tr(context, _submitting ? 'Saving…' : 'Open review')),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _submitting
              ? null
              : () => _submit(
                  'keep_monitoring',
                  tr(context, 'Case kept under monitoring.'),
                ),
          child: Text(tr(context, 'Keep monitoring')),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          key: const Key('escalate-case'),
          onPressed: _submitting
              ? null
              : () => _confirmAction(
                  action: 'escalate',
                  title: 'Escalate this case?',
                  message:
                      'It will be flagged as Escalated for Security Manager review.',
                  confirmLabel: 'Escalate case',
                  doneMessage: 'Case escalated.',
                ),
          child: Text(tr(context, 'Escalate case')),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          key: const Key('mark-false-positive'),
          onPressed: _submitting
              ? null
              : () => _confirmAction(
                  action: 'mark_false_positive',
                  title: 'Mark as false positive?',
                  message:
                      'This dismisses the alert and records your rationale in the audit trail.',
                  confirmLabel: 'Mark false positive',
                  doneMessage: 'Marked as false positive.',
                ),
          child: Text(tr(context, 'Mark false positive')),
        ),
        if (p.canCloseCase) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _submitting
                ? null
                : () => _confirmAction(
                    action: 'close_case',
                    title: 'Close this case?',
                    message: 'It leaves the open queue on Web and Mobile.',
                    confirmLabel: 'Close case',
                    doneMessage: 'Case closed.',
                  ),
            child: Text(tr(context, 'Close case')),
          ),
        ],
      ],
    ),
  );

  Widget _logs(List<RelatedLog> logs, DwColors c) => Section(
    title: tr(context, 'Related activity'),
    child: logs.isEmpty
        ? Text(tr(context, 'No related activity in this scenario.'))
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (logs.any((l) => l.id != null))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    tr(context, 'Tap a log entry to inspect raw evidence'),
                    style: TextStyle(color: c.muted, fontSize: 12),
                  ),
                ),
              DividedColumn(
                children: [
                  for (final l in logs)
                    LogTile(
                      l,
                      onTap: l.id == null
                          ? null
                          : () => showRawLogSheet(context, widget.state, l),
                    ),
                ],
              ),
            ],
          ),
  );

  Widget _history(List<HistoryEntry> history) => Section(
    title: tr(context, 'Decision history'),
    child: history.isEmpty
        ? Text(tr(context, 'No decisions recorded yet.'))
        : DividedColumn(children: [for (final h in history) HistoryTile(h)]),
  );
}
