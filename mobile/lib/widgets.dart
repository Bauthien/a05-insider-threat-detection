import 'package:flutter/material.dart';

import 'models.dart';

const kPrimary = Color(0xFF2563EB); // same blue as the Web portal
const kInk = Color(0xFF172B4D);
const kMuted = Color(0xFF52607A);
const kLine = Color(0xFFE2E8F0);
const kCanvas = Color(0xFFF8FAFC);

const kDisclaimer = 'Illustrative score; not a verdict';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kPrimary, primary: kPrimary);
  const shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(10)),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: kCanvas,
    textTheme: ThemeData.light().textTheme.apply(
      bodyColor: kInk,
      displayColor: kInk,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      foregroundColor: kInk,
      shape: Border(bottom: BorderSide(color: kLine)),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(),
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
      ),
    ),
  );
}

(Color bg, Color fg) _riskColors(String level) => switch (level) {
  'Critical' ||
  'High' ||
  'Elevated' => (const Color(0xFFFEE2E2), const Color(0xFF991B1B)),
  'Medium' || 'Check' => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
  'Low' || 'Normal' => (const Color(0xFFD1FAE5), const Color(0xFF065F46)),
  _ => (const Color(0xFFE2E8F0), const Color(0xFF334155)),
};

Color riskColor(String level) => _riskColors(level).$2;

/// A label is always text plus colour, never colour alone.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, this.level = ''});
  StatusBadge.risk(RiskEvent e, {super.key})
    : text = '${e.risk} / ${e.action}',
      level = e.risk;

  final String text, level;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _riskColors(level);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class Section extends StatelessWidget {
  const Section({super.key, this.title, this.trailing, required this.child});
  final String? title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: kLine),
    ),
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
  );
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
    backgroundColor: kLine,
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
          child: Text(label, style: const TextStyle(color: kMuted)),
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
  });
  final String text;
  final IconData icon;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _riskColors(isError ? 'High' : 'Medium');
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
  Widget build(BuildContext context) => InkWell(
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
                  style: const TextStyle(color: kMuted, fontSize: 13),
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
              color: riskColor(event.risk),
            ),
          ),
          if (onTap != null) const Icon(Icons.chevron_right, color: kMuted),
        ],
      ),
    ),
  );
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
      'threshold ${state.threshold} · ${windowLabel(state.windowDays)}',
      style: const TextStyle(color: kMuted, fontSize: 13),
    ),
  );
}

String windowLabel(int days) => days == 1 ? '1 day' : '$days days';
