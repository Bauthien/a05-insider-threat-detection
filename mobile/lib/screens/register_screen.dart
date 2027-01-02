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
  final _username = TextEditingController();
  final _displayName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _busy = false, _showPassword = false, _showConfirm = false;
  String? _error;

  static final _usernamePattern = RegExp(r'^[A-Za-z0-9._-]{3,32}$');
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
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
        baseUrl: widget.initialServer,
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

  Future<void> _socialLogin(String provider) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.startSocialLogin(widget.initialServer, provider);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'Create account')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ThemeLangControls(state: widget.state, compact: true),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            // Top badge matching Web `/register`
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.isDark
                        ? kPrimary.withValues(alpha: .18)
                        : const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: c.isDark
                          ? kPrimary.withValues(alpha: .35)
                          : const Color(0xFFDBEAFE),
                    ),
                  ),
                  child: Text(
                    tr(context, 'NEW ACCOUNT REGISTRATION'),
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: kPrimary,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.circle, size: 7, color: kPrimary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          tr(context, 'Least-Privilege RBAC · Viewer Default'),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: c.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Main Registration Card matching Web `/register`
            Material(
              color: c.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: c.border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr(context, 'Create your DataWatch account'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr(
                        context,
                        'Set up your credentials to access the security monitoring workspace.',
                      ),
                      style: TextStyle(color: c.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Notice(_error!, icon: Icons.error_outline, isError: true),
                    // Full Name + Username (same order as Web)
                    Text(
                      tr(context, 'Full Name'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('reg-display-name'),
                      controller: _displayName,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'Nguyen Van A',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tr(context, 'Username'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('reg-username'),
                      controller: _username,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: 'nguyenvana',
                        isDense: true,
                        helperText: tr(
                          context,
                          '3–32 chars: letters, numbers, . _ -',
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tr(context, 'Email (optional)'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('reg-email'),
                      controller: _email,
                      autocorrect: false,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'you@company.com',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tr(context, 'Password'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('reg-password'),
                      controller: _password,
                      obscureText: !_showPassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: tr(context, 'Min. 6 characters'),
                        isDense: true,
                        suffixIcon: IconButton(
                          tooltip: tr(
                            context,
                            _showPassword ? 'Hide password' : 'Show password',
                          ),
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () =>
                              setState(() => _showPassword = !_showPassword),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      tr(context, 'Confirm password'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('reg-confirm'),
                      controller: _confirm,
                      obscureText: !_showConfirm,
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: tr(context, 'Re-enter password'),
                        isDense: true,
                        suffixIcon: IconButton(
                          tooltip: tr(
                            context,
                            _showConfirm ? 'Hide password' : 'Show password',
                          ),
                          icon: Icon(
                            _showConfirm
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () =>
                              setState(() => _showConfirm = !_showConfirm),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      key: const Key('reg-submit'),
                      onPressed: _busy ? null : _submit,
                      child: Text(
                        tr(
                          context,
                          _busy ? 'Creating account…' : 'Create account',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: Divider(color: c.border)),
                        Flexible(
                          flex: 4,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              tr(context, 'Or continue quickly with'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: c.muted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: c.border)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SocialLoginRow(enabled: !_busy, onSelect: _socialLogin),
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        Text(
                          tr(context, 'Already have an account?'),
                          style: TextStyle(color: c.muted, fontSize: 12.5),
                        ),
                        InkWell(
                          onTap: _busy ? null : () => Navigator.pop(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Text(
                              tr(context, 'Sign in'),
                              style: const TextStyle(
                                color: kPrimary,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
