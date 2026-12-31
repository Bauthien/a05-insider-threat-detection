import 'package:flutter/material.dart';

import '../app_state.dart';
import '../charts.dart';
import '../models.dart';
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

  void _toggle(String risk) =>
      setState(() => _risk = _risk == risk ? 'All' : risk);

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
          _summary(o),
          Section(
            title: _risk == 'All' ? 'Review list' : 'Review list: $_risk',
            trailing: _risk == 'All'
                ? null
                : TextButton(
                    onPressed: () => _toggle(_risk),
                    child: const Text('Show all'),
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
          Section(
            title: 'Activity deviation over time',
            child: TrendChart(points: o.trend),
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
        ],
      ),
    );
  }

  Widget _summary(Overview o) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: kInk,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Signals to review',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        const SizedBox(height: 6),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          children: [
            Text(
              '${o.high}',
              key: const Key('signal-count'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 48,
                height: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'scored ${o.state.threshold} or higher\n'
                '${o.openCases} open ${o.openCases == 1 ? 'case' : 'cases'}',
                style: const TextStyle(color: Color(0xFFCBD5E1)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final (i, (risk, count)) in [
              ('High', o.high),
              ('Medium', o.medium),
              ('Low', o.low),
            ].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _riskTile(risk, count)),
            ],
          ],
        ),
      ],
    ),
  );

  /// Tapping a level filters the list below; tapping it again clears it.
  Widget _riskTile(String risk, int count) {
    final selected = _risk == risk;
    final fg = selected ? riskColor(risk) : Colors.white;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? Colors.white : Colors.white.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: Key('risk-$risk'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _toggle(risk),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                Text(
                  '$count',
                  style: TextStyle(
                    color: fg,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                FittedBox(
                  child: Text(risk, style: TextStyle(color: fg)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
