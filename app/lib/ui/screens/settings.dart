import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:material_ui/material_ui.dart' show Icons;

import '../../design/tokens.g.dart';
import '../theme.dart';
import '../widgets/book.dart';
import '../widgets/card.dart';
import '../widgets/keycap.dart';
import '../../health/report.dart' show buildNumber;

const appVersion = '1.4.3';

/// Settings (6.2): appearance, daily goal and About. Tapping the version 7 times opens the design sheet in debug builds (5.12 item 13).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.appearance, required this.onAppearance, required this.dailyGoal,
      required this.onDailyGoal, this.onOpenDesignSheet, this.debugBuild = kDebugMode, this.reminderMinute, this.onReminderMinute, this.diagnostics = const [], this.onCheckUpdates, this.deskCard, this.onDeskCard});
  final Appearance appearance;
  final ValueChanged<Appearance> onAppearance;
  final int dailyGoal;
  final ValueChanged<int> onDailyGoal;
  final VoidCallback? onOpenDesignSheet;
  final bool debugBuild;

  /// Daily study reminder time as minutes after midnight; null means off (14.2).
  final int? reminderMinute;
  final ValueChanged<int?>? onReminderMinute;

  /// About > Check for updates: asks now and returns a plain sentence to show (empty: the system shows its own window).
  final Future<String> Function()? onCheckUpdates;

  /// Mac: the countdown card on the desktop, and its exam date. Null hides the rows.
  final (bool, DateTime)? deskCard;
  final ValueChanged<(bool, DateTime)>? onDeskCard;

  /// About > App diagnostics (24.1): Practice items only, as label and value.
  final List<(String, String)> diagnostics;
  static String clockText(int m) => _SettingsScreenState.clock(m);
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _taps = 0;
  bool _diag = false;
  bool _checking = false;
  String _updateNote = '';

  Future<void> _checkUpdates() async {
    setState(() {
      _checking = true;
      _updateNote = '';
    });
    final note = await widget.onCheckUpdates!();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _updateNote = note;
    });
  }

  void _tapVersion() {
    if (!widget.debugBuild) return;
    _taps++;
    if (_taps >= 7) {
      _taps = 0;
      widget.onOpenDesignSheet?.call();
    }
  }

  static String clock(int m) {
    final h = m ~/ 60, mm = m % 60;
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${mm.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }

  Widget _reminderRow(Widget Function(String, String, Widget) row) {
    final m = widget.reminderMinute;
    final set = widget.onReminderMinute!;
    return row('Study reminder', m == null ? 'Off' : 'Every day at ${clock(m)}', Row(mainAxisSize: MainAxisSize.min, children: [
      Keycap(key: const ValueKey('reminder-earlier'), icon: Icons.remove_rounded, size: Keycaps.s, tone: KeycapTone.secondary, semanticLabel: 'Earlier reminder',
          onPressed: m != null && m >= 30 ? () => set(m - 30) : null),
      const SizedBox(width: 8),
      Keycap(key: const ValueKey('reminder-later'), icon: Icons.add_rounded, size: Keycaps.s, tone: KeycapTone.secondary, semanticLabel: 'Later reminder',
          onPressed: m != null && m <= 23 * 60 ? () => set(m + 30) : null),
      const SizedBox(width: 8),
      Keycap(key: const ValueKey('reminder-toggle'), label: m == null ? 'Turn on' : 'Off', size: Keycaps.s,
          tone: m == null ? KeycapTone.primary : KeycapTone.secondary, onPressed: () => set(m == null ? 18 * 60 : null)),
    ]));
  }

  static const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static String dateText(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

  List<Widget> _deskRows(Widget Function(String, String, Widget) row) {
    final (on, exam) = widget.deskCard!;
    final set = widget.onDeskCard!;
    // Android: the card is a home-screen widget the person adds or removes there; only its exam date is set here.
    final phone = defaultTargetPlatform == TargetPlatform.android;
    return [
      if (!phone)
        row('Desk card', on ? 'Exam countdown on your desktop' : 'Off', Keycap(
          key: const ValueKey('desk-card-toggle'), label: on ? 'Off' : 'Turn on', size: Keycaps.s,
          tone: on ? KeycapTone.secondary : KeycapTone.primary, onPressed: () => set((!on, exam)))),
      if (on || phone)
        row(phone ? 'Countdown widget date' : 'Exam date', dateText(exam), Row(mainAxisSize: MainAxisSize.min, children: [
          Keycap(key: const ValueKey('exam-earlier'), icon: Icons.remove_rounded, size: Keycaps.s, tone: KeycapTone.secondary, semanticLabel: 'A day earlier',
              onPressed: () => set((on || phone, DateTime(exam.year, exam.month, exam.day - 1)))),
          const SizedBox(width: 8),
          Keycap(key: const ValueKey('exam-later'), icon: Icons.add_rounded, size: Keycaps.s, tone: KeycapTone.secondary, semanticLabel: 'A day later',
              onPressed: () => set((on || phone, DateTime(exam.year, exam.month, exam.day + 1)))),
        ])),
      // Android insists on a notice while the widget listens; only the person can switch it off (Kira, 16 Dec).
      if (phone)
        row('Widget notice', 'Switch off "Exam countdown" to hide it; the widget keeps working', Keycap(
            key: const ValueKey('widget-notice'), label: 'Open', size: Keycaps.s, tone: KeycapTone.secondary,
            onPressed: () => const MethodChannel('in.rankwise/desk').invokeMethod('noticeSettings').catchError((_) => null))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    // Phones: the controls sit under their label instead of squeezing it into a narrow column.
    final narrow = MediaQuery.sizeOf(context).width < 600;
    Widget row(String title, String sub, Widget trailing) {
      final label = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: t.bodyEmph),
        Text(sub, style: t.callout),
      ]);
      return Padding(
        padding: EdgeInsets.symmetric(vertical: narrow ? 10 : 8),
        child: narrow
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, const SizedBox(height: 10), trailing])
            : Row(children: [Expanded(child: label), trailing]),
      );
    }
    return SingleChildScrollView(
      padding: pagePadding(context),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const PageHead('Settings'),
            RwCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                row('Appearance', 'Practice follows this everywhere.', Padding(
                  padding: EdgeInsets.only(left: narrow ? 0 : 8),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (a, label) in [(Appearance.system, 'Match system'), (Appearance.day, 'Day'), (Appearance.night, 'Night')])
                      Keycap(
                        label: label,
                        size: Keycaps.s,
                        tone: widget.appearance == a ? KeycapTone.primary : KeycapTone.secondary,
                        onPressed: () => widget.onAppearance(a),
                      ),
                  ]),
                )),
                row('Daily goal', '${widget.dailyGoal} questions a day', Row(mainAxisSize: MainAxisSize.min, children: [
                  Keycap(icon: Icons.remove_rounded, size: Keycaps.s, tone: KeycapTone.secondary, semanticLabel: 'Lower daily goal',
                      onPressed: widget.dailyGoal > 5 ? () => widget.onDailyGoal(widget.dailyGoal - 5) : null),
                  const SizedBox(width: 8),
                  Keycap(icon: Icons.add_rounded, size: Keycaps.s, tone: KeycapTone.secondary, semanticLabel: 'Raise daily goal',
                      onPressed: widget.dailyGoal < 100 ? () => widget.onDailyGoal(widget.dailyGoal + 5) : null),
                ])),
                if (widget.onReminderMinute != null) _reminderRow(row),
                if (widget.deskCard != null && widget.onDeskCard != null) ..._deskRows(row),
              ]),
            ),
            const SizedBox(height: 24),
            Text('About', style: t.title2),
            const SizedBox(height: 12),
            RwCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Rankwise', style: t.title2),
                Text('JEE Main & BITSAT practice, chapter by chapter.', style: t.body),
                const SizedBox(height: 8),
                GestureDetector(
                  key: const ValueKey('about-version'),
                  onTap: _tapVersion,
                  child: Text(bool.hasEnvironment('RW_BUILD') ? 'Version $appVersion (build $buildNumber)' : 'Version $appVersion', style: t.callout),
                ),
                if (widget.onCheckUpdates != null) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Keycap(key: const ValueKey('check-updates'), label: _checking ? 'Checking…' : 'Check for updates', size: Keycaps.s,
                        tone: KeycapTone.secondary, onPressed: _checking ? null : _checkUpdates),
                    if (_updateNote.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      Expanded(child: Text(_updateNote, key: const ValueKey('update-note'), style: t.callout)),
                    ],
                  ]),
                ],
                const SizedBox(height: 12),
                Text('Questions written for Rankwise; previous-year questions from papers published by the National Testing Agency.', style: t.callout),
                const SizedBox(height: 4),
                Text('Your progress stays on your devices. Sync uses Google Firebase.', style: t.callout),
                const SizedBox(height: 4),
                Text('Fonts: IM Fell English, Libre Caslon Text, Reenie Beanie, JetBrains Mono (SIL Open Font License).', style: t.callout),
                if (widget.diagnostics.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Keycap(key: const ValueKey('app-diagnostics'), label: _diag ? 'Hide app diagnostics' : 'App diagnostics', size: Keycaps.s,
                      tone: KeycapTone.secondary, onPressed: () => setState(() => _diag = !_diag)),
                  if (_diag) ...[
                    const SizedBox(height: 8),
                    for (final (k, v) in widget.diagnostics)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(children: [
                          SizedBox(width: 170, child: Text(k, style: t.callout)),
                          Expanded(child: Text(v, style: t.body)),
                        ]),
                      ),
                  ],
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
