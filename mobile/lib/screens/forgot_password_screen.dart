import 'package:flutter/material.dart';

import '../api_client.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../models.dart';
import '../widgets.dart';

/// 3-step 6-digit Email OTP password reset mirroring Web `/forgot-password`.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    required this.state,
    required this.initialServer,
  });

  final AppState state;
  final String initialServer;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _server = TextEditingController(text: widget.initialServer);
  final _identifier = TextEditingController();
  final _code = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();

  int _step = 1;
  bool _busy = false, _showPassword = false;
  String? _error;
  PasswordResetRequestResult? _requestResult;

  @override
  void dispose() {
    _server.dispose();
    _identifier.dispose();
    _code.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (_busy) return;
    if (_identifier.text.trim().isEmpty) {
      setState(
        () =>
            _error = tr(context, 'Enter your registered email or username.'),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.state.requestPasswordReset(
        _server.text,
        _identifier.text,
      );
      if (!mounted) return;
      setState(() {
        _requestResult = res;
        _step = 2;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    if (_busy) return;
    final digits = _code.text.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(digits)) {
      setState(
        () => _error = tr(
          context,
          'Enter the exact 6-digit verification code.',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.state.verifyPasswordReset(
        _server.text,
        _identifier.text,
        digits,
      );
      if (!mounted) return;
      setState(() => _step = 3);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    if (_busy) return;
    if (_newPassword.text.length < 6) {
      setState(
        () => _error = tr(context, 'Password must be at least 6 characters.'),
      );
      return;
    }
    if (_newPassword.text != _confirmPassword.text) {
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
      await widget.state.resetPassword(
        baseUrl: _server.text,
        identifier: _identifier.text,
        code: _code.text.replaceAll(RegExp(r'\s+'), ''),
        newPassword: _newPassword.text,
        confirmPassword: _confirmPassword.text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    final stepTitle = switch (_step) {
      1 => tr(context, 'Step 1 of 3 · Request code'),
      2 => tr(context, 'Step 2 of 3 · Verify 6-digit code'),
      _ => tr(context, 'Step 3 of 3 · Set new password'),
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'Reset password')),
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
            Row(
              children: [
                for (final i in const [1, 2, 3]) ...[
                  if (i > 1) const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      height: 5,
                      decoration: BoxDecoration(
                        color: i <= _step ? kPrimary : c.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Text(
              stepTitle,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Notice(_error!, icon: Icons.error_outline, isError: true),
            if (_step == 1) ...[
              Text(
                tr(
                  context,
                  'Enter your registered email or username to receive a 6-digit OTP code.',
                ),
                style: TextStyle(color: c.muted),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('fp-identifier'),
                controller: _identifier,
                autocorrect: false,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: tr(context, 'Email or username'),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('fp-server'),
                controller: _server,
                autocorrect: false,
                keyboardType: TextInputType.url,
                onSubmitted: (_) => _requestCode(),
                decoration: InputDecoration(
                  labelText: tr(context, 'Server address'),
                  helperText: tr(context, 'Example: 192.168.1.5:8000'),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('fp-send'),
                onPressed: _busy ? null : _requestCode,
                child: Text(
                  tr(
                    context,
                    _busy ? 'Sending code…' : 'Send verification code',
                  ),
                ),
              ),
            ] else if (_step == 2) ...[
              if (_requestResult != null)
                Notice(
                  _requestResult!.message,
                  icon: Icons.mark_email_read_outlined,
                  isSuccess: true,
                ),
              if (_requestResult?.sandboxCode != null)
                Notice(
                  '${tr(context, 'Sandbox OTP (SMTP not configured):')} ${_requestResult!.sandboxCode}',
                  icon: Icons.developer_mode_outlined,
                ),
              TextField(
                key: const Key('fp-code'),
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 6,
                ),
                onSubmitted: (_) => _verifyCode(),
                decoration: InputDecoration(
                  labelText: tr(context, '6-digit verification code'),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('fp-verify'),
                onPressed: _busy ? null : _verifyCode,
                child: Text(
                  tr(context, _busy ? 'Verifying…' : 'Verify code'),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _step = 1;
                            _error = null;
                          }),
                    child: Text(tr(context, 'Back')),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _requestCode,
                    child: Text(tr(context, 'Resend code')),
                  ),
                ],
              ),
            ] else ...[
              TextField(
                key: const Key('fp-new-password'),
                controller: _newPassword,
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: tr(context, 'New password'),
                  helperText: tr(context, 'Minimum 6 characters'),
                  suffixIcon: IconButton(
                    tooltip: tr(
                      context,
                      _showPassword ? 'Hide password' : 'Show password',
                    ),
                    icon: Icon(
                      _showPassword ? Icons.visibility_off : Icons.visibility,
                    ),
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('fp-confirm-password'),
                controller: _confirmPassword,
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => _resetPassword(),
                decoration: InputDecoration(
                  labelText: tr(context, 'Confirm new password'),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                key: const Key('fp-reset'),
                onPressed: _busy ? null : _resetPassword,
                child: Text(
                  tr(context, _busy ? 'Updating…' : 'Update password'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
