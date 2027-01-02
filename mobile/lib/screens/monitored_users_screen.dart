import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../models.dart';
import '../widgets.dart';
import 'behavior_screen.dart';

/// Directory of the 25 synthetic monitored users mirroring Web `/monitored-users`.
class MonitoredUsersScreen extends StatefulWidget {
  const MonitoredUsersScreen({super.key, required this.state});
  final AppState state;

  @override
  State<MonitoredUsersScreen> createState() => _MonitoredUsersScreenState();
}

class _MonitoredUsersScreenState extends State<MonitoredUsersScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Monitored users'))),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                key: const Key('monitored-search'),
                controller: _search,
                autocorrect: false,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: tr(context, 'Search user, department or role'),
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
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: SyncedView<List<MonitoredUserItem>>(
                  state: widget.state,
                  load: widget.state.loadMonitoredUsers,
                  builder: (users) {
                    final filtered = [
                      for (final u in users)
                        if (query.isEmpty ||
                            '${u.userId} ${u.department} ${u.jobRole}'
                                .toLowerCase()
                                .contains(query))
                          u,
                    ];
                    final c = DwColors.of(context);
                    return Section(
                      title:
                          '${tr(context, 'Monitored users')} (${filtered.length})',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (filtered.isEmpty)
                            Text(tr(context, 'No monitored users match.')),
                          for (final (i, u) in filtered.indexed) ...[
                            if (i > 0) Divider(height: 1, color: c.border),
                            InkWell(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => BehaviorScreen(
                                    state: widget.state,
                                    userId: u.userId,
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            u.userId,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${u.department} · ${u.jobRole}',
                                            style: TextStyle(
                                              color: c.muted,
                                              fontSize: 13,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            children: [
                                              StatusBadge(
                                                u.risk,
                                                level: u.risk,
                                              ),
                                              StatusBadge(u.monitoringStatus),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '${u.score}',
                                          style: TextStyle(
                                            fontSize: 22,
                                            fontWeight: FontWeight.w700,
                                            color: riskColor(
                                              u.risk,
                                              isDark: c.isDark,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          '${u.anomalyCount} ${tr(context, 'Anomalies').toLowerCase()}',
                                          style: TextStyle(
                                            color: c.muted,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(Icons.chevron_right, color: c.muted),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
