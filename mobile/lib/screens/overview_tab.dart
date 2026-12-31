import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets.dart';
import 'case_review_screen.dart';

class OverviewTab extends StatefulWidget {
  const OverviewTab({super.key, required this.state});
  final AppState state;

  @override
  State<OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<OverviewTab> {
  String _risk = 'All';

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final o = state.overview!;
    final events = [
      for (final e in o.events)
        if (_risk == 'All' || e.risk == _risk) e,
    ];

    return RefreshIndicator(
      onRefresh: state.refresh,
      child: ListView(
        key: const PageStorageKey('overview'),
        padding: const EdgeInsets.all(16),
        children: [
          RunStrip(o.state),
          Section(
            title: 'Signals to review',
            child: Row(
              children: [
                Text(
                  '${o.alerts}',
                  key: const Key('signal-count'),
                  style: const TextStyle(
                    fontSize: 44,
                    height: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      StatusBadge('${o.high} High', level: 'High'),
                      StatusBadge('${o.medium} Medium', level: 'Medium'),
                      StatusBadge('${o.openCases} open cases'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Section(
            title: 'Activity timeline',
            child: Column(
              children: [
                for (final p in state.timeline)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 56,
                          child: Text(
                            p.time,
                            style: const TextStyle(color: kMuted),
                          ),
                        ),
                        const Icon(Icons.circle, size: 8, color: kPrimary),
                        const SizedBox(width: 12),
                        Expanded(child: Text(p.label)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Section(
            title: 'Review list',
            trailing: PopupMenuButton<String>(
              tooltip: 'Filter by risk level',
              initialValue: _risk,
              onSelected: (v) => setState(() => _risk = v),
              itemBuilder: (_) => [
                for (final r in const ['All', 'High', 'Medium', 'Low'])
                  PopupMenuItem(value: r, child: Text(r)),
              ],
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.filter_list, size: 20, color: kPrimary),
                    const SizedBox(width: 6),
                    Text(
                      _risk == 'All' ? 'Filter' : 'Filter: $_risk',
                      style: const TextStyle(
                        color: kPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(kDisclaimer, style: TextStyle(color: kMuted)),
                if (events.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('No events match this filter.'),
                  ),
                for (final (i, e) in events.indexed) ...[
                  if (i > 0) const Divider(height: 1, color: kLine),
                  EventTile(
                    event: e,
                    onTap: () => openCase(context, state, e.id),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
