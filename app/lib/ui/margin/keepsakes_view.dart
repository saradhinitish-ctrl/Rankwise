import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, Material, MaterialType, TextInputType;

import '../../margin/keepsakes.dart';
import '../../margin/media.dart' show AttKind;
import '../../margin/thread.dart';
import '../../sync/signals.dart' show Presence;
import 'desk_art.dart';
import 'thread_view.dart' show LineAction;
import 'capsule_view.dart';

/// The cues beside the notes' title (Kira, 15 Dec), none of them a word: a lamp that is lit while the other person
/// has their notes open, a study flame that sends a pulse ("thinking of you") and glows when one arrives, the days
/// to the next meetup dressed as a revision date, and the box that holds highlights, the countdown and sealed notes.
class KeepsakeCues extends StatefulWidget {
  const KeepsakeCues({super.key, required this.keepsakes, required this.onOpen, this.presence});
  final Keepsakes keepsakes;
  final ValueListenable<Presence>? presence;
  final VoidCallback onOpen;
  @override
  State<KeepsakeCues> createState() => _KeepsakeCuesState();
}

class _KeepsakeCuesState extends State<KeepsakeCues> with TickerProviderStateMixin {
  late final glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  late final sent = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final lampPulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
  Presence _last = Presence.offline;

  Keepsakes get k => widget.keepsakes;

  @override
  void initState() {
    super.initState();
    k.addListener(_changed);
    k.arrived.addListener(_arrived);
    widget.presence?.addListener(_presence);
    _last = widget.presence?.value ?? Presence.offline;
    if (k.pulsesWaiting > 0) glow.forward(from: 0);
  }

  @override
  void dispose() {
    k.removeListener(_changed);
    k.arrived.removeListener(_arrived);
    widget.presence?.removeListener(_presence);
    glow.dispose();
    sent.dispose();
    lampPulse.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  void _arrived() {
    HapticFeedback.lightImpact();
    glow.forward(from: 0);
  }

  void _presence() {
    final p = widget.presence!.value;
    if (p.index > Presence.offline.index && _last == Presence.offline) lampPulse.forward(from: 0); // 1 → 1.4 → 1 (5.8)
    _last = p;
    setState(() {});
  }

  void _pulse() {
    final waiting = k.pulsesWaiting > 0;
    k.seenPulses();
    if (k.pulse()) {
      HapticFeedback.selectionClick();
      sent.forward(from: 0);
    } else if (!waiting) {
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final pr = widget.presence?.value ?? Presence.offline;
    final cd = k.countdown;
    final days = cd?.daysLeft(DateTime.now());
    final waiting = k.pulsesWaiting;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      // The lamp.
      Semantics(
        label: 'Lamp',
        child: AnimatedBuilder(
          animation: lampPulse,
          builder: (c, _) {
            final s = 1 + 0.4 * math.sin(lampPulse.value * math.pi);
            const mint = Color(0xFF3FAE7C);
            return Transform.scale(
              scale: s,
              child: AnimatedContainer(
                key: ValueKey('lamp-${pr.name}'),
                duration: const Duration(milliseconds: 260),
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: pr.index >= Presence.inChat.index ? mint : const Color(0x00000000),
                  border: Border.all(color: pr == Presence.offline ? p.pencil.withValues(alpha: 0.35) : mint, width: 1.5),
                  boxShadow: pr.index >= Presence.inChat.index ? [BoxShadow(color: mint.withValues(alpha: 0.45), blurRadius: 6)] : null,
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(width: 6),
      // The study flame: tap to send a pulse; it glows when theirs arrives.
      GestureDetector(
        key: const ValueKey('pulse'),
        behavior: HitTestBehavior.opaque,
        onTap: _pulse,
        child: Semantics(
          button: true,
          label: 'Streak',
          child: SizedBox(
            width: 34,
            height: 40,
            child: AnimatedBuilder(
              animation: Listenable.merge([glow, sent]),
              builder: (c, _) {
                final g = waiting > 0 ? (0.55 + 0.45 * math.sin(glow.value * math.pi * 3).abs()) : math.sin(glow.value * math.pi);
                final ring = sent.value;
                return Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                  if (ring > 0 && ring < 1)
                    Container(
                      width: 18 + 22 * ring,
                      height: 18 + 22 * ring,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.rust.withValues(alpha: 0.6 * (1 - ring)), width: 1.5)),
                    ),
                  Transform.scale(
                    scale: 1 + 0.18 * g,
                    child: Icon(
                      waiting > 0 || g > 0.05 ? Icons.local_fire_department_rounded : Icons.local_fire_department_outlined,
                      size: 21,
                      color: Color.lerp(p.icon, p.rust, waiting > 0 ? 1 : g),
                      shadows: g > 0.05 ? [Shadow(color: p.rust.withValues(alpha: 0.5 * g), blurRadius: 10)] : null,
                    ),
                  ),
                  if (waiting > 0)
                    Positioned(
                      right: 1,
                      top: 5,
                      child: Text('$waiting', key: const ValueKey('pulse-count'), style: type.small.copyWith(fontSize: 10.5, color: p.rust, fontWeight: FontWeight.w700)),
                    ),
                ]);
              },
            ),
          ),
        ),
      ),
      if (cd != null && days != null && days >= 0)
        GestureDetector(
          onTap: widget.onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.event_outlined, size: 16, color: days == 0 ? p.rust : p.icon),
              const SizedBox(width: 3),
              Text(days == 0 ? 'today' : '${days}d', key: const ValueKey('countdown-chip'), style: type.script.copyWith(fontSize: 19, color: days == 0 ? p.rust : p.script)),
            ]),
          ),
        ),
      GestureDetector(
        key: const ValueKey('keepsakes'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpen,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Stack(clipBehavior: Clip.none, children: [
            Icon(Icons.inventory_2_outlined, size: 20, color: p.icon),
            if (k.lettersWaiting > 0)
              Positioned(right: -3, top: -3, child: Container(width: 7, height: 7, decoration: BoxDecoration(color: p.rust, shape: BoxShape.circle))),
          ]),
        ),
      ),
    ]);
  }
}

/// The Highlight entry in a line's menu.
List<LineAction> keepsakeActions(Keepsakes k, Line l) {
  if (l.isNote || l.gone || l.staged) return const [];
  final on = k.isHighlighted(l.id);
  return [
    LineAction(key: 'highlight', icon: on ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded, label: on ? 'Remove highlight' : 'Highlight', onTap: () => k.highlight(l.id, !on)),
  ];
}

/// Wraps the notes with the box: a panel that slides over them with three pages.
class KeepsakesLayer extends StatefulWidget {
  const KeepsakesLayer({super.key, required this.keepsakes, required this.thread, required this.open, required this.child, this.clock, this.changeDecoy});
  final Future<bool> Function(String room, String? decoy)? changeDecoy;
  final Keepsakes keepsakes;
  final Thread thread;
  final ValueNotifier<bool> open;
  final Widget child;
  final DateTime Function()? clock;
  @override
  State<KeepsakesLayer> createState() => _KeepsakesLayerState();
}

enum _Page { highlights, countdown, letters, pins }

class _KeepsakesLayerState extends State<KeepsakesLayer> {
  _Page page = _Page.highlights;

  @override
  void initState() {
    super.initState();
    widget.open.addListener(_changed);
    widget.keepsakes.addListener(_changed);
  }

  @override
  void dispose() {
    widget.open.removeListener(_changed);
    widget.keepsakes.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  DateTime get now => (widget.clock ?? DateTime.now)();

  @override
  Widget build(BuildContext context) {
    final open = widget.open.value;
    final still = MediaQuery.of(context).disableAnimations;
    return Stack(children: [
      Positioned.fill(child: widget.child),
      if (open)
        Positioned.fill(
          child: GestureDetector(onTap: () => widget.open.value = false, child: Container(color: const Color(0x33000000))),
        ),
      AnimatedPositioned(
        duration: still ? Duration.zero : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        left: 0,
        right: 0,
        top: open ? 70 : MediaQuery.sizeOf(context).height + 20,
        bottom: open ? 0 : -MediaQuery.sizeOf(context).height,
        child: open ? _panel(context) : const SizedBox.shrink(),
      ),
    ]);
  }

  Widget _panel(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    Widget tab(_Page x, String label) => GestureDetector(
          key: ValueKey('ks-${x.name}'),
          onTap: () => setState(() => page = x),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(label,
                style: type.script.copyWith(fontSize: 21, color: page == x ? p.rust : p.script, decoration: page == x ? TextDecoration.underline : null)),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: p.strip,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 18, offset: const Offset(0, -2))],
      ),
      child: Column(children: [
        const SizedBox(height: 6),
        Tape(width: 48, height: 12, seed: 7),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 6, 0),
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
            tab(_Page.highlights, 'Highlights'),
            tab(_Page.countdown, 'Next revision'),
            tab(_Page.letters, 'Open when'),
            if (widget.changeDecoy != null) tab(_Page.pins, 'PIN'),
            const SizedBox(width: 12),
            GestureDetector(
              key: const ValueKey('ks-close'),
              onTap: () => widget.open.value = false,
              child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, size: 20, color: p.icon)),
            ),
          ])),
        ),
        PencilRule(color: p.pencil.withValues(alpha: 0.3), seed: 3),
        Expanded(
          child: CustomPaint(
            painter: _Ruled(p.pencil.withValues(alpha: p.night ? 0.07 : 0.10), p.rust.withValues(alpha: 0.16)),
            child: AnimatedSwitcher(
              duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 220),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: Tween(begin: const Offset(0, 0.02), end: Offset.zero).animate(a), child: c),
              ),
              child: KeyedSubtree(key: ValueKey(page), child: switch (page) {
            _Page.highlights => _Highlights(keepsakes: widget.keepsakes, thread: widget.thread),
            _Page.countdown => _CountdownPage(keepsakes: widget.keepsakes, now: now),
            _Page.letters => _Letters(keepsakes: widget.keepsakes, now: now),
            _Page.pins => _DecoyPage(change: widget.changeDecoy!),
              }),
            ),
          ),
        ),
      ]),
    );
  }
}

String _date(DateTime t) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${t.day} ${m[t.month - 1]} ${t.year}';
}

String _ms(int ms) {
  final s = (ms / 1000).round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Shared moments: lines either of you highlighted, and every voice note, oldest first, under month headings.
class _Highlights extends StatelessWidget {
  const _Highlights({required this.keepsakes, required this.thread});
  final Keepsakes keepsakes;
  final Thread thread;

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final ids = keepsakes.highlights.toSet();
    final items = [
      for (final l in thread.lines)
        if (!l.gone && !l.isNote && (ids.contains(l.id) || l.att.any((a) => a.kind == AttKind.voice))) l
    ];
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text('Highlight a note (hold it, then Highlight) and it is kept here for both of you, with every voice note.',
              textAlign: TextAlign.center, style: type.italic.copyWith(color: p.pencil)),
        ),
      );
    }
    String? month;
    final rows = <Widget>[];
    for (final l in items) {
      final mo = '${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][l.at.month - 1]} ${l.at.year}';
      if (mo != month) {
        month = mo;
        rows.add(Padding(padding: const EdgeInsets.fromLTRB(18, 18, 20, 2), child: Text(mo, style: type.script.copyWith(fontSize: 24, color: p.rust))));
      }
      final voice = l.att.where((a) => a.kind == AttKind.voice).firstOrNull;
      final photos = l.att.where((a) => a.kind == AttKind.photo && a.thumb != null).toList();
      final seed = l.id.hashCode;
      final tilt = ((seed % 7) - 3) * 0.004;
      rows.add(Padding(
        key: ValueKey('moment-${l.id}'),
        padding: const EdgeInsets.fromLTRB(16, 6, 18, 6),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 26,
              child: CustomPaint(painter: _Spine(p.pencil.withValues(alpha: 0.4), l.mine ? p.rust : p.icon, ids.contains(l.id))),
            ),
            Expanded(
              child: Transform.rotate(
                angle: tilt,
                child: Stack(clipBehavior: Clip.none, children: [
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 9),
                    decoration: BoxDecoration(
                      color: l.mine ? p.mine : p.her,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: l.mine ? p.mineEdge : p.edge, width: 0.8),
                      boxShadow: [BoxShadow(color: p.shadow, blurRadius: 6, offset: const Offset(0, 2))],
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (photos.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Wrap(spacing: 5, runSpacing: 5, children: [
                            for (final a in photos.take(4))
                              ClipRRect(borderRadius: BorderRadius.circular(2), child: Image.memory(a.thumb!, width: 70, height: 70, fit: BoxFit.cover)),
                          ]),
                        ),
                      if (voice != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(children: [
                            Icon(Icons.graphic_eq_rounded, size: 18, color: l.mine ? p.mineInk : p.rust),
                            const SizedBox(width: 6),
                            Expanded(child: _Wave(bars: voice.wave, color: (l.mine ? p.mineInk : p.herInk).withValues(alpha: 0.55))),
                            const SizedBox(width: 8),
                            Text(_ms(voice.ms), style: type.small.copyWith(fontSize: 12.5, color: l.mine ? p.mineInk : p.herInk)),
                          ]),
                        ),
                      if (l.text.isNotEmpty)
                        Text(l.text, maxLines: 8, overflow: TextOverflow.ellipsis, style: type.text.copyWith(color: l.mine ? p.mineInk : p.herInk)),
                      const SizedBox(height: 6),
                      Row(children: [
                        if (ids.contains(l.id)) Icon(Icons.bookmark_rounded, size: 13, color: p.rust),
                        if (ids.contains(l.id)) const SizedBox(width: 4),
                        Text(_date(l.at), style: type.small.copyWith(fontSize: 12, color: (l.mine ? p.mineInk : p.herInk).withValues(alpha: 0.6))),
                      ]),
                    ]),
                  ),
                  Positioned(top: -1, left: 18 + (seed % 40).toDouble(), child: Tape(width: 38, height: 12, seed: seed, angle: tilt * 6)),
                ]),
              ),
            ),
          ]),
        ),
      ));
    }
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: rows);
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.controller, required this.hint, this.lines = 1, this.fieldKey, this.obscure = false});
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final int lines;
  final Key? fieldKey;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: p.her, borderRadius: BorderRadius.circular(6), border: Border.all(color: p.edge)),
      child: Material(
        type: MaterialType.transparency,
        child: TextField(
          key: fieldKey,
          controller: controller,
          obscureText: obscure,
          keyboardType: obscure ? TextInputType.number : null,
          minLines: lines,
          maxLines: lines == 1 ? 1 : 10,
          maxLength: lines == 1 ? 60 : Keepsakes.maxLetterLength,
          style: type.text,
          cursorColor: p.rust,
          enableIMEPersonalizedLearning: false,
          decoration: InputDecoration(isDense: true, border: InputBorder.none, counterText: '', hintText: hint, hintStyle: type.italic.copyWith(color: p.pencil)),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.onTap, this.strong = false, super.key});
  final String label;
  final VoidCallback? onTap;
  final bool strong;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(color: strong ? p.rust : p.her, borderRadius: BorderRadius.circular(18), border: Border.all(color: strong ? p.rust : p.edge)),
          child: Text(label, style: type.small.copyWith(color: strong ? const Color(0xFFFFFFFF) : p.herInk, fontWeight: strong ? FontWeight.w700 : null)),
        ),
      ),
    );
  }
}

/// A day picker made of steps (no calendar widget: it reads like a study planner).
class _DayStepper extends StatelessWidget {
  const _DayStepper({required this.days, required this.onChanged, required this.now});
  final int days;
  final ValueChanged<int> onChanged;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final type = context.deskType;
    final day = DateTime(now.year, now.month, now.day).add(Duration(days: days));
    return Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      _Pill(key: const ValueKey('day-minus'), label: '−1', onTap: days > 0 ? () => onChanged(days - 1) : null),
      _Pill(key: const ValueKey('day-plus'), label: '+1', onTap: () => onChanged(days + 1)),
      _Pill(key: const ValueKey('day-week'), label: '+7', onTap: () => onChanged(days + 7)),
      _Pill(key: const ValueKey('day-month'), label: '+30', onTap: () => onChanged(days + 30)),
      _Pill(key: const ValueKey('day-year'), label: '+1 yr', onTap: () => onChanged(days + 365)),
      Text('${_date(day)}${days == 0 ? ' (today)' : ', in $days ${days == 1 ? 'day' : 'days'}'}', key: const ValueKey('day-shown'), style: type.small),
    ]);
  }
}

class _CountdownPage extends StatefulWidget {
  const _CountdownPage({required this.keepsakes, required this.now});
  final Keepsakes keepsakes;
  final DateTime now;
  @override
  State<_CountdownPage> createState() => _CountdownPageState();
}

class _CountdownPageState extends State<_CountdownPage> {
  late final label = TextEditingController(text: widget.keepsakes.countdown?.label ?? '');
  late int days = math.max(0, widget.keepsakes.countdown?.daysLeft(widget.now) ?? 7);

  @override
  void dispose() {
    label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final cd = widget.keepsakes.countdown;
    final left = cd?.daysLeft(widget.now);
    return ListView(padding: const EdgeInsets.all(20), children: [
      if (cd != null && left != null && left >= 0) ...[
        const SizedBox(height: 6),
        Center(child: _CalendarPage(left: left, at: cd.at)),
        const SizedBox(height: 14),
        Center(child: Text(left == 0 ? cd.label : '${left == 1 ? 'day' : 'days'} to ${cd.label.toLowerCase()}', style: type.script.copyWith(fontSize: 23))),
        const SizedBox(height: 26),
      ],
      Text('Shown to both of you as a revision date. Pick the day you next meet.', style: type.italic.copyWith(color: p.pencil)),
      const SizedBox(height: 10),
      _Field(controller: label, hint: Keepsakes.defaultCountdownLabel, fieldKey: const ValueKey('countdown-label')),
      const SizedBox(height: 10),
      _DayStepper(days: days, now: widget.now, onChanged: (d) => setState(() => days = d)),
      const SizedBox(height: 16),
      Row(children: [
        _Pill(
          key: const ValueKey('countdown-save'),
          label: 'Save',
          strong: true,
          onTap: () {
            final d = DateTime(widget.now.year, widget.now.month, widget.now.day).add(Duration(days: days));
            widget.keepsakes.setCountdown(label.text, d);
            HapticFeedback.selectionClick();
          },
        ),
        const SizedBox(width: 10),
        if (cd != null) _Pill(key: const ValueKey('countdown-clear'), label: 'Clear', onTap: () => widget.keepsakes.setCountdown('', null)),
      ]),
    ]);
  }
}

class _Letters extends StatefulWidget {
  const _Letters({required this.keepsakes, required this.now});
  final Keepsakes keepsakes;
  final DateTime now;
  @override
  State<_Letters> createState() => _LettersState();
}

class _LettersState extends State<_Letters> {
  bool writing = false, busy = false;
  String? reading;
  final title = TextEditingController(), body = TextEditingController();
  final draft = CapsuleDraft(); // time capsule: photos and voices sealed in with the note
  int days = 7;

  @override
  void initState() {
    super.initState();
    body.addListener(_typed); // Seal wakes up once there is something to seal
  }

  void _typed() => setState(() {});

  @override
  void dispose() {
    draft.dispose();
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> _seal() async {
    setState(() => busy = true);
    final d = DateTime(widget.now.year, widget.now.month, widget.now.day, 7).add(Duration(days: days));
    final att = List.of(draft.items);
    await widget.keepsakes.write(title: title.text.trim().isEmpty ? (att.isEmpty ? 'Open when…' : 'Time capsule') : title.text, text: body.text, openAt: d, att: att);
    HapticFeedback.mediumImpact();
    title.clear();
    body.clear();
    draft.clear();
    if (mounted) {
      setState(() {
        busy = false;
        writing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final k = widget.keepsakes;
    final l = reading == null ? null : k.letter(reading!);
    if (l != null) {
      return ListView(padding: const EdgeInsets.all(22), children: [
        GestureDetector(onTap: () => setState(() => reading = null), child: Text('‹ back', style: type.script.copyWith(fontSize: 20))),
        const SizedBox(height: 12),
        Text(l.title, style: type.script.copyWith(fontSize: 28, color: p.rust)),
        const SizedBox(height: 4),
        Text('${l.mine ? 'Yours' : 'Theirs'} · opens ${_date(l.openAt)}', style: type.small.copyWith(color: p.pencil)),
        const SizedBox(height: 16),
        _PopOpen(child: Text(l.text ?? '', key: const ValueKey('letter-text'), style: type.text.copyWith(fontSize: 18, height: 1.5))),
        if (l.capsule) CapsuleContents(letter: l),
      ]);
    }
    if (writing) {
      return ListView(padding: const EdgeInsets.all(20), children: [
        Text('Write it now; it stays sealed until the day. Not even their phone can open it early.', style: type.italic.copyWith(color: p.pencil)),
        const SizedBox(height: 10),
        _Field(controller: title, hint: 'Open when… (they see this)', fieldKey: const ValueKey('letter-title')),
        const SizedBox(height: 8),
        _Field(controller: body, hint: 'The note', lines: 6, fieldKey: const ValueKey('letter-body')),
        const SizedBox(height: 10),
        CapsuleTray(draft: draft),
        const SizedBox(height: 12),
        _DayStepper(days: days, now: widget.now, onChanged: (d) => setState(() => days = math.max(1, d))),
        const SizedBox(height: 16),
        Row(children: [
          ListenableBuilder(
            listenable: Listenable.merge([draft, body]),
            builder: (context, _) => _Pill(
                key: const ValueKey('letter-seal'),
                label: busy ? 'Sealing…' : (draft.items.isEmpty ? 'Seal' : 'Seal the capsule'),
                strong: true,
                onTap: busy || draft.busy || (body.text.trim().isEmpty && draft.items.isEmpty) ? null : _seal),
          ),
          const SizedBox(width: 10),
          _Pill(label: 'Cancel', onTap: () => setState(() => writing = false)),
        ]),
      ]);
    }
    final ls = k.letters;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Align(alignment: Alignment.centerLeft, child: _Pill(key: const ValueKey('letter-new'), label: 'Write one', strong: true, onTap: () => setState(() => writing = true))),
      const SizedBox(height: 12),
      if (ls.isEmpty)
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Notes that open on a day you choose: a birthday, the evening after an exam. Add photos and voices to make it a time capsule for your anniversary.', textAlign: TextAlign.center, style: type.italic.copyWith(color: p.pencil)),
        ),
      for (final l in ls) _envelope(context, l),
    ]);
  }

  Widget _envelope(BuildContext context, Letter l) {
    final p = context.desk;
    final type = context.deskType;
    final sealed = !l.mine && l.text == null;
    final left = DateTime(l.openAt.year, l.openAt.month, l.openAt.day).difference(DateTime(widget.now.year, widget.now.month, widget.now.day)).inDays;
    final status = sealed
        ? (l.openAt.isAfter(widget.now) ? (left <= 0 ? 'opens later today' : 'opens in $left ${left == 1 ? 'day' : 'days'}') : 'opens as soon as they are online')
        : l.mine
            ? (l.released ? 'opened ${_date(l.openAt)}' : 'sealed until ${_date(l.openAt)}')
            : (l.read ? 'opened' : 'ready to open');
    final fresh = !l.mine && !l.read && !sealed;
    final seed = l.id.hashCode;
    return GestureDetector(
      key: ValueKey('letter-${l.id}'),
      onTap: sealed
          ? () => HapticFeedback.heavyImpact()
          : () {
              k(l);
              setState(() => reading = l.id);
            },
      onLongPress: l.mine && !l.released ? () => widget.keepsakes.tearUp(l.id) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Transform.rotate(
          angle: ((seed % 5) - 2) * 0.006,
          child: _Wobble(
            on: fresh,
            child: CustomPaint(
              painter: _EnvelopePainter(paper: l.mine ? p.mine : p.her, edge: l.mine ? p.mineEdge : p.edge, line: (l.mine ? p.mineInk : p.herInk).withValues(alpha: 0.18),
                  shadow: p.shadow, wax: p.rust, open: l.mine ? l.released : l.read, sealed: sealed || (l.mine && !l.released)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 44, 16, 14),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: type.script.copyWith(fontSize: 23, height: 1.1, color: l.mine ? p.mineInk : p.herInk)),
                      const SizedBox(height: 4),
                      Text('${l.mine ? 'from you · ' : ''}$status${l.capsule ? ' · ${capsuleSummary(l)}' : ''}',
                          style: type.small.copyWith(fontSize: 12.5, color: (l.mine ? p.mineInk : p.herInk).withValues(alpha: 0.65))),
                    ]),
                  ),
                  // Time capsule: its own little seal, which cracks open on the day.
                  if (l.capsule) Padding(padding: const EdgeInsets.only(left: 8), child: CapsuleSeal(sealed: l.text == null || (l.mine && l.openAt.isAfter(widget.now)), size: 28)),
                  if (fresh) Icon(Icons.auto_awesome_rounded, size: 18, color: p.rust),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void k(Letter l) => widget.keepsakes.markRead(l.id);
}

/// The opened text unfolds: a quick fade and rise, once.
class _PopOpen extends StatelessWidget {
  const _PopOpen({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: MediaQuery.of(context).disableAnimations ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        builder: (c, v, ch) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: ch)),
        child: child,
      );
}

/// Add, change or remove the decoy PIN: it opens a plain study notebook, exactly the way the real PIN opens these
/// notes, so nobody watching can tell which one was typed.
class _DecoyPage extends StatefulWidget {
  const _DecoyPage({required this.change});
  final Future<bool> Function(String room, String? decoy) change;
  @override
  State<_DecoyPage> createState() => _DecoyPageState();
}

class _DecoyPageState extends State<_DecoyPage> {
  final room = TextEditingController(), decoy = TextEditingController();
  String? note;
  bool busy = false;

  @override
  void dispose() {
    room.dispose();
    decoy.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final d = decoy.text.trim();
    if (d.isNotEmpty && !RegExp(r'^\d{6,10}$').hasMatch(d)) return setState(() => note = 'A PIN is 6 to 10 digits.');
    setState(() => busy = true);
    String msg;
    try {
      final ok = await widget.change(room.text.trim(), d.isEmpty ? null : d);
      msg = ok ? (d.isEmpty ? 'Decoy PIN removed.' : 'Decoy PIN saved.') : 'That isn\'t your PIN.';
    } catch (e) {
      msg = e.toString();
    }
    room.clear();
    if (!mounted) return;
    setState(() {
      busy = false;
      note = msg;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Decoy PIN', style: type.script.copyWith(fontSize: 26)),
      const SizedBox(height: 6),
      Text('If someone makes you open the app, type the decoy instead. It opens a plain study notebook the same way your PIN opens these notes, and it never counts as a wrong try.',
          style: type.italic.copyWith(color: p.pencil)),
      const SizedBox(height: 14),
      _Field(controller: room, hint: 'Your PIN', obscure: true, fieldKey: const ValueKey('decoy-current')),
      const SizedBox(height: 8),
      _Field(controller: decoy, hint: 'New decoy PIN (empty removes it)', obscure: true, fieldKey: const ValueKey('decoy-new')),
      const SizedBox(height: 14),
      Row(children: [
        _Pill(key: const ValueKey('decoy-save'), label: busy ? 'Saving…' : 'Save', strong: true, onTap: busy ? null : _save),
        const SizedBox(width: 12),
        if (note != null) Expanded(child: Text(note!, key: const ValueKey('decoy-note'), style: type.small)),
      ]),
    ]);
  }
}

/// Faint notebook lines with a margin rule, behind the box's pages.
class _Ruled extends CustomPainter {
  _Ruled(this.line, this.margin);
  final Color line, margin;
  @override
  void paint(Canvas canvas, Size size) {
    final l = Paint()..color = line..strokeWidth = 1;
    for (var y = 34.0; y < size.height; y += 30) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), l);
    }
    canvas.drawLine(const Offset(12, 0), Offset(12, size.height), Paint()..color = margin..strokeWidth = 1.2);
  }

  @override
  bool shouldRepaint(_Ruled o) => o.line != line || o.margin != margin;
}

/// The timeline's pencil spine with a dot per moment (filled when highlighted, a ring for a voice note).
class _Spine extends CustomPainter {
  _Spine(this.line, this.dot, this.kept);
  final Color line, dot;
  final bool kept;
  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2 - 2;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), Paint()..color = line..strokeWidth = 1.2);
    final c = Offset(x, 24);
    canvas.drawCircle(c, 5.5, Paint()..color = kept ? dot : const Color(0x00000000));
    canvas.drawCircle(c, 5.5, Paint()..color = dot..style = PaintingStyle.stroke..strokeWidth = 1.6);
  }

  @override
  bool shouldRepaint(_Spine o) => o.line != line || o.dot != dot || o.kept != kept;
}

/// A voice note's waveform, drawn small.
class _Wave extends StatelessWidget {
  const _Wave({required this.bars, required this.color});
  final List<int> bars;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(height: 18, child: CustomPaint(painter: _WavePainter(bars, color)));
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.bars, this.color);
  final List<int> bars;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final b = bars.isEmpty ? List.generate(40, (i) => 30 + (i * 37 % 60)) : bars;
    final n = math.min(b.length, (size.width / 4).floor());
    if (n <= 0) return;
    final paint = Paint()..color = color..strokeWidth = 2.2..strokeCap = StrokeCap.round;
    for (var i = 0; i < n; i++) {
      final v = b[(i * b.length / n).floor()].clamp(6, 100) / 100;
      final x = i * size.width / n + 1;
      final h = size.height * v;
      canvas.drawLine(Offset(x, (size.height - h) / 2), Offset(x, (size.height + h) / 2), paint);
    }
  }

  @override
  bool shouldRepaint(_WavePainter o) => o.bars != bars || o.color != color;
}

/// A tear-off calendar page, taped to the notebook: the month on a rust band, the days left large in pen.
class _CalendarPage extends StatelessWidget {
  const _CalendarPage({required this.left, required this.at});
  final int left;
  final DateTime at;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: MediaQuery.of(context).disableAnimations ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (c, v, ch) => Transform.rotate(angle: -0.035 * v + 0.05 * (1 - v), child: Transform.scale(scale: 0.85 + 0.15 * v, child: ch)),
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
        Container(
          width: 168,
          margin: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            color: p.her,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [BoxShadow(color: p.shadow, blurRadius: 12, offset: const Offset(0, 4))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: double.infinity,
              color: p.rust,
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Text('${months[at.month - 1]} ${at.day}', textAlign: TextAlign.center,
                  style: type.small.copyWith(color: const Color(0xFFFFFFFF), fontWeight: FontWeight.w800, letterSpacing: 2.5, fontSize: 13)),
            ),
            const SizedBox(height: 4),
            Text(left == 0 ? 'today' : '$left', key: const ValueKey('countdown-big'),
                style: type.script.copyWith(fontSize: left == 0 ? 52 : 76, height: 1.05, color: p.herInk)),
            Text(left == 0 ? days[at.weekday - 1] : (left == 1 ? 'day left' : 'days left'),
                style: type.small.copyWith(fontSize: 12.5, letterSpacing: 1.2, color: p.herInk.withValues(alpha: 0.6))),
            const SizedBox(height: 12),
          ]),
        ),
        Positioned(top: -2, child: Tape(width: 54, height: 14, seed: at.day)),
      ]),
    );
  }
}

/// An envelope: paper, a folded flap, and a wax seal while it is still closed.
class _EnvelopePainter extends CustomPainter {
  _EnvelopePainter({required this.paper, required this.edge, required this.line, required this.shadow, required this.wax, required this.open, required this.sealed});
  final Color paper, edge, line, shadow, wax;
  final bool open, sealed;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4));
    canvas.drawRRect(r.shift(const Offset(0, 3)), Paint()..color = shadow..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawRRect(r, Paint()..color = paper);
    canvas.drawRRect(r, Paint()..color = edge..style = PaintingStyle.stroke..strokeWidth = 0.8);
    final flapH = 34.0;
    final mid = size.width / 2;
    final flap = Path()
      ..moveTo(2, 2)
      ..lineTo(mid, flapH)
      ..lineTo(size.width - 2, 2);
    final l = Paint()..color = line..style = PaintingStyle.stroke..strokeWidth = 1.2;
    if (open) {
      canvas.drawLine(Offset(2, flapH * 0.25), Offset(size.width - 2, flapH * 0.25), l);
    } else {
      canvas.drawPath(flap, l);
    }
    if (sealed) {
      final c = Offset(mid, flapH);
      canvas.drawCircle(c + const Offset(0, 1.5), 11.5, Paint()..color = shadow);
      final waxPath = Path();
      for (var i = 0; i <= 14; i++) {
        final a = i / 14 * math.pi * 2;
        final rr = 11 + (i.isEven ? 0.9 : -0.6);
        final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
        i == 0 ? waxPath.moveTo(pt.dx, pt.dy) : waxPath.lineTo(pt.dx, pt.dy);
      }
      waxPath.close();
      canvas.drawPath(waxPath, Paint()..color = wax);
      canvas.drawCircle(c, 6.5, Paint()..color = const Color(0x33FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 1.2);
      canvas.drawCircle(c + const Offset(-3, -3), 2.2, Paint()..color = const Color(0x40FFFFFF));
    }
  }

  @override
  bool shouldRepaint(_EnvelopePainter o) => o.paper != paper || o.open != open || o.sealed != sealed || o.wax != wax;
}

/// A note that just opened for you nudges itself once in a while, so it's noticed without a word.
class _Wobble extends StatefulWidget {
  const _Wobble({required this.on, required this.child});
  final bool on;
  final Widget child;
  @override
  State<_Wobble> createState() => _WobbleState();
}

class _WobbleState extends State<_Wobble> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Wobble old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final go = widget.on && !MediaQuery.of(context).disableAnimations;
    if (go && !c.isAnimating) c.repeat();
    if (!go && c.isAnimating) c.stop();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: c,
        builder: (ctx, ch) {
          final t = c.value;
          final a = t < 0.18 ? math.sin(t / 0.18 * math.pi * 3) * 0.03 * (1 - t / 0.18) : 0.0;
          return Transform.rotate(angle: a, child: ch);
        },
        child: widget.child,
      );
}
