import 'package:flutter/material.dart';

import '../app_state.dart';
import '../charts.dart';
import '../i18n.dart';
import '../models.dart';
import '../widgets.dart';

/// What this user normally does, compared with what they are doing now.
class BehaviorScreen extends StatefulWidget {
  const BehaviorScreen({super.key, required this.state, required this.userId});
  final AppState state;
  final String userId;

  @override
  State<BehaviorScreen> createState() => _BehaviorScreenState();
}

class _BehaviorScreenState extends State<BehaviorScreen> {
  late int _window = widget.state.overview?.state.windowDays ?? 5;
  String _type = 'All';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.userId} behavior')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WindowPicker(
              value: _window,
              onChanged: (w) => setState(() => _window = w),
            ),
            const SizedBox(height: 16),
            SyncedView<UserBehavior>(
              key: ValueKey(_window),
              state: widget.state,
              load: () => widget.state.loadBehavior(widget.userId, _window),
              builder: _content,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _content(UserBehavior b) {
    final c = DwColors.of(context);
    final masked = widget.state.permissions.isAnonymized;
    final logs = [
      for (final l in b.logs)
        if (_type == 'All' || l.logType == _type) l,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section(
          title: tr(context, 'Baseline vs current'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${b.department} · ${b.jobRole}',
                style: TextStyle(color: c.muted),
              ),
              const SizedBox(height: 10),
              BaselineChart(channels: b.channels),
            ],
          ),
        ),
        // The summary names real departments, so masked roles skip it.
        if (!masked)
          Section(
            title: tr(context, 'Context summary'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.summary),
                const SizedBox(height: 8),
                Text(
                  tr(context, kDisclaimer),
                  style: TextStyle(color: c.muted),
                ),
              ],
            ),
          ),
        if (b.restricted)
          Notice(
            tr(
              context,
              'Your role sees totals only. Individual events are hidden.',
            ),
            icon: Icons.lock_outline,
          )
        else
          Section(
            title: tr(context, 'Activity timeline'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in const [
                      'All',
                      'Logon',
                      'File',
                      'Device',
                      'Email',
                    ])
                      ChoiceChip(
                        label: Text(t == 'All' ? tr(context, 'All') : t),
                        selected: _type == t,
                        onSelected: (_) => setState(() => _type = t),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (logs.isEmpty)
                  Text(tr(context, 'No activity of this type.')),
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
          ),
      ],
    );
  }
}
