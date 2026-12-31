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
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final query = _search.text.trim().toLowerCase();
    final found = [
      for (final c in state.cases)
        if ('${c.id} ${c.userId} ${c.pattern} ${c.logType}'
            .toLowerCase()
            .contains(query))
          c,
    ];
    final cases = [
      for (final c in found)
        if (_status == 'All' || c.caseStatus == _status) c,
    ];
    int count(String s) => s == 'All'
        ? found.length
        : found.where((c) => c.caseStatus == s).length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: TextField(
            key: const Key('case-search'),
            controller: _search,
            autocorrect: false,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search user, event or pattern',
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              for (final s in _statuses)
                if (s == 'All' || s == _status || count(s) > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('$s (${count(s)})'),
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
                        const Text(
                          'No cases match. Try another search or status.',
                        ),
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
