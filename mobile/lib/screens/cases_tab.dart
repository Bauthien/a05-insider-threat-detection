import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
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
    final c = DwColors.of(context);
    final query = _search.text.trim().toLowerCase();
    final found = [
      for (final item in state.cases)
        if ('${item.id} ${item.userId} ${item.pattern} ${item.logType}'
            .toLowerCase()
            .contains(query))
          item,
    ];
    final cases = [
      for (final item in found)
        if (_status == 'All' || item.caseStatus == _status) item,
    ];
    int count(String s) => s == 'All'
        ? found.length
        : found.where((item) => item.caseStatus == s).length;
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
              hintText: tr(context, 'Search user, event or pattern'),
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: tr(context, 'Clear search'),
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
                      label: Text('${trRiskStatus(context, s)} (${count(s)})'),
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
                  title: trCasesCount(context, cases.length),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (cases.isEmpty)
                        Text(
                          tr(
                            context,
                            'No cases match. Try another search or status.',
                          ),
                        ),
                      for (final (i, item) in cases.indexed) ...[
                        if (i > 0) Divider(height: 1, color: c.border),
                        EventTile(
                          event: item,
                          onTap: () => openCase(context, state, item.id),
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
