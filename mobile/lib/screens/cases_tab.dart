import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets.dart';
import 'case_review_screen.dart';

class CasesTab extends StatefulWidget {
  const CasesTab({super.key, required this.state});
  final AppState state;

  @override
  State<CasesTab> createState() => _CasesTabState();
}

class _CasesTabState extends State<CasesTab> {
  static const _statuses = [
    'All',
    'Pending',
    'In Review',
    'Monitoring',
    'Escalated',
    'Closed',
    'Dismissed',
  ];
  String _status = 'All';

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final cases = [
      for (final c in state.cases)
        if (_status == 'All' || c.caseStatus == _status) c,
    ];
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              for (final s in _statuses)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s),
                    selected: _status == s,
                    onSelected: (_) => setState(() => _status = s),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: state.refresh,
            child: ListView(
              key: const PageStorageKey('cases'),
              padding: const EdgeInsets.all(16),
              children: [
                Section(
                  title: cases.length == 1 ? '1 case' : '${cases.length} cases',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (cases.isEmpty)
                        const Text('No cases have this status.'),
                      for (final (i, c) in cases.indexed) ...[
                        if (i > 0) const Divider(height: 1, color: kLine),
                        EventTile(
                          event: c,
                          onTap: () => openCase(context, state, c.id),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
