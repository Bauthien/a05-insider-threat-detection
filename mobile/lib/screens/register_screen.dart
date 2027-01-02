import 'package:flutter/material.dart';

import '../api_client.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../widgets.dart';

/// Self-registration screen mirroring Web `/register` (`POST /api/auth/register`).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    required this.state,
    required this.initialServer,
  });

  final AppState state;
  final String initialServer;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  late final _server = TextEditingController(text: widget.initialServer);
  final _username = TextEditingController();
  final _displayName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _busy = false, _showPassword = false;
  String? _error;

  static final _usernamePattern = RegExp(r'^[A-Za-z0-9._-]{3,32}$');
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _displayName.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final username = _username.text.trim();
    final email = _email.text.trim();
    final password = _password.text;
    final confirm = _confirm.text;

    if (!_usernamePattern.hasMatch(username)) {
      setState(
        () => _error = tr(
          context,
          'Username must be 3–32 characters using letters, numbers, ".", "_", or "-".',
        ),
      );
      return;
    }
    if (email.isNotEmpty && !_emailPattern.hasMatch(email)) {
      setState(
        () => _error = tr(context, 'Please enter a valid email address.'),
      );
      return;
    }
    if (password.length < 6) {
      setState(
        () => _error = tr(context, 'Password must be at least 6 characters.'),
      );
      return;
    }
    if (password != confirm) {
      setState(
        () =>
            _error = tr(context, 'Password and confirmation do not match.'),
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.register(
        baseUrl: _server.text,
        username: username,
        displayName: _displayName.text,
        email: email,
        password: password,
        confirmPassword: confirm,
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr(context, 'Create account')),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: ThemeLangControls(state: widget.state),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            tr(context, 'Create a DataWatch account'),
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              context,
              'New self-registered accounts start with Viewer (read-only) access.',
            ),
            style: TextStyle(color: DwColors.of(context).muted),
          ),
          const SizedBox(height: 20),
          if (_error != null)
            Notice(_error!, icon: Icons.error_outline, isError: true),
          TextField(
            key: const Key('reg-username'),
            controller: _username,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: tr(context, 'Username'),
              helperText: tr(context, '3–32 chars: letters, numbers, . _ -'),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('reg-display-name'),
            controller: _displayName,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: tr(context, 'Display name'),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('reg-email'),
            controller: _email,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: tr(context, 'Email (optional, for password reset)'),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('reg-password'),
            controller: _password,
            obscureText: !_showPassword,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: tr(context, 'Password'),
              helperText: tr(context, 'Minimum 6 characters'),
              suffixIcon: IconButton(
                tooltip: tr(
                  context,
                  _showPassword ? 'Hide password' : 'Show password',
                ),
                icon: Icon(
                  _showPassword ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('reg-confirm'),
            controller: _confirm,
            obscureText: !_showPassword,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: tr(context, 'Confirm password'),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            key: const Key('reg-server'),
            controller: _server,
            autocorrect: false,
            keyboardType: TextInputType.url,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: tr(context, 'Server address'),
              helperText: tr(context, 'Example: 192.168.1.5:8000'),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('reg-submit'),
            onPressed: _busy ? null : _submit,
            child: Text(
              tr(context, _busy ? 'Creating account…' : 'Create account'),
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(tr(context, 'Already have an account? Sign in')),
          ),
        ],
      ),
    ),
  );
}
