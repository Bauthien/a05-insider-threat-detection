import 'package:flutter/material.dart';

import 'api_client.dart';
import 'app_state.dart';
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    // A Material, so touch ripples inside the card stay visible.
    child: Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: kLine),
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
                      child: const Text('Try again'),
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
  const LogTile(this.log, {super.key});
  final RelatedLog log;

  static const _icons = {
    'Logon': Icons.login,
    'File': Icons.description_outlined,
    'Device': Icons.usb,
    'Email': Icons.mail_outline,
  };

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(_icons[log.logType] ?? Icons.history, size: 20, color: kMuted),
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
              style: const TextStyle(color: kMuted, fontSize: 13),
            ),
            if (log.outsideGeofence)
              const Text(
                'Outside authorized area',
                style: TextStyle(color: kMuted, fontSize: 13),
              ),
          ],
        ),
      ),
    ],
  );
}

class HistoryTile extends StatelessWidget {
  const HistoryTile(this.entry, {super.key, this.showEvent = false});
  final HistoryEntry entry;
  final bool showEvent;

  @override
  Widget build(BuildContext context) => Column(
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
          style: const TextStyle(color: kMuted, fontSize: 13),
        ),
      const SizedBox(height: 4),
      Text(entry.note),
      Text(
        '${entry.reviewer} · ${entry.timestamp}\n'
        '${entry.runId} · ${entry.modelVersion}',
        style: const TextStyle(color: kMuted, fontSize: 13),
      ),
    ],
  );
}

/// Children separated by thin lines.
class DividedColumn extends StatelessWidget {
  const DividedColumn({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, child) in children.indexed) ...[
        if (i > 0) const Divider(height: 24, color: kLine),
        child,
      ],
    ],
  );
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
          ButtonSegment(value: d, label: Text(windowLabel(d))),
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
            child: const Text('Cancel'),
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
