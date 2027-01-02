import 'package:flutter/material.dart';

import '../api_client.dart';
import '../app_state.dart';
import '../i18n.dart';
import '../widgets.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

/// Public demo accounts seeded by the backend (matching Web Quick Demo Account).
const _demoAccounts = [
  ('Admin', 'Runs the demo, no case decisions', 'admin', '123'),
  ('Analyst', 'Reviews cases', 'analyst', 'Analyst@123'),
  ('Manager', 'Reviews and closes cases', 'manager', 'Manager@123'),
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
  bool _busy = false, _showPassword = false, _showServerConfig = false;
  late String? _error = widget.state.signedOutReason;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_syncSignedOutError);
  }

  void _syncSignedOutError() {
    final reason = widget.state.signedOutReason;
    if (mounted && reason != null && reason != _error) {
      setState(() => _error = reason);
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_syncSignedOutError);
    _server.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      setState(
        () => _error = tr(context, 'Enter your username and password.'),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _successMessage = null;
    });
    try {
      await widget.state.login(_server.text, _username.text, _password.text);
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
      _successMessage = null;
    });
    try {
      await widget.state.startSocialLogin(_server.text, provider);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRegister() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterScreen(
          state: widget.state,
          initialServer: _server.text,
        ),
      ),
    );
  }

  Future<void> _openForgotPassword() async {
    final resetOk = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ForgotPasswordScreen(
          state: widget.state,
          initialServer: _server.text,
        ),
      ),
    );
    if (resetOk == true && mounted) {
      setState(() {
        _error = null;
        _successMessage = tr(
          context,
          'Password reset complete. Sign in with your new password.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            // Top bar matching Web: RBAC badge + circular Sun/Moon & VN/US toggles
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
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
                    tr(context, 'RBAC ACCESS PORTAL'),
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: kPrimary,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                ThemeLangControls(state: widget.state),
              ],
            ),
            const SizedBox(height: 14),
            // Main Login Card matching Web portal aesthetics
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
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.shield_outlined,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'DataWatch',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                tr(context, 'Insider Risk DSS'),
                                style: TextStyle(color: c.muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      tr(context, 'Sign in to DataWatch'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tr(
                        context,
                        'Authenticate with your portal credentials to access your role-scoped workspace.',
                      ),
                      style: TextStyle(color: c.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 18),
                    if (_successMessage != null)
                      Notice(
                        _successMessage!,
                        icon: Icons.check_circle_outline,
                        isSuccess: true,
                      ),
                    if (_error != null)
                      Notice(_error!, icon: Icons.error_outline, isError: true),
                    Text(
                      tr(context, 'Username'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('username'),
                      controller: _username,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'admin / analyst / manager / viewer',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          tr(context, 'Password'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        InkWell(
                          key: const Key('open-forgot-password'),
                          onTap: _busy ? null : _openForgotPassword,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              tr(context, 'Forgot password?'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: kPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      key: const Key('password'),
                      controller: _password,
                      obscureText: !_showPassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: '••••••••',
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
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(
                        tr(context, _busy ? 'Signing in…' : 'Sign in'),
                      ),
                    ),
                    const SizedBox(height: 18),
                    // Divider + Google / Facebook / Zalo Social Login (matching Web)
                    Row(
                      children: [
                        Expanded(child: Divider(color: c.border)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            tr(context, 'Or continue with'),
                            style: TextStyle(
                              color: c.muted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: c.border)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SocialLoginRow(enabled: !_busy, onSelect: _socialLogin),
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        context,
                        'Powered by Firebase Authentication & Zalo OAuth v4',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.muted, fontSize: 11),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        Text(
                          tr(context, "Don't have an account?"),
                          style: TextStyle(color: c.muted, fontSize: 12.5),
                        ),
                        InkWell(
                          key: const Key('open-register'),
                          onTap: _busy ? null : _openRegister,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Text(
                              tr(context, 'Create an account'),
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
                    const SizedBox(height: 18),
                    Divider(color: c.border),
                    const SizedBox(height: 12),
                    // Quick Demo Account 2x2 Grid (matching Web)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [
                        Text(
                          tr(context, 'QUICK DEMO ACCOUNT'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        Text(
                          tr(context, 'Tap to auto-sign in'),
                          style: TextStyle(color: c.muted, fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, box) {
                        final twoCols = box.maxWidth >= 260;
                        final cardWidth = twoCols
                            ? (box.maxWidth - 10) / 2
                            : box.maxWidth;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final (role, detail, username, password)
                                in _demoAccounts)
                              SizedBox(
                                width: cardWidth,
                                child: _DemoCard(
                                  role: role,
                                  username: username,
                                  detail: tr(context, detail),
                                  enabled: !_busy,
                                  onTap: () {
                                    _username.text = username;
                                    _password.text = password;
                                    _submit();
                                  },
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    // Compact collapsible server address (hidden by default so Login matches Web)
                    InkWell(
                      key: const Key('toggle-server-config'),
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => setState(
                        () => _showServerConfig = !_showServerConfig,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 4,
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.dns_outlined, size: 15, color: c.muted),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${tr(context, 'Server address')}: ${_server.text}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: c.muted, fontSize: 11.5),
                              ),
                            ),
                            Icon(
                              _showServerConfig
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                              size: 18,
                              color: c.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_showServerConfig) ...[
                      const SizedBox(height: 6),
                      TextField(
                        key: const Key('server'),
                        controller: _server,
                        autocorrect: false,
                        keyboardType: TextInputType.url,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          helperText: tr(context, 'Example: 192.168.1.5:8000'),
                        ),
                      ),
                    ],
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

class _DemoCard extends StatelessWidget {
  const _DemoCard({
    required this.role,
    required this.username,
    required this.detail,
    required this.enabled,
    required this.onTap,
  });

  final String role, username, detail;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    return Material(
      color: c.elevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      role,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      username,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        color: c.muted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                detail,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.muted, fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
