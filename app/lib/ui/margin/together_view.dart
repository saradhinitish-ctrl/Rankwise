import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, Material, MaterialType;

import '../../margin/media_kit.dart';
import '../../margin/thread.dart';
import '../../margin/together.dart';
import '../theme.dart';
import 'desk_art.dart';

/// Where this device is, or null when location is off or refused. Only ever compared on this device.
typedef Locate = Future<(double, double)?> Function();

/// Gives the notes view the rituals (place letters ask it whether they are open).
class TogetherScope extends InheritedNotifier<Together> {
  const TogetherScope({super.key, required Together together, required super.child, this.locate}) : super(notifier: together);
  final Locate? locate;
  static TogetherScope? of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<TogetherScope>();
}

/// Weather icons for the moods: the only form a mood takes on the Practice screen.
IconData weatherIcon(int i) => switch (Mood.values[i]) {
      Mood.bright => Icons.wb_sunny_outlined,
      Mood.calm => Icons.wb_cloudy_outlined,
      Mood.tired => Icons.cloud_outlined,
      Mood.missing => Icons.grain_rounded,
      Mood.stormy => Icons.thunderstorm_outlined,
      Mood.busy => Icons.air_rounded,
      Mood.late => Icons.nightlight_outlined,
    };

/// The notes with the rituals around them: the "Desk" tab on the edge, and their focus pulse when it beats.
class TogetherLayer extends StatefulWidget {
  const TogetherLayer({super.key, required this.together, required this.child, this.kit, this.locate});
  final Together together;
  final Widget child;
  final MediaKit? kit;
  final Locate? locate;

  @override
  State<TogetherLayer> createState() => _TogetherLayerState();
}

class _TogetherLayerState extends State<TogetherLayer> {
  Together get g => widget.together;

  @override
  void initState() {
    super.initState();
    g.addListener(_changed);
  }

  @override
  void dispose() {
    g.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final pulse = g.theirPulse;
    final dot = (g.theySaidGoodnight && !g.saidGoodnight) || (g.todaysAnswers.theirs != null && g.todaysAnswers.mine == null);
    return TogetherScope(
      together: g,
      locate: widget.locate,
      child: Stack(children: [
        Positioned.fill(child: widget.child),
        Positioned(
          right: 0,
          top: 120,
          child: GestureDetector(
            key: const ValueKey('desk-tab'),
            behavior: HitTestBehavior.opaque,
            onTap: () => showTogether(context, g, kit: widget.kit, locate: widget.locate),
            child: Semantics(
              button: true,
              label: 'Desk',
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 12, 8, 12),
                decoration: BoxDecoration(
                  color: p.night ? p.strip : p.her,
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                  boxShadow: [BoxShadow(color: p.shadow, blurRadius: 6, offset: const Offset(-1, 2))],
                ),
                child: Stack(clipBehavior: Clip.none, children: [
                  Icon(Icons.auto_stories_outlined, size: 20, color: p.icon),
                  if (dot)
                    Positioned(right: -3, top: -3, child: Container(width: 8, height: 8, decoration: BoxDecoration(color: p.rust, shape: BoxShape.circle))),
                ]),
              ),
            ),
          ),
        ),
        if (pulse != null)
          Positioned(
            top: 64,
            left: 0,
            right: 0,
            child: Center(child: FocusPulseChip(key: const ValueKey('their-pulse'), bpm: pulse.bpm)),
          ),
      ]),
    );
  }
}

/// Their rhythm, disguised as a focus timer: a ring that beats, with a soft double tap on phones.
class FocusPulseChip extends StatefulWidget {
  const FocusPulseChip({super.key, required this.bpm, this.haptics = true});
  final int bpm;
  final bool haptics;
  @override
  State<FocusPulseChip> createState() => _FocusPulseChipState();
}

class _FocusPulseChipState extends State<FocusPulseChip> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  Timer? _beat;

  Duration get _period => Duration(milliseconds: (60000 / widget.bpm.clamp(30, 200)).round());

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
    _start();
  }

  void _start() {
    _beat?.cancel();
    _beat = Timer.periodic(_period, (_) => _thump());
    _thump();
  }

  void _thump() {
    _c.forward(from: 0);
    if (!widget.haptics) return;
    HapticFeedback.heavyImpact();
    Timer(const Duration(milliseconds: 140), HapticFeedback.lightImpact);
  }

  @override
  void didUpdateWidget(FocusPulseChip old) {
    super.didUpdateWidget(old);
    if (old.bpm != widget.bpm) _start();
  }

  @override
  void dispose() {
    _beat?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final t = context.deskType;
    return Tape(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final v = Curves.easeOut.transform(1 - _c.value);
              final ring = Curves.easeOut.transform(_c.value);
              return SizedBox.square(
                dimension: 22,
                child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                  // A ripple leaves the timer on every beat.
                  Container(
                    width: 18 + 22 * ring,
                    height: 18 + 22 * ring,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.rust.withValues(alpha: 0.5 * (1 - ring)), width: 1.5)),
                  ),
                  Transform.scale(scale: 1 + 0.28 * v, child: Icon(Icons.timer_outlined, size: 18, color: Color.lerp(p.icon, p.rust, v))),
                ]),
              );
            },
          ),
          const SizedBox(width: 8),
          Text('Focus pace ${widget.bpm}', style: t.small),
        ]),
      ),
    );
  }
}

Future<void> showTogether(BuildContext context, Together g, {MediaKit? kit, Locate? locate}) => Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0x66000000),
      pageBuilder: (c, a, b) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: TogetherSheet(together: g, kit: kit, locate: locate),
        ),
      ),
    ));

/// The Desk: tonight, today's question, weather, focus pulse, our page and place letters.
class TogetherSheet extends StatefulWidget {
  const TogetherSheet({super.key, required this.together, this.kit, this.locate});
  final Together together;
  final MediaKit? kit;
  final Locate? locate;
  @override
  State<TogetherSheet> createState() => _TogetherSheetState();
}

class _TogetherSheetState extends State<TogetherSheet> {
  Together get g => widget.together;
  final answer = TextEditingController();
  late final page = TextEditingController(text: g.pages[g.today]?.mine?.text ?? '');

  @override
  void initState() {
    super.initState();
    g.addListener(_changed);
  }

  @override
  void dispose() {
    g.removeListener(_changed);
    g.flushPage();
    answer.dispose();
    page.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          key: const ValueKey('desk-sheet'),
          width: math.min(MediaQuery.sizeOf(context).width, 440),
          height: double.infinity,
          color: p.board,
          child: SafeArea(
            child: ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 32), children: [
              Row(children: [
                Expanded(child: Text('Desk', style: context.deskType.name)),
                GestureDetector(
                  key: const ValueKey('desk-close'),
                  onTap: () => Navigator.of(context).maybePop(),
                  child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, color: p.icon)),
                ),
              ]),
              const SizedBox(height: 14),
              _Card(seed: 1, title: 'Tonight', icon: Icons.bedtime_outlined, child: _Goodnight(g: g)),
              _Card(seed: 2, title: "Today's question", icon: Icons.help_outline_rounded, child: _Question(g: g, field: answer)),
              _Card(seed: 3, title: 'Weather', icon: Icons.wb_cloudy_outlined, child: _Weather(g: g)),
              _Card(seed: 4, title: 'Focus pulse', icon: Icons.timer_outlined, child: _PulseDial(g: g)),
              _Card(seed: 5, title: 'Our page', icon: Icons.menu_book_outlined, child: _Page(g: g, field: page)),
              _Card(seed: 6, title: 'Place letters', icon: Icons.mark_email_unread_outlined, child: _PlaceLetters(g: g, kit: widget.kit, locate: widget.locate)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A note on the Desk. Notes land one after another (a short stagger, as if dealt onto the desk); still with
/// reduced motion.
class _Card extends StatelessWidget {
  const _Card({required this.seed, required this.title, required this.child, this.icon});
  final int seed;
  final String title;
  final IconData? icon;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final still = context.rw.access.reduceMotion || MediaQuery.of(context).disableAnimations;
    final note = _note(context, p);
    if (still) return note;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + seed * 70),
      curve: Interval((seed * 70) / (420 + seed * 70), 1, curve: Curves.easeOutCubic),
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(18 * (1 - v), 10 * (1 - v)), child: Transform.rotate(angle: (1 - v) * 0.03, child: child)),
      ),
      child: note,
    );
  }

  Widget _note(BuildContext context, DeskPalette p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Transform.rotate(
        angle: ((seed % 5) - 2) * 0.18 * math.pi / 180,
        child: CustomPaint(
          painter: NotePainter(face: p.night ? p.strip : p.her, seed: seed * 613, p: p, amp: 2, lift: 1.1),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                if (icon != null) ...[Icon(icon, size: 14, color: p.rust), const SizedBox(width: 6)],
                Text(title.toUpperCase(), style: context.deskType.stampT.copyWith(color: p.rust)),
                const SizedBox(width: 10),
                Expanded(child: Container(height: 1, color: p.rust.withValues(alpha: 0.18))),
              ]),
              const SizedBox(height: 12),
              child,
            ]),
          ),
        ),
      ),
    );
  }
}

class _Btn extends StatelessWidget {
  const _Btn({super.key, required this.label, this.onTap, this.icon});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final on = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: on ? 1 : 0.45,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: p.mine, borderRadius: BorderRadius.circular(8)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 16, color: p.mineInk), const SizedBox(width: 6)],
            Text(label, style: context.deskType.small.copyWith(color: p.mineInk)),
          ]),
        ),
      ),
    );
  }
}

Widget _field(BuildContext context, TextEditingController c, String hint, {Key? key, ValueChanged<String>? onChanged, int lines = 3}) {
  final t = context.deskType;
  return TextField(
    key: key,
    controller: c,
    onChanged: onChanged,
    minLines: lines,
    maxLines: lines + 5,
    style: t.text,
    cursorColor: context.desk.rust,
    decoration: InputDecoration(border: InputBorder.none, isCollapsed: true, hintText: hint, hintStyle: t.italic.copyWith(color: context.desk.pencil)),
  );
}

// ---------------------------------------------------------------- tonight

class _Goodnight extends StatelessWidget {
  const _Goodnight({required this.g});
  final Together g;
  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final p = context.desk;
    final s = g.streak;
    final status = g.goodnightDone
        ? 'Both said good night. Sleep well.'
        : g.saidGoodnight
            ? 'Waiting for theirs…'
            : g.theySaidGoodnight
                ? 'They said good night. Say it back.'
                : 'When you are both done for the day.';
    final nights = g.lastNights(7);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(status, key: const ValueKey('night-status'), style: t.text.copyWith(color: p.ink))),
        if (g.goodnightDone) const _NightStamp(),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        _Btn(key: const ValueKey('goodnight'), label: g.saidGoodnight ? 'Said' : 'Good night', icon: Icons.bedtime_outlined, onTap: g.saidGoodnight ? null : () {
          HapticFeedback.lightImpact();
          g.sayGoodnight();
        }),
        const SizedBox(width: 14),
        Flexible(child: Text(s == 0 ? 'no streak yet' : '$s ${s == 1 ? 'night' : 'nights'} in a row', key: const ValueKey('streak'), style: t.script)),
      ]),
      const SizedBox(height: 14),
      // The last seven nights as moons: full when both said it.
      Row(children: [
        for (var i = 0; i < nights.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: c),
              child: Icon(
                g.nightComplete(nights[i]) ? Icons.brightness_2 : Icons.brightness_2_outlined,
                key: ValueKey('${nights[i]}-${g.nightComplete(nights[i])}'),
                size: i == nights.length - 1 ? 20 : 16,
                color: g.nightComplete(nights[i]) ? p.rust : p.pencil.withValues(alpha: 0.55),
              ),
            ),
          ),
      ]),
    ]);
  }
}

/// "GOOD NIGHT" pressed onto the note when both have said it: lands with a thunk.
class _NightStamp extends StatelessWidget {
  const _NightStamp();
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.scale(scale: 1.6 - 0.6 * v, child: child)),
      child: Transform.rotate(
        angle: -0.14,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(border: Border.all(color: p.rust.withValues(alpha: 0.8), width: 1.6), borderRadius: BorderRadius.circular(4)),
          child: StampText('GOOD NIGHT', color: p.rust, seed: 7),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- question

class _Question extends StatelessWidget {
  const _Question({required this.g, required this.field});
  final Together g;
  final TextEditingController field;
  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final p = context.desk;
    final a = g.todaysAnswers;
    final open = g.revealed(g.today);
    final past = [for (final d in g.answeredDays) if (d != g.today) d].take(5);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('\u201C', style: t.name.copyWith(fontSize: 44, height: 0.9, color: p.rust.withValues(alpha: 0.7))),
        const SizedBox(width: 6),
        Expanded(child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(g.todaysQuestion, style: t.italic.copyWith(color: p.ink, fontSize: 19, height: 1.3)))),
      ]),
      const SizedBox(height: 12),
      if (a.mine == null) ...[
        _field(context, field, 'Write yours. Theirs opens once you have both answered.', key: const ValueKey('answer-field')),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: _Btn(key: const ValueKey('answer-send'), label: 'Answer', onTap: () {
            if (g.answer(field.text)) field.clear();
          }),
        ),
      ] else ...[
        _Said(label: 'You', text: a.mine!.text),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: open
              ? _Said(key: const ValueKey('their-answer'), label: 'Them', text: a.theirs!.text)
              : Row(key: const ValueKey('answer-sealed'), children: [
                  _Seal(filled: a.theirs != null),
                  const SizedBox(width: 10),
                  Text(a.theirs == null ? 'Waiting for their answer' : 'Theirs is in', style: t.script.copyWith(fontSize: 18)),
                ]),
        ),
      ],
      if (a.mine == null && a.theirs != null) ...[
        const SizedBox(height: 6),
        Text('They answered. Write yours to see it.', style: t.script.copyWith(fontSize: 18)),
      ],
      for (final d in past) ...[
        const SizedBox(height: 12),
        Text(prettyDay(d).toUpperCase(), style: t.stampT.copyWith(color: p.pencil)),
        Text(g.questionFor(d), style: t.italic.copyWith(fontSize: 14)),
        _Said(label: 'You', text: g.answers[d]!.mine!.text),
        _Said(label: 'Them', text: g.answers[d]!.theirs!.text),
      ],
    ]);
  }
}

class _Said extends StatelessWidget {
  const _Said({super.key, required this.label, required this.text});
  final String label, text;
  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    return Text.rich(TextSpan(children: [
      TextSpan(text: '$label  ', style: t.stampT.copyWith(color: context.desk.rust)),
      TextSpan(text: text, style: t.text.copyWith(color: context.desk.ink)),
    ]));
  }
}

// ---------------------------------------------------------------- weather

class _Weather extends StatelessWidget {
  const _Weather({required this.g});
  final Together g;
  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final p = context.desk;
    final theirs = g.theirMood;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, -0.3), end: Offset.zero).animate(a), child: c)),
          child: Container(
            key: ValueKey(theirs),
            width: 40,
            height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: p.glow, border: Border.all(color: p.pencil.withValues(alpha: 0.3))),
            child: Icon(theirs == null ? Icons.cloud_off_outlined : weatherIcon(theirs.index), size: 22, color: theirs == null ? p.pencil : p.rust),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(theirs == null ? 'No weather from them yet' : 'Theirs: ${theirs.label.toLowerCase()} (${theirs.weather})', style: t.small)),
      ]),
      const SizedBox(height: 10),
      Text('Yours shows as a small weather mark on their Today page.', style: t.italic.copyWith(fontSize: 13.5)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in Mood.values)
          GestureDetector(
            key: ValueKey('mood-${m.name}'),
            onTap: () => g.setMood(g.myMood == m ? null : m),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: g.myMood == m ? p.mine : const Color(0x00000000),
                border: Border.all(color: g.myMood == m ? p.mine : p.pencil.withValues(alpha: 0.5)),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(weatherIcon(m.index), size: 15, color: g.myMood == m ? p.mineInk : p.icon),
                const SizedBox(width: 5),
                Text(m.label, style: t.small.copyWith(fontSize: 13.5, color: g.myMood == m ? p.mineInk : p.ink)),
              ]),
            ),
          ),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------- focus pulse

/// Tap the dial in time with your heartbeat to set the pace, then hold it: their phone beats with you while you hold.
class _PulseDial extends StatefulWidget {
  const _PulseDial({required this.g});
  final Together g;
  @override
  State<_PulseDial> createState() => _PulseDialState();
}

class _PulseDialState extends State<_PulseDial> with TickerProviderStateMixin {
  int bpm = 72;
  final List<DateTime> _taps = [];
  bool holding = false;
  Timer? _beat, _limit;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  /// How much of the 60 s hold has gone, drawn as an arc round the dial.
  late final AnimationController _held = AnimationController(vsync: this, duration: Together.maxPulse);

  void _tap() {
    final now = DateTime.now();
    if (_taps.isNotEmpty && now.difference(_taps.last) > const Duration(seconds: 2)) _taps.clear();
    _taps.add(now);
    _c.forward(from: 0);
    HapticFeedback.selectionClick();
    final n = paceFromTaps(_taps);
    if (n != null) setState(() => bpm = n);
  }

  void _hold(bool on) {
    if (on == holding) return;
    setState(() => holding = on);
    _beat?.cancel();
    _limit?.cancel();
    if (on) {
      HapticFeedback.mediumImpact();
      _held.forward(from: 0);
      unawaited(widget.g.pulse(bpm));
      _beat = Timer.periodic(Duration(milliseconds: (60000 / bpm).round()), (_) {
        _c.forward(from: 0);
        HapticFeedback.lightImpact();
      });
      _limit = Timer(Together.maxPulse, () => _hold(false));
    } else {
      _held.stop();
      unawaited(widget.g.pulse(0));
    }
  }

  @override
  void dispose() {
    if (holding) unawaited(widget.g.pulse(0));
    _beat?.cancel();
    _limit?.cancel();
    _c.dispose();
    _held.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final t = context.deskType;
    return Row(children: [
      GestureDetector(
        key: const ValueKey('pulse-dial'),
        onTap: _tap,
        onLongPressStart: (_) => _hold(true),
        onLongPressEnd: (_) => _hold(false),
        onLongPressCancel: () => _hold(false),
        child: AnimatedBuilder(
          animation: Listenable.merge([_c, _held]),
          builder: (context, _) {
            final v = Curves.easeOut.transform(1 - _c.value) * (_c.isAnimating ? 1 : 0);
            return SizedBox.square(
              dimension: 96,
              child: CustomPaint(
                painter: _DialPainter(p: p, beat: _c.isAnimating ? _c.value : -1, held: holding ? _held.value : 0, holding: holding),
                child: Center(
                  child: Transform.scale(
                    scale: 1 + 0.08 * v,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('$bpm', style: t.name.copyWith(fontSize: 26, color: holding ? p.mineInk : p.ink)),
                      Text('BPM', style: t.stampT.copyWith(fontSize: 8.5, color: holding ? p.stampOnMine : p.pencil)),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Text(holding ? 'Their phone is beating with you.' : 'Tap the dial in time with your heartbeat, then hold it to share.',
            style: t.small.copyWith(fontSize: 13.5)),
      ),
    ]);
  }
}

/// Beats per minute from the last few taps (median gap), or null with fewer than 3 taps.
int? paceFromTaps(List<DateTime> taps) {
  if (taps.length < 3) return null;
  final last = taps.length > 8 ? taps.sublist(taps.length - 8) : taps;
  final gaps = [for (var i = 1; i < last.length; i++) last[i].difference(last[i - 1]).inMilliseconds]..sort();
  final m = gaps[gaps.length ~/ 2];
  if (m <= 0) return null;
  return (60000 / m).round().clamp(40, 180);
}

// ---------------------------------------------------------------- our page

class _Page extends StatelessWidget {
  const _Page({required this.g, required this.field});
  final Together g;
  final TextEditingController field;
  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final p = context.desk;
    final theirs = g.pages[g.today]?.theirs?.text ?? '';
    final older = [for (final d in g.pageDays) if (d != g.today) d].take(7);
    Widget column(String label, Widget child) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.stampT.copyWith(color: p.pencil)),
            const SizedBox(height: 4),
            child,
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(prettyDay(g.today), style: t.script.copyWith(fontSize: 18)),
      const SizedBox(height: 6),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        column('YOURS', _field(context, field, 'Today, I…', key: const ValueKey('page-field'), onChanged: g.writePage, lines: 4)),
        Container(width: 1, height: 96, margin: const EdgeInsets.symmetric(horizontal: 10), color: p.pencil.withValues(alpha: 0.35)),
        column('THEIRS', Text(theirs.isEmpty ? '…' : theirs, key: const ValueKey('their-page'), style: t.text.copyWith(color: p.ink))),
      ]),
      for (final d in older) ...[
        const SizedBox(height: 12),
        Text(prettyDay(d).toUpperCase(), style: t.stampT.copyWith(color: p.pencil)),
        if (g.pages[d]!.mine != null) _Said(label: 'You', text: g.pages[d]!.mine!.text),
        if (g.pages[d]!.theirs != null) _Said(label: 'Them', text: g.pages[d]!.theirs!.text),
      ],
    ]);
  }
}

// ---------------------------------------------------------------- place letters

const placeChoices = ['Home', 'College', 'Library', 'Coaching'];

class _PlaceLetters extends StatefulWidget {
  const _PlaceLetters({required this.g, this.kit, this.locate});
  final Together g;
  final MediaKit? kit;
  final Locate? locate;
  @override
  State<_PlaceLetters> createState() => _PlaceLettersState();
}

class _PlaceLettersState extends State<_PlaceLetters> {
  String place = placeChoices.first;
  bool recording = false;
  String? note;
  final Stopwatch _sw = Stopwatch();
  final List<double> _levels = [];
  StreamSubscription<double>? _sub;

  Future<void> _record() async {
    final r = widget.kit?.recorder;
    if (r == null) return;
    if (!recording) {
      if (!await r.permitted()) {
        setState(() => note = 'The microphone is off for Rankwise.');
        return;
      }
      _levels.clear();
      _sub = r.levels.listen(_levels.add);
      await r.start();
      _sw
        ..reset()
        ..start();
      setState(() {
        recording = true;
        note = null;
      });
      return;
    }
    _sw.stop();
    await _sub?.cancel();
    final bytes = await r.stop();
    setState(() => recording = false);
    if (bytes == null || _sw.elapsed < const Duration(milliseconds: 600)) return;
    await widget.kit!.sendVoice(bytes, _sw.elapsed, List.of(_levels), place: place);
    if (mounted) setState(() => note = 'Sent. It opens when they are at $place.');
  }

  Future<void> _markHere(String label) async {
    final at = await widget.locate?.call();
    if (!mounted) return;
    if (at == null) {
      setState(() => note = 'Location is off for Rankwise.');
      return;
    }
    widget.g.setPlace(label, at.$1, at.$2);
    setState(() => note = '$label saved on this device.');
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    if (recording) unawaited(widget.kit?.recorder?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final p = context.desk;
    final canRecord = widget.kit?.recorder != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('A voice note that opens only when they get there.', style: t.small.copyWith(fontSize: 13.5)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in placeChoices)
          GestureDetector(
            key: ValueKey('place-$c'),
            onTap: () => setState(() => place = c),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: place == c ? p.mine : const Color(0x00000000),
                border: Border.all(color: place == c ? p.mine : p.pencil.withValues(alpha: 0.5)),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(c, style: t.small.copyWith(fontSize: 13.5, color: place == c ? p.mineInk : p.ink)),
            ),
          ),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        _Btn(
          key: const ValueKey('place-record'),
          label: recording ? 'Stop and send' : 'Record for $place',
          icon: recording ? Icons.stop_rounded : Icons.mic_none_rounded,
          onTap: canRecord ? _record : null,
        ),
        if (recording) ...[const SizedBox(width: 10), Text('recording…', style: t.script.copyWith(fontSize: 18, color: p.rust))],
      ]),
      const SizedBox(height: 14),
      Text('PLACES ON THIS DEVICE', style: t.stampT.copyWith(color: p.pencil)),
      const SizedBox(height: 4),
      Text('Mark where your places are, so their letters can open. Where you are never leaves this device.', style: t.italic.copyWith(fontSize: 13)),
      for (final c in placeChoices)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            Icon(widget.g.places.containsKey(c) ? Icons.place_rounded : Icons.place_outlined, size: 18, color: p.icon),
            const SizedBox(width: 6),
            Expanded(child: Text(c, style: t.small)),
            GestureDetector(
              key: ValueKey('mark-$c'),
              onTap: widget.locate == null ? null : () => _markHere(c),
              child: Text(widget.g.places.containsKey(c) ? 'Move here' : 'I am here', style: t.script.copyWith(fontSize: 18)),
            ),
            if (widget.g.places.containsKey(c)) ...[
              const SizedBox(width: 12),
              GestureDetector(onTap: () => widget.g.forgetPlace(c), child: Icon(Icons.close_rounded, size: 16, color: p.pencil)),
            ],
          ]),
        ),
      if (note != null) ...[const SizedBox(height: 8), Text(note!, key: const ValueKey('place-note'), style: t.script.copyWith(fontSize: 18))],
    ]);
  }
}

/// A place letter in the timeline. Mine: shows where it opens and whether it was. Theirs: sealed until this device is
/// at that place; [child] (the voice note) shows once it is open.
class PlaceSeal extends StatefulWidget {
  const PlaceSeal({super.key, required this.line, required this.child});
  final Line line;
  final Widget child;
  @override
  State<PlaceSeal> createState() => _PlaceSealState();
}

class _PlaceSealState extends State<PlaceSeal> {
  String? note;
  bool checking = false;

  Future<void> _try(Together g, Locate? locate) async {
    final place = widget.line.place!;
    if (!g.places.containsKey(place)) {
      setState(() => note = 'Mark where $place is in Desk first.');
      return;
    }
    setState(() => checking = true);
    final at = await locate?.call();
    if (!mounted) return;
    setState(() => checking = false);
    if (at == null) {
      setState(() => note = 'Location is off for Rankwise.');
      return;
    }
    if (g.near(place, at.$1, at.$2)) {
      HapticFeedback.mediumImpact();
      g.openLetter(widget.line.id);
    } else {
      setState(() => note = 'Not at $place yet.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = TogetherScope.of(context);
    final g = scope?.notifier;
    final l = widget.line;
    final t = context.deskType;
    final p = context.desk;
    final open = g?.isOpen(l.id) ?? false;
    if (l.mine) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        widget.child,
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(open ? Icons.mark_email_read_outlined : Icons.place_outlined, size: 14, color: p.stampOnMine),
            const SizedBox(width: 4),
            Text(open ? 'Opened at ${l.place}' : 'Opens at ${l.place}', style: t.stampT.copyWith(color: p.stampOnMine)),
          ]),
        ),
      ]);
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SizeTransition(sizeFactor: a, child: c)),
      child: open
          ? KeyedSubtree(key: const ValueKey('open'), child: widget.child)
          : GestureDetector(
              key: ValueKey('seal-${l.id}'),
              onTap: g == null || checking ? null : () => _try(g, scope?.locate),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.mail_lock_outlined, size: 22, color: p.rust),
                    const SizedBox(width: 8),
                    Text('Voice letter · opens at ${l.place}', style: t.text),
                  ]),
                  const SizedBox(height: 2),
                  Text(checking ? 'checking where you are…' : (note ?? 'Tap when you are there'), style: t.script.copyWith(fontSize: 17)),
                ]),
              ),
            ),
    );
  }
}

/// The timeline note for a screenshot or recording tried on their side.
class CaptureNote extends StatelessWidget {
  const CaptureNote({super.key, required this.line});
  final Line line;
  @override
  Widget build(BuildContext context) {
    final rec = line.call?['s'] == 'rec';
    final h = line.at.hour.toString().padLeft(2, '0'), m = line.at.minute.toString().padLeft(2, '0');
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.screenshot_outlined, size: 16, color: context.desk.rust),
      const SizedBox(width: 6),
      Text(rec ? 'They tried to record the screen · $h:$m' : 'They tried to take a screenshot · $h:$m', style: context.deskType.script.copyWith(fontSize: 18)),
    ]);
  }
}

/// A wax seal: their answer is in, but it stays closed until both have written. Breathes gently while waiting.
class _Seal extends StatefulWidget {
  const _Seal({required this.filled});
  final bool filled;
  @override
  State<_Seal> createState() => _SealState();
}

class _SealState extends State<_Seal> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    if (widget.filled) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Transform.scale(
        scale: 1 + 0.05 * Curves.easeInOut.transform(_c.value),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.filled ? p.rust : const Color(0x00000000),
            border: Border.all(color: widget.filled ? p.rust : p.pencil, width: 1.4),
            boxShadow: widget.filled ? [BoxShadow(color: p.shadow, blurRadius: 3, offset: const Offset(0, 1))] : null,
          ),
          child: Icon(Icons.lock_outline_rounded, size: 13, color: widget.filled ? const Color(0xFFF6ECDC) : p.pencil),
        ),
      ),
    );
  }
}

/// A focus-timer face: 60 ticks, a ripple on every beat, and (while held) a filled face and an arc for the time left.
class _DialPainter extends CustomPainter {
  _DialPainter({required this.p, required this.beat, required this.held, required this.holding});
  final DeskPalette p;
  final double beat, held;
  final bool holding;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 4;
    if (holding) canvas.drawCircle(c, r - 8, Paint()..color = p.mine);
    for (var i = 0; i < 60; i++) {
      final a = i * math.pi / 30 - math.pi / 2;
      final long = i % 5 == 0;
      final o = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(c + o * (r - (long ? 7 : 4)), c + o * r,
          Paint()
            ..color = p.pencil.withValues(alpha: long ? 0.8 : 0.4)
            ..strokeWidth = long ? 1.6 : 1
            ..strokeCap = StrokeCap.round);
    }
    if (held > 0) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r + 2), -math.pi / 2, 2 * math.pi * (1 - held), false,
          Paint()
            ..color = p.rust
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round);
    }
    if (beat >= 0) {
      // Two ripples, a lub and a dub.
      for (final lag in [0.0, 0.22]) {
        final v = ((beat - lag) / (1 - lag)).clamp(0.0, 1.0);
        if (v <= 0) continue;
        canvas.drawCircle(
            c,
            r - 10 + 22 * Curves.easeOut.transform(v),
            Paint()
              ..color = p.rust.withValues(alpha: 0.45 * (1 - v))
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2);
      }
    }
    canvas.drawCircle(
        c,
        r - 10,
        Paint()
          ..color = holding ? p.mine : p.pencil.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
  }

  @override
  bool shouldRepaint(_DialPainter o) => o.beat != beat || o.held != held || o.holding != holding || o.p != p;
}

const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

/// "Tuesday, 15 December" for a day key.
String prettyDay(String key) {
  final d = DateTime.tryParse(key);
  if (d == null) return key;
  return '${_days[d.weekday - 1]}, ${d.day} ${_monthNames[d.month - 1]}';
}
