import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets.dart';
import 'audit_screen.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final user = state.user!;
    final info = state.overview!.state;
    final p = state.permissions;
    final sync = state.lastSync;
    String two(int n) => n.toString().padLeft(2, '0');

    return ListView(
      key: const PageStorageKey('profile'),
      padding: const EdgeInsets.all(16),
      children: [
        Section(
          title: user.displayName,
          child: Column(
            children: [
              InfoRow('Username', user.username),
              InfoRow('Role', user.roleLabel),
              InfoRow('Department', user.department),
            ],
          ),
        ),
        Section(
          title: 'Your access',
          child: Column(
            children: [
              InfoRow('Case decisions', p.canDecide ? 'Allowed' : 'Read-only'),
              InfoRow(
                'Close cases',
                p.canCloseCase ? 'Allowed' : 'Not allowed',
              ),
              InfoRow('Run replay', p.canRunReplay ? 'Allowed' : 'Not allowed'),
              InfoRow('Activity logs', p.canViewLogs ? 'Visible' : 'Hidden'),
              InfoRow(
                'Alert policy',
                p.canChangePolicy ? 'Can change' : 'Read-only',
              ),
            ],
          ),
        ),
        Section(
          title: 'Sync with Web',
          child: Column(
            children: [
              InfoRow('Run ID', info.runId),
              InfoRow('Model version', info.modelVersion),
              InfoRow('Server', state.api.baseUrl),
              if (sync != null)
                InfoRow(
                  'Last sync',
                  '${two(sync.hour)}:${two(sync.minute)}:${two(sync.second)}',
                ),
            ],
          ),
        ),
        if (p.canViewHistory) ...[
          FilledButton.icon(
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Open audit trail'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AuditScreen(state: state),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton(onPressed: state.logout, child: const Text('Sign out')),
      ],
    );
  }
}
