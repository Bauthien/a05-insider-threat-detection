import 'package:flutter/material.dart';

import '../app_state.dart';
import '../charts.dart';
import '../i18n.dart';
import '../models.dart';
import '../widgets.dart';
import 'case_review_screen.dart';
import 'monitored_users_screen.dart';

class OverviewTab extends StatefulWidget {
  const OverviewTab({super.key, required this.state});
  final AppState state;

  @override
  State<OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends State<OverviewTab> {
  String _risk = 'All';

  void _toggle(String risk) =>
      setState(() => _risk = _risk == risk ? 'All' : risk);

  void _openDirectory() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MonitoredUsersScreen(state: widget.state),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final o = state.overview!;
    final c = DwColors.of(context);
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
          _summary(o, c),
          if (o.users > 0 || o.anomaliesDetected > 0) _kpiRow(o, c),
          Section(
            title: _risk == 'All'
                ? tr(context, 'Review list')
                : '${tr(context, 'Review list')}: ${trRiskStatus(context, _risk)}',
            trailing: _risk == 'All'
                ? null
                : TextButton(
                    onPressed: () => _toggle(_risk),
                    child: Text(tr(context, 'Show all')),
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(context, kDisclaimer),
                  style: TextStyle(color: c.muted),
                ),
                if (events.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(tr(context, 'No events match this filter.')),
                  ),
                for (final (i, e) in events.indexed) ...[
                  if (i > 0) Divider(height: 1, color: c.border),
                  EventTile(
                    event: e,
                    onTap: () => openCase(context, state, e.id),
                  ),
                ],
              ],
            ),
          ),
          Section(
            title: tr(context, 'Activity deviation over time'),
            child: TrendChart(points: o.trend),
          ),
          Section(
            title: tr(context, 'Activity timeline'),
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
                            style: TextStyle(color: c.muted),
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
        ],
      ),
    );
  }

  Widget _kpiRow(Overview o, DwColors c) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: _miniKpi(
            c,
            key: const Key('kpi-monitored-users'),
            label: tr(context, 'Monitored users'),
            value: '${o.users}',
            icon: Icons.people_outline,
            onTap: _openDirectory,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _miniKpi(
            c,
            label: tr(context, 'Anomalies'),
            value: '${o.anomaliesDetected}',
            icon: Icons.bolt_outlined,
          ),
        ),
      ],
    ),
  );

  Widget _miniKpi(
    DwColors c, {
    Key? key,
    required String label,
    required String value,
    required IconData icon,
    VoidCallback? onTap,
  }) => Material(
    key: key,
    color: c.surface,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: c.border),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: kPrimary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (onTap != null) Icon(Icons.chevron_right, size: 18, color: c.muted),
          ],
        ),
      ),
    ),
  );

  Widget _summary(Overview o, DwColors c) {
    final name = widget.state.user?.displayName ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: c.isDark
            ? const LinearGradient(
                colors: [Color(0xFF161F30), Color(0xFF121826)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : const LinearGradient(
                colors: [Color(0xFFEFF6FF), Color(0xFFF8FAFC)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: c.isDark ? c.border : const Color(0xFFDCE7F7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (name.isNotEmpty) ...[
            Text(
              '${tr(context, 'Welcome')}, $name!',
              style: TextStyle(
                color: c.ink,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
          ],
          Text(
            tr(context, 'Signals to review'),
            style: TextStyle(
              color: c.muted,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            children: [
              Text(
                '${o.high}',
                key: const Key('signal-count'),
                style: TextStyle(
                  color: c.ink,
                  fontSize: 44,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${trScoredAtLeast(context, o.state.threshold)}\n'
                  '${trOpenCases(context, o.openCases)}',
                  style: TextStyle(color: c.muted, fontSize: 12.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (i, (risk, count, accent)) in [
                ('High', o.high, const Color(0xFFDC2626)),
                ('Medium', o.medium, const Color(0xFFF59E0B)),
                ('Low', o.low, const Color(0xFF16A34A)),
              ].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _riskTile(risk, count, accent, c)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// Tapping a level filters the list below; tapping it again clears it.
  Widget _riskTile(String risk, int count, Color accent, DwColors c) {
    final selected = _risk == risk;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? accent : c.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? accent : c.border),
        ),
        child: InkWell(
          key: Key('risk-$risk'),
          onTap: () => _toggle(risk),
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: accent, width: 3.5)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count',
                  style: TextStyle(
                    color: selected ? Colors.white : c.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  child: Text(
                    trRiskStatus(context, risk),
                    style: TextStyle(
                      color: selected ? Colors.white : c.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
