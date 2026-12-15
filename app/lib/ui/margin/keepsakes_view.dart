import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, Material, MaterialType;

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
  const KeepsakesLayer({super.key, required this.keepsakes, required this.thread, required this.open, required this.child, this.clock});
  final Keepsakes keepsakes;
  final Thread thread;
  final ValueNotifier<bool> open;
  final Widget child;
  final DateTime Function()? clock;
  @override
  State<KeepsakesLayer> createState() => _KeepsakesLayerState();
}

enum _Page { highlights, countdown, letters }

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
          child: Row(children: [
            tab(_Page.highlights, 'Highlights'),
            tab(_Page.countdown, 'Next revision'),
            tab(_Page.letters, 'Open when'),
            const Spacer(),
            GestureDetector(
              key: const ValueKey('ks-close'),
              onTap: () => widget.open.value = false,
              child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.close_rounded, size: 20, color: p.icon)),
            ),
          ]),
        ),
        PencilRule(color: p.pencil.withValues(alpha: 0.3), seed: 3),
        Expanded(
          child: switch (page) {
            _Page.highlights => _Highlights(keepsakes: widget.keepsakes, thread: widget.thread),
            _Page.countdown => _CountdownPage(keepsakes: widget.keepsakes, now: now),
            _Page.letters => _Letters(keepsakes: widget.keepsakes, now: now),
          },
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
        rows.add(Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 4), child: Text(mo, style: type.script.copyWith(fontSize: 22))));
      }
      final voice = l.att.where((a) => a.kind == AttKind.voice).firstOrNull;
      final photos = l.att.where((a) => a.kind == AttKind.photo && a.thumb != null).toList();
      rows.add(Padding(
        key: ValueKey('moment-${l.id}'),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 22,
            child: Column(children: [
              const SizedBox(height: 6),
              Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: l.mine ? p.rust : p.icon)),
            ]),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: l.mine ? p.mine : p.her, borderRadius: BorderRadius.circular(6), boxShadow: [BoxShadow(color: p.shadow, blurRadius: 3)]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (photos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Wrap(spacing: 4, runSpacing: 4, children: [
                      for (final a in photos.take(4)) ClipRRect(borderRadius: BorderRadius.circular(4), child: Image.memory(a.thumb!, width: 64, height: 64, fit: BoxFit.cover)),
                    ]),
                  ),
                if (voice != null)
                  Row(children: [
                    Icon(Icons.graphic_eq_rounded, size: 18, color: p.icon),
                    const SizedBox(width: 6),
                    Text('Voice note · ${_ms(voice.ms)}', style: type.small),
                  ]),
                if (l.text.isNotEmpty) Text(l.text, maxLines: 6, overflow: TextOverflow.ellipsis, style: type.text.copyWith(color: l.mine ? p.mineInk : p.herInk)),
                const SizedBox(height: 4),
                Text(_date(l.at), style: type.small.copyWith(fontSize: 12, color: p.pencil)),
              ]),
            ),
          ),
        ]),
      ));
    }
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: rows);
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.controller, required this.hint, this.lines = 1, this.fieldKey});
  final TextEditingController controller;
  final String hint;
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
          child: Text(label, style: type.small.copyWith(color: strong ? const Color(0xFFFFFFFF) : p.ink, fontWeight: strong ? FontWeight.w700 : null)),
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
        Center(child: Text(left == 0 ? 'Today' : '$left', key: const ValueKey('countdown-big'), style: type.script.copyWith(fontSize: 64, color: p.rust))),
        Center(child: Text(left == 0 ? cd.label : '${left == 1 ? 'day' : 'days'} to ${cd.label.toLowerCase()}', style: type.script.copyWith(fontSize: 22))),
        const SizedBox(height: 4),
        Center(child: Text(_date(cd.at), style: type.small.copyWith(color: p.pencil))),
        const SizedBox(height: 22),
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
    final open = l.text != null && (!l.mine ? true : !l.openAt.isAfter(widget.now));
    final sealed = !l.mine && l.text == null;
    final left = DateTime(l.openAt.year, l.openAt.month, l.openAt.day).difference(DateTime(widget.now.year, widget.now.month, widget.now.day)).inDays;
    final status = sealed
        ? (l.openAt.isAfter(widget.now) ? (left <= 0 ? 'opens later today' : 'opens in $left ${left == 1 ? 'day' : 'days'}') : 'opens as soon as they are online')
        : l.mine
            ? (l.released ? 'opened ${_date(l.openAt)}' : 'sealed until ${_date(l.openAt)}')
            : (l.read ? 'opened' : 'ready to open');
    return GestureDetector(
      key: ValueKey('letter-${l.id}'),
      onTap: sealed
          ? () => HapticFeedback.heavyImpact()
          : () {
              k(l);
              setState(() => reading = l.id);
            },
      onLongPress: l.mine && !l.released ? () => widget.keepsakes.tearUp(l.id) : null,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: sealed ? p.dateTape : p.her,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: !l.mine && !l.read && !sealed ? p.rust : p.edge),
          boxShadow: [BoxShadow(color: p.shadow, blurRadius: 3)],
        ),
        child: Row(children: [
          if (l.capsule)
            CapsuleSeal(sealed: !open)
          else
            Icon(sealed ? Icons.mail_lock_outlined : (open ? Icons.drafts_outlined : Icons.mail_outline_rounded), color: sealed ? p.icon : p.rust, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: type.text.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text('${l.mine ? 'from you · ' : ''}$status${l.capsule ? ' · ${capsuleSummary(l)}' : ''}', style: type.small.copyWith(fontSize: 13, color: p.pencil)),
            ]),
          ),
        ]),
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
