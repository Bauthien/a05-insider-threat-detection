import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets.dart';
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

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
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
                      child: const Text('Try again'),
                    ),
                    TextButton(
                      onPressed: state.logout,
                      child: const Text('Sign out and change server'),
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
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shield_outlined, color: kPrimary),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'DataWatch',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: StatusBadge('DEMO'),
          ),
        ],
      ),
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            label: 'Cases',
          ),
          NavigationDestination(icon: Icon(Icons.tune), label: 'Replay'),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
