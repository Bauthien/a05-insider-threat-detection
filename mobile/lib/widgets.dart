import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'api_client.dart';
import 'app_state.dart';
import 'i18n.dart';
import 'models.dart';

const kPrimary = Color(0xFF2563EB); // same blue as the Web portal
const kInk = Color(0xFF0F172A);
const kMuted = Color(0xFF64748B);
const kLine = Color(0xFFE6ECF5);
const kCanvas = Color(0xFFF4F7FB);

// Dark Graphite tokens matching Web portal (app.css html.dw-dark)
const kDarkCanvas = Color(0xFF0D1117);
const kDarkSurface = Color(0xFF161B22);
const kDarkElevated = Color(0xFF1D232D);
const kDarkLine = Color(0xFF28303D);
const kDarkInk = Color(0xFFE6EDF3);
const kDarkMuted = Color(0xFF8B949E);

const kDisclaimer = 'Illustrative score; not a verdict';

/// Theme-aware palette helper so every screen & chart matches Light / Dark Graphite.
class DwColors {
  const DwColors({
    required this.isDark,
    required this.canvas,
    required this.surface,
    required this.elevated,
    required this.border,
    required this.ink,
    required this.muted,
    required this.heroBg,
  });

  final bool isDark;
  final Color canvas, surface, elevated, border, ink, muted, heroBg;

  static const light = DwColors(
    isDark: false,
    canvas: kCanvas,
    surface: Colors.white,
    elevated: Color(0xFFF8FAFC),
    border: kLine,
    ink: kInk,
    muted: kMuted,
    heroBg: Color(0xFF172B4D),
  );

  static const dark = DwColors(
    isDark: true,
    canvas: kDarkCanvas,
    surface: kDarkSurface,
    elevated: kDarkElevated,
    border: kDarkLine,
    ink: kDarkInk,
    muted: kDarkMuted,
    heroBg: Color(0xFF161F30),
  );

  static DwColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

ThemeData buildTheme({Brightness brightness = Brightness.light}) {
  final isDark = brightness == Brightness.dark;
  final c = isDark ? DwColors.dark : DwColors.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: kPrimary,
    primary: isDark ? const Color(0xFF3B82F6) : kPrimary,
    brightness: brightness,
    surface: c.surface,
  );
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(10)),
  );
  final baseText = isDark
      ? ThemeData.dark().textTheme
      : ThemeData.light().textTheme;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.canvas,
    dividerColor: c.border,
    textTheme: baseText.apply(bodyColor: c.ink, displayColor: c.ink),
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      foregroundColor: c.ink,
      shape: Border(bottom: BorderSide(color: c.border)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.surface,
      indicatorColor: isDark
          ? kPrimary.withValues(alpha: .28)
          : const Color(0xFFEFF6FF),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface),
    dialogTheme: DialogThemeData(backgroundColor: c.surface),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? c.elevated : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: c.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: shape,
        side: BorderSide(color: c.border),
      ),
    ),
  );
}

(Color bg, Color fg) _riskColors(String level, {bool isDark = false}) {
  if (isDark) {
    return switch (level) {
      'Critical' ||
      'High' ||
      'Elevated' => (const Color(0xFF451A1A), const Color(0xFFFCA5A5)),
      'Medium' || 'Check' => (const Color(0xFF422D0C), const Color(0xFFFCD34D)),
      'Low' || 'Normal' => (const Color(0xFF0E3424), const Color(0xFF6EE7B7)),
      _ => (const Color(0xFF212834), const Color(0xFFCBD5E1)),
    };
  }
  return switch (level) {
    'Critical' ||
    'High' ||
    'Elevated' => (const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
    'Medium' || 'Check' => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
    'Low' || 'Normal' => (const Color(0xFFD1FAE5), const Color(0xFF065F46)),
    _ => (const Color(0xFFE2E8F0), const Color(0xFF334155)),
  };
}

Color riskColor(String level, {bool isDark = false}) =>
    _riskColors(level, isDark: isDark).$2;

/// A label is always text plus colour, never colour alone.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, this.level = ''});
  StatusBadge.risk(RiskEvent e, {super.key})
    : text = '${e.risk} / ${e.action}',
      level = e.risk;

  final String text, level;

  @override
  Widget build(BuildContext context) {
    final isDark = DwColors.of(context).isDark;
    final (bg, fg) = _riskColors(level, isDark: isDark);
    final display = text.contains(' / ')
        ? text.split(' / ').map((s) => trRiskStatus(context, s)).join(' / ')
        : trRiskStatus(context, text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        display,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Circular Sun/Moon + VN/US Flag toggle pills matching the Web portal header.
class ThemeLangControls extends StatelessWidget {
  const ThemeLangControls({
    super.key,
    required this.state,
    this.compact = false,
  });
  final AppState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isDark = state.themeMode == ThemeMode.dark;
    final isVi = state.lang == AppLang.vi;
    final c = DwColors.of(context);
    final circleSize = compact ? 18.0 : 22.0;

    Widget pill({
      required Key key,
      required String tooltip,
      required VoidCallback onTap,
      required List<Widget> children,
    }) => Tooltip(
      message: tooltip,
      child: Material(
        color: c.elevated,
        shape: StadiumBorder(side: BorderSide(color: c.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 3 : 4,
              vertical: compact ? 2 : 3,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    );

    Widget circle({
      required bool active,
      required Color bg,
      required Widget child,
    }) => AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: circleSize,
      height: circleSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
        border: Border.all(
          color: active ? kPrimary : Colors.transparent,
          width: active ? 1.8 : 1,
        ),
      ),
      child: Opacity(opacity: active ? 1.0 : 0.45, child: child),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        pill(
          key: const Key('toggle-theme'),
          tooltip: tr(context, 'Toggle light or dark theme'),
          onTap: state.toggleTheme,
          children: [
            circle(
              active: !isDark,
              bg: const Color(0xFFFEF3C7),
              child: const Icon(
                Icons.wb_sunny_rounded,
                size: 13,
                color: Color(0xFFD97706),
              ),
            ),
            const SizedBox(width: 4),
            circle(
              active: isDark,
              bg: const Color(0xFF1E293B),
              child: const Icon(
                Icons.nightlight_round,
                size: 12,
                color: Color(0xFFE0E7FF),
              ),
            ),
          ],
        ),
        const SizedBox(width: 6),
        pill(
          key: const Key('toggle-lang'),
          tooltip: tr(context, 'Switch language'),
          onTap: state.toggleLang,
          children: [
            circle(
              active: isVi,
              bg: const Color(0xFFDA251D),
              child: CustomPaint(painter: _VnFlagPainter()),
            ),
            const SizedBox(width: 4),
            circle(
              active: !isVi,
              bg: Colors.white,
              child: ClipOval(child: CustomPaint(painter: _UsFlagPainter())),
            ),
          ],
        ),
      ],
    );
  }
}

class _VnFlagPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final outer = size.width * 0.34;
    final inner = outer * 0.4;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 5;
      final x = cx + r * math.cos(a);
      final y = cy + r * math.sin(a);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFFF00));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _UsFlagPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final red = Paint()..color = const Color(0xFFB22234);
    final stripeH = size.height / 7;
    for (var i = 0; i < 7; i += 2) {
      canvas.drawRect(
        Rect.fromLTWH(0, i * stripeH, size.width, stripeH * 0.9),
        red,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width * 0.54, size.height * 0.54),
      Paint()..color = const Color(0xFF3C3B6E),
    );
    final star = Paint()..color = Colors.white;
    for (final (dx, dy) in const [
      (0.16, 0.16),
      (0.36, 0.16),
      (0.26, 0.30),
      (0.16, 0.42),
      (0.36, 0.42),
    ]) {
      canvas.drawCircle(Offset(size.width * dx, size.height * dy), 0.9, star);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Shared 3-button Google / Facebook / Zalo social login row matching Web Login & Register.
class SocialLoginRow extends StatelessWidget {
  const SocialLoginRow({
    super.key,
    required this.enabled,
    required this.onSelect,
  });

  final bool enabled;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final stacked = box.maxWidth < 250;
      final buttons = [
        _SocialButton(
          key: const Key('social-google'),
          label: 'Google',
          icon: const _GoogleLogo(),
          enabled: enabled,
          onTap: () => onSelect('google'),
        ),
        _SocialButton(
          key: const Key('social-facebook'),
          label: 'Facebook',
          icon: const _FacebookLogo(),
          enabled: enabled,
          onTap: () => onSelect('facebook'),
        ),
        _SocialButton(
          key: const Key('social-zalo'),
          label: 'Zalo',
          icon: const _ZaloLogo(),
          enabled: enabled,
          onTap: () => onSelect('zalo'),
        ),
      ];
      if (stacked) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, btn) in buttons.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              btn,
            ],
          ],
        );
      }
      return Row(
        children: [
          for (final (i, btn) in buttons.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: btn),
          ],
        ],
      );
    },
  );
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({
    super.key,
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final Widget icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                icon,
                const SizedBox(width: 5),
                Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoogleLogo extends StatelessWidget {
  const _GoogleLogo();

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 18, height: 18, child: CustomPaint(painter: _GPainter()));
}

class _GPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(1, 1, size.width - 2, size.height - 2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.butt;
    canvas.drawArc(
      rect,
      -math.pi * 0.25,
      math.pi * 0.55,
      false,
      stroke..color = const Color(0xFF4285F4),
    );
    canvas.drawArc(
      rect,
      math.pi * 0.3,
      math.pi * 0.55,
      false,
      stroke..color = const Color(0xFF34A853),
    );
    canvas.drawArc(
      rect,
      math.pi * 0.85,
      math.pi * 0.4,
      false,
      stroke..color = const Color(0xFFFBBC05),
    );
    canvas.drawArc(
      rect,
      math.pi * 1.25,
      math.pi * 0.5,
      false,
      stroke..color = const Color(0xFFEA4335),
    );
    canvas.drawLine(
      Offset(size.width * 0.52, size.height * 0.5),
      Offset(size.width - 1, size.height * 0.5),
      Paint()
        ..color = const Color(0xFF4285F4)
        ..strokeWidth = 3.0,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FacebookLogo extends StatelessWidget {
  const _FacebookLogo();

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Color(0xFF1877F2),
      shape: BoxShape.circle,
    ),
    child: const Text(
      'f',
      style: TextStyle(
        color: Colors.white,
        fontSize: 13,
        fontWeight: FontWeight.w900,
        height: 1,
      ),
    ),
  );
}

class _ZaloLogo extends StatelessWidget {
  const _ZaloLogo();

  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 18,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFF0068FF),
      borderRadius: BorderRadius.circular(5),
    ),
    child: const Text(
      'Zalo',
      style: TextStyle(
        color: Colors.white,
        fontSize: 7.5,
        fontWeight: FontWeight.w800,
        height: 1,
      ),
    ),
  );
}

class Section extends StatelessWidget {
  const Section({super.key, this.title, this.trailing, required this.child});
  final String? title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      // A Material, so touch ripples inside the card stay visible.
      child: Material(
        color: c.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.border),
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null) ...[
                // Wraps instead of overflowing when the system font is large.
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        title!,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class ScoreBar extends StatelessWidget {
  const ScoreBar({super.key, required this.value, required this.color});
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: value / 100,
    minHeight: 8,
    color: color,
    backgroundColor: DwColors.of(context).border,
    borderRadius: BorderRadius.circular(4),
  );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: TextStyle(color: DwColors.of(context).muted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(
    this.text, {
    super.key,
    this.icon = Icons.info_outline,
    this.isError = false,
    this.isSuccess = false,
  });
  final String text;
  final IconData icon;
  final bool isError;
  final bool isSuccess;

  @override
  Widget build(BuildContext context) {
    final isDark = DwColors.of(context).isDark;
    final level = isError
        ? 'High'
        : isSuccess
        ? 'Low'
        : 'Medium';
    final (bg, fg) = _riskColors(level, isDark: isDark);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: fg)),
          ),
        ],
      ),
    );
  }
}

class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event, this.onTap});
  final RiskEvent event;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.userId,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${event.id} · ${event.pattern}',
                    style: TextStyle(color: c.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      StatusBadge.risk(event),
                      StatusBadge(event.caseStatus),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${event.score}',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: riskColor(event.risk, isDark: c.isDark),
              ),
            ),
            if (onTap != null) Icon(Icons.chevron_right, color: c.muted),
          ],
        ),
      ),
    );
  }
}

/// Run ID and model version, shown so they can be compared with the Web.
class RunStrip extends StatelessWidget {
  const RunStrip(this.state, {super.key});
  final SystemInfo state;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      '${state.runId} · ${state.modelVersion} · '
      'threshold ${state.threshold} · ${trWindow(context, state.windowDays)}',
      style: TextStyle(color: DwColors.of(context).muted, fontSize: 13),
    ),
  );
}

String windowLabel(int days) => days == 1 ? '1 day' : '$days days';

/// Loads something for one screen and reloads it after every sync. Change the
/// [key] to start over with a different query.
class SyncedView<T> extends StatefulWidget {
  const SyncedView({
    super.key,
    required this.state,
    required this.load,
    required this.builder,
  });
  final AppState state;
  final Future<T> Function() load;
  final Widget Function(T data) builder;

  @override
  State<SyncedView<T>> createState() => _SyncedViewState<T>();
}

class _SyncedViewState<T> extends State<SyncedView<T>> {
  T? _data;
  String? _error;
  late int _revision = widget.state.revision;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onStateChanged);
    _load();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    super.dispose();
  }

  void _onStateChanged() {
    if (widget.state.isSignedIn && widget.state.revision != _revision) {
      _revision = widget.state.revision;
      _load();
    }
  }

  Future<void> _load() async {
    final seq = ++_seq;
    try {
      final data = await widget.load();
      if (!mounted || seq != _seq) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _error == null
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _load,
                      child: Text(tr(context, 'Try again')),
                    ),
                  ],
                ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Notice(
            'Showing older data. $_error',
            icon: Icons.cloud_off,
            isError: true,
          ),
        widget.builder(data),
      ],
    );
  }
}

class LogTile extends StatelessWidget {
  const LogTile(this.log, {super.key, this.onTap});
  final RelatedLog log;
  final VoidCallback? onTap;

  static const _icons = {
    'Logon': Icons.login,
    'File': Icons.description_outlined,
    'Device': Icons.usb,
    'Email': Icons.mail_outline,
  };

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(_icons[log.logType] ?? Icons.history, size: 20, color: c.muted),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${log.time} · ${log.type}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  StatusBadge(log.severity, level: log.severity),
                ],
              ),
              const SizedBox(height: 4),
              Text(log.summary),
              Text(
                '${log.device} · ${log.resource}',
                style: TextStyle(color: c.muted, fontSize: 13),
              ),
              if (log.outsideGeofence)
                Text(
                  tr(context, 'Outside authorized area'),
                  style: TextStyle(color: riskColor('High', isDark: c.isDark), fontSize: 13),
                ),
            ],
          ),
        ),
        if (onTap != null && log.id != null) ...[
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, size: 18, color: c.muted),
        ],
      ],
    );
    if (onTap == null || log.id == null) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: row,
      ),
    );
  }
}

/// Opens a bottom sheet showing `/api/logs/<id>/detail` (or RBAC 403 notice).
void showRawLogSheet(BuildContext context, AppState state, RelatedLog log) {
  final logId = log.id;
  if (logId == null) return;
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * .75,
        ),
        child: FutureBuilder<RawLogDetail>(
          future: state.loadRawLogDetail(logId),
          builder: (context, snap) {
            final c = DwColors.of(context);
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snap.hasError) {
              final err = snap.error;
              final isRbac = err is ApiException && err.status == 403;
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr(
                        context,
                        isRbac ? 'Restricted by RBAC' : 'Raw log evidence',
                      ),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Notice(
                      err.toString(),
                      icon: isRbac ? Icons.lock_outline : Icons.error_outline,
                      isError: !isRbac,
                    ),
                  ],
                ),
              );
            }
            final detail = snap.data!;
            return ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Text(
                  tr(context, 'Raw log evidence'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                InfoRow(tr(context, 'Event'), detail.eventId),
                InfoRow(tr(context, 'Device'), detail.deviceCode),
                InfoRow(tr(context, 'Source IP'), detail.sourceIp),
                InfoRow(tr(context, 'Location'), detail.locationLabel),
                if (detail.outsideGeofence)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Notice(
                      tr(context, 'Outside authorized area'),
                      icon: Icons.location_off_outlined,
                      isError: true,
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  tr(context, 'Raw payload'),
                  style: TextStyle(
                    color: c.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.elevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.border),
                  ),
                  child: SelectableText(
                    detail.rawDetail.isEmpty ? detail.summary : detail.rawDetail,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                    ),
                  ),
                ),
                if (detail.notice.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    detail.notice,
                    style: TextStyle(color: c.muted, fontSize: 12),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}

class HistoryTile extends StatelessWidget {
  const HistoryTile(this.entry, {super.key, this.showEvent = false});
  final HistoryEntry entry;
  final bool showEvent;

  @override
  Widget build(BuildContext context) {
    final c = DwColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                entry.action,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            StatusBadge(entry.platform),
          ],
        ),
        if (showEvent)
          Text(
            entry.userId == '-'
                ? entry.eventId
                : '${entry.eventId} · ${entry.userId}',
            style: TextStyle(color: c.muted, fontSize: 13),
          ),
        const SizedBox(height: 4),
        Text(entry.note),
        Text(
          '${entry.reviewer} · ${entry.timestamp}\n'
          '${entry.runId} · ${entry.modelVersion}',
          style: TextStyle(color: c.muted, fontSize: 13),
        ),
      ],
    );
  }
}

/// Children separated by thin lines.
class DividedColumn extends StatelessWidget {
  const DividedColumn({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final border = DwColors.of(context).border;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) Divider(height: 24, color: border),
          child,
        ],
      ],
    );
  }
}

class WindowPicker extends StatelessWidget {
  const WindowPicker({super.key, required this.value, this.onChanged});
  final int value;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: SegmentedButton<int>(
      segments: [
        for (final d in const [1, 5, 7])
          ButtonSegment(value: d, label: Text(trWindow(context, d))),
      ],
      selected: {value},
      onSelectionChanged: onChanged == null ? null : (s) => onChanged!(s.first),
    ),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(tr(context, 'Cancel')),
          ),
          FilledButton(
            key: const Key('confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
