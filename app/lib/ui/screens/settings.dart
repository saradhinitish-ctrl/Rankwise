import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../theme.dart';
import '../widgets/card.dart';
import '../widgets/keycap.dart';

const appVersion = '1.4.2';

/// Settings (6.2): appearance, daily goal and About. Tapping the version 7 times opens the design sheet in debug builds (5.12 item 13).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.appearance, required this.onAppearance, required this.dailyGoal,
      required this.onDailyGoal, this.onOpenDesignSheet, this.debugBuild = kDebugMode});
  final Appearance appearance;
  final ValueChanged<Appearance> onAppearance;
  final int dailyGoal;
  final ValueChanged<int> onDailyGoal;
  final VoidCallback? onOpenDesignSheet;
  final bool debugBuild;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _taps = 0;

  void _tapVersion() {
    if (!widget.debugBuild) return;
    _taps++;
    if (_taps >= 7) {
      _taps = 0;
      widget.onOpenDesignSheet?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    Widget row(String title, String sub, Widget trailing) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: t.bodyEmph),
              Text(sub, style: t.callout),
            ])),
            trailing,
          ]),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(40, 32, 40, 40),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Settings', style: t.title1),
            const SizedBox(height: 24),
            RwCard(
              child: Column(children: [
                row('Appearance', 'Practice follows this everywhere.', Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final (a, label) in [(Appearance.system, 'Match system'), (Appearance.day, 'Day'), (Appearance.night, 'Night')]) ...[
                    const SizedBox(width: 8),
                    Keycap(
                      label: label,
                      size: Keycaps.s,
                      tone: widget.appearance == a ? KeycapTone.sky : KeycapTone.secondary,
                      onPressed: () => widget.onAppearance(a),
                    ),
                  ],
                ])),
                row('Daily goal', '${widget.dailyGoal} questions a day', Row(mainAxisSize: MainAxisSize.min, children: [
                  Keycap(label: '−', size: Keycaps.s, tone: KeycapTone.secondary, semanticLabel: 'Lower daily goal',
                      onPressed: widget.dailyGoal > 5 ? () => widget.onDailyGoal(widget.dailyGoal - 5) : null),
                  const SizedBox(width: 8),
                  Keycap(label: '+', size: Keycaps.s, tone: KeycapTone.secondary, semanticLabel: 'Raise daily goal',
                      onPressed: widget.dailyGoal < 100 ? () => widget.onDailyGoal(widget.dailyGoal + 5) : null),
                ])),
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
                  child: Text('Version $appVersion', style: t.callout),
                ),
                const SizedBox(height: 12),
                Text('Questions written for Rankwise; previous-year questions from papers published by the National Testing Agency.', style: t.callout),
                const SizedBox(height: 4),
                Text('Your progress stays on your devices. Sync uses Google Firebase.', style: t.callout),
                const SizedBox(height: 4),
                Text('Fonts: Nunito, Inter, Kalam, JetBrains Mono (SIL Open Font License).', style: t.callout),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
