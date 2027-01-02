import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api_client.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../widgets.dart';
import 'audit_screen.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key, required this.state});
  final AppState state;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  Future<void> _copyJwt() async {
    final token = widget.state.api.token;
    if (token == null || token.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: token));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr(context, 'JWT Bearer token copied.'))),
    );
  }

  Future<void> _openChangePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;
    var busy = false;

    final updated = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text(tr(context, 'Change password')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (error != null)
                  Notice(error!, icon: Icons.error_outline, isError: true),
                TextField(
                  key: const Key('cp-current'),
                  controller: current,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Current password'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('cp-new'),
                  controller: next,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: tr(context, 'New password'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('cp-confirm'),
                  controller: confirmCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Confirm new password'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialog, false),
              child: Text(tr(context, 'Cancel')),
            ),
            FilledButton(
              key: const Key('cp-submit'),
              onPressed: busy
                  ? null
                  : () async {
                      if (next.text.length < 3) {
                        setModalState(
                          () => error = tr(
                            context,
                            'Password must be at least 6 characters.',
                          ),
                        );
                        return;
                      }
                      if (next.text != confirmCtrl.text) {
                        setModalState(
                          () => error = tr(
                            context,
                            'Password and confirmation do not match.',
                          ),
                        );
                        return;
                      }
                      setModalState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await widget.state.changePassword(
                          currentPassword: current.text,
                          newPassword: next.text,
                          confirmPassword: confirmCtrl.text,
                        );
                        if (dialog.mounted) Navigator.pop(dialog, true);
                      } on ApiException catch (e) {
                        setModalState(() {
                          busy = false;
                          error = e.message;
                        });
                      }
                    },
              child: Text(tr(context, busy ? 'Saving…' : 'Update password')),
            ),
          ],
        ),
      ),
    );
    current.dispose();
    next.dispose();
    confirmCtrl.dispose();
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(context, 'Password updated successfully.'))),
      );
    }
  }

  Future<void> _openRenameAccount() async {
    final user = widget.state.user!;
    final displayCtrl = TextEditingController(text: user.displayName);
    final usernameCtrl = TextEditingController(text: user.username);
    String? error;
    var busy = false;

    final updated = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text(tr(context, 'Rename account')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (error != null)
                  Notice(error!, icon: Icons.error_outline, isError: true),
                TextField(
                  key: const Key('rn-display'),
                  controller: displayCtrl,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Display name'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('rn-username'),
                  controller: usernameCtrl,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Username'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(dialog, false),
              child: Text(tr(context, 'Cancel')),
            ),
            FilledButton(
              key: const Key('rn-submit'),
              onPressed: busy
                  ? null
                  : () async {
                      setModalState(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        await widget.state.renameOwnAccount(
                          displayName: displayCtrl.text,
                          username: usernameCtrl.text,
                        );
                        if (dialog.mounted) Navigator.pop(dialog, true);
                      } on ApiException catch (e) {
                        setModalState(() {
                          busy = false;
                          error = e.message;
                        });
                      }
                    },
              child: Text(tr(context, busy ? 'Saving…' : 'Save account name')),
            ),
          ],
        ),
      ),
    );
    displayCtrl.dispose();
    usernameCtrl.dispose();
    if (updated == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(context, 'Account name updated.'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final user = state.user!;
    final info = state.overview!.state;
    final p = state.permissions;
    final sync = state.lastSync;
    final c = DwColors.of(context);
    String two(int n) => n.toString().padLeft(2, '0');

    return ListView(
      key: const PageStorageKey('profile'),
      padding: const EdgeInsets.all(16),
      children: [
        Section(
          title: user.displayName,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoRow(tr(context, 'Username'), user.username),
              InfoRow(tr(context, 'Role'), user.roleLabel),
              InfoRow(tr(context, 'Department'), user.department),
              const SizedBox(height: 10),
              if (p.canRenameOwnAccount)
                OutlinedButton.icon(
                  key: const Key('open-rename-account'),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(tr(context, 'Rename account')),
                  onPressed: _openRenameAccount,
                )
              else
                Text(
                  tr(context, 'Only System Admin can rename login accounts.'),
                  style: TextStyle(color: c.muted, fontSize: 12),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('open-change-password'),
                icon: const Icon(Icons.lock_reset_outlined),
                label: Text(tr(context, 'Change password')),
                onPressed: _openChangePassword,
              ),
            ],
          ),
        ),
        Section(
          title: tr(context, 'Appearance & language'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(context, 'Theme'), style: TextStyle(color: c.muted)),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<ThemeMode>(
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: const Icon(Icons.light_mode_outlined),
                      label: Text(tr(context, 'Light')),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: const Icon(Icons.dark_mode_outlined),
                      label: Text(tr(context, 'Dark')),
                    ),
                  ],
                  selected: {state.themeMode},
                  onSelectionChanged: (s) => state.setThemeMode(s.first),
                ),
              ),
              const SizedBox(height: 14),
              Text(tr(context, 'Language'), style: TextStyle(color: c.muted)),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<AppLang>(
                  segments: const [
                    ButtonSegment(value: AppLang.en, label: Text('English')),
                    ButtonSegment(value: AppLang.vi, label: Text('Tiếng Việt')),
                  ],
                  selected: {state.lang},
                  onSelectionChanged: (s) => state.setLang(s.first),
                ),
              ),
            ],
          ),
        ),
        Section(
          title: tr(context, 'Your access'),
          child: Column(
            children: [
              InfoRow(
                tr(context, 'Case decisions'),
                tr(context, p.canDecide ? 'Allowed' : 'Read-only'),
              ),
              InfoRow(
                tr(context, 'Close cases'),
                tr(context, p.canCloseCase ? 'Allowed' : 'Not allowed'),
              ),
              InfoRow(
                tr(context, 'Run replay'),
                tr(context, p.canRunReplay ? 'Allowed' : 'Not allowed'),
              ),
              InfoRow(
                tr(context, 'Activity logs'),
                tr(context, p.canViewLogs ? 'Visible' : 'Hidden'),
              ),
              InfoRow(
                tr(context, 'Raw log detail'),
                tr(context, p.canViewRawDetail ? 'Allowed' : 'Restricted'),
              ),
              InfoRow(
                tr(context, 'Alert policy'),
                tr(context, p.canChangePolicy ? 'Can change' : 'Read-only'),
              ),
              InfoRow(
                tr(context, 'Rename account'),
                tr(context, p.canRenameOwnAccount ? 'Allowed' : 'Restricted'),
              ),
            ],
          ),
        ),
        Section(
          title: tr(context, 'Sync with Web'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoRow(tr(context, 'Run ID'), info.runId),
              InfoRow(tr(context, 'Model version'), info.modelVersion),
              InfoRow(tr(context, 'Server'), state.api.baseUrl),
              if (sync != null)
                InfoRow(
                  tr(context, 'Last sync'),
                  '${two(sync.hour)}:${two(sync.minute)}:${two(sync.second)}',
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.key_outlined),
                label: Text(tr(context, 'Copy JWT token')),
                onPressed: _copyJwt,
              ),
            ],
          ),
        ),
        if (p.canViewHistory) ...[
          FilledButton.icon(
            icon: const Icon(Icons.fact_check_outlined),
            label: Text(tr(context, 'Open audit trail')),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AuditScreen(state: state),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton(
          onPressed: state.logout,
          child: Text(tr(context, 'Sign out')),
        ),
      ],
    );
  }
}
