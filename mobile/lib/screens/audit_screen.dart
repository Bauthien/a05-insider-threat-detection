import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../models.dart';
import '../widgets.dart';

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key, required this.state});
  final AppState state;

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  String _platform = 'All';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr(context, 'Audit trail'))),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: SyncedView<AuditTrail>(
          state: widget.state,
          load: widget.state.loadAudit,
          builder: _content,
        ),
      ),
    ),
  );

  Widget _content(AuditTrail a) {
    final c = DwColors.of(context);
    final entries = [
      for (final e in a.entries)
        if (_platform == 'All' || e.platform == _platform) e,
    ];
    final counts = {'All': a.total, 'Web': a.web, 'Mobile': a.mobile};
    return Section(
      title: tr(context, a.ownOnly ? 'Your actions' : 'All actions'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final MapEntry(key: name, value: count) in counts.entries)
                ChoiceChip(
                  label: Text(
                    '${name == 'All' ? tr(context, 'All') : name} ($count)',
                  ),
                  selected: _platform == name,
                  onSelected: (_) => setState(() => _platform = name),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty) Text(tr(context, 'No actions recorded yet.')),
          DividedColumn(
            children: [
              for (final e in entries) HistoryTile(e, showEvent: true),
            ],
          ),
          if (a.total > a.entries.length) ...[
            const SizedBox(height: 16),
            Text(
              trShowingLatest(context, a.entries.length),
              style: TextStyle(color: c.muted),
            ),
          ],
        ],
      ),
    );
  }
}
