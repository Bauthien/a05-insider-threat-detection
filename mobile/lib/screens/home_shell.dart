import 'package:flutter/material.dart';

import '../app_state.dart';
import '../i18n.dart';
import '../models.dart';
import '../widgets.dart';
import 'case_review_screen.dart';
import 'cases_tab.dart';
import 'overview_tab.dart';
import 'profile_tab.dart';
import 'replay_tab.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.state});
  final AppState state;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  SystemInfo? _known;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_announceChanges);
  }

  @override
  void dispose() {
    widget.state.removeListener(_announceChanges);
    super.dispose();
  }

  /// Runs and policy are shared, so say so when they change, whoever did it.
  void _announceChanges() {
    final now = widget.state.overview?.state;
    final before = _known;
    _known = now;
    if (now == null || before == null || !mounted) return;
    final messages = [
      if (now.runId != before.runId) 'New run: ${now.runId}.',
      if (now.threshold != before.threshold)
        'Alert threshold is now ${now.threshold}.',
      if (now.windowDays != before.windowDays)
        'Time window is now ${windowLabel(now.windowDays)}.',
    ];
    if (messages.isEmpty) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(messages.join(' '))));
  }

  void _showWaiting(List<RiskEvent> waiting) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * .7,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              tr(context, 'Waiting for a decision'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (waiting.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  tr(context, 'Nothing is waiting. New cases appear here.'),
                ),
              ),
            for (final e in waiting)
              EventTile(
                event: e,
                onTap: () {
                  Navigator.pop(sheet);
                  openCase(context, widget.state, e.id);
                },
              ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final waiting = [
      for (final c in state.cases)
        if (c.caseStatus == 'Pending' || c.caseStatus == 'Escalated') c,
    ];
    final Widget body;
    if (state.overview == null) {
      body = Center(
        child: state.error == null
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(state.error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: state.refresh,
                      child: Text(tr(context, 'Try again')),
                    ),
                    TextButton(
                      onPressed: state.logout,
                      child: Text(tr(context, 'Sign out and change server')),
                    ),
                  ],
                ),
              ),
      );
    } else {
      body = Column(
        children: [
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Notice(
                'Showing older data. ${state.error}',
                icon: Icons.cloud_off,
                isError: true,
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                OverviewTab(state: state),
                CasesTab(state: state),
                ReplayTab(state: state),
                ProfileTab(state: state),
              ],
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_outlined, color: kPrimary),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                'DataWatch',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: [
          ThemeLangControls(state: state, compact: true),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: trWaitingTooltip(context, waiting.length),
            onPressed: state.overview == null
                ? null
                : () => _showWaiting(waiting),
            icon: Badge(
              isLabelVisible: waiting.isNotEmpty,
              label: Text('${waiting.length}'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(right: 10),
            child: StatusBadge('DEMO'),
          ),
        ],
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            label: tr(context, 'Home'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.folder_outlined),
            label: tr(context, 'Cases'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.play_circle_outline),
            label: tr(context, 'Replay'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            label: tr(context, 'Profile'),
          ),
        ],
      ),
    );
  }
}
