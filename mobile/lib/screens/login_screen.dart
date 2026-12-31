import 'package:flutter/material.dart';

import '../api_client.dart';
import '../app_state.dart';
import '../widgets.dart';

/// Public demo accounts seeded by the backend (also listed on the Web login).
const _demoAccounts = [
  ('Analyst', 'Reviews cases', 'analyst', 'Analyst@123'),
  ('Manager', 'Reviews and closes cases', 'manager', 'Manager@123'),
  ('Admin', 'Runs the demo, no case decisions', 'admin', '123'),
  ('Viewer', 'Sees anonymized data only', 'viewer', 'Viewer@123'),
];

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.state});
  final AppState state;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _server = TextEditingController(text: widget.state.api.baseUrl);
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _showPassword = false;
  late String? _error = widget.state.signedOutReason;

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your username and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.login(_server.text, _username.text, _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
        children: [
          const Row(
            children: [
              Icon(Icons.shield_outlined, color: kPrimary, size: 36),
              SizedBox(width: 10),
              Text(
                'DataWatch',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Insider risk monitoring. Research demo with synthetic data.',
            style: TextStyle(color: kMuted),
          ),
          const SizedBox(height: 28),
          if (_error != null)
            Notice(_error!, icon: Icons.error_outline, isError: true),
          TextField(
            key: const Key('username'),
            controller: _username,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Username'),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('password'),
            controller: _password,
            obscureText: !_showPassword,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Password',
              suffixIcon: IconButton(
                tooltip: _showPassword ? 'Hide password' : 'Show password',
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('server'),
            controller: _server,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Server address',
              helperText: 'Example: 192.168.1.5:8000',
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Signing in…' : 'Sign in'),
          ),
          const SizedBox(height: 28),
          const Text(
            'Or sign in with a demo account',
            style: TextStyle(color: kMuted),
          ),
          const SizedBox(height: 8),
          Material(
            color: Colors.white,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: kLine),
            ),
            child: Column(
              children: [
                for (final (role, detail, username, password) in _demoAccounts)
                  ListTile(
                    enabled: !_busy,
                    title: Text(role),
                    subtitle: Text(detail),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      _username.text = username;
                      _password.text = password;
                      _submit();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
