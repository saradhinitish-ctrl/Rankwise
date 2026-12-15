import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../margin/media_kit.dart';
import '../../margin/shared_desk.dart';
import 'desk_art.dart';
import 'doodle_pad.dart';

/// Opens a link from study music in the system browser or music app (http and https only).
Future<void> openLink(String url) async {
  final u = Uri.tryParse(url.trim());
  if (u == null || !(u.scheme == 'https' || u.scheme == 'http')) return;
  try {
    await const MethodChannel('in.rankwise/system').invokeMethod<bool>('openLink', {'url': u.toString()});
  } catch (_) {}
}

/// Opens the shared desk on [tab]: 0 rough work, 1 study music, 2 targets.
Future<void> showSharedDesk(BuildContext context, SharedDesk desk, {MediaKit? kit, int tab = 0}) => Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0x66000000),
      transitionDuration: const Duration(milliseconds: 280),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (c, a, b) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: SharedDeskSheet(desk: desk, kit: kit, tab: tab),
        ),
      ),
    ));

/// Rough work, study music and targets: three pages of one shared notebook.
class SharedDeskSheet extends StatefulWidget {
  const SharedDeskSheet({super.key, required this.desk, this.kit, this.tab = 0});
  final SharedDesk desk;
  final MediaKit? kit;
  final int tab;
  @override
  State<SharedDeskSheet> createState() => SharedDeskSheetState();
}

class SharedDeskSheetState extends State<SharedDeskSheet> {
  late int tab = widget.tab;
  static const tabs = ['Rough work', 'Study music', 'Targets'];
  static const icons = [Icons.draw_outlined, Icons.headphones_outlined, Icons.checklist_rounded];

  @override
  void initState() {
    super.initState();
    widget.desk.addListener(_changed);
  }

  @override
  void dispose() {
    widget.desk.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final t = context.deskType;
    final page = switch (tab) {
      0 => _Board(key: const ValueKey('page-board'), desk: widget.desk, kit: widget.kit),
      1 => _Music(key: const ValueKey('page-music'), desk: widget.desk),
      _ => _Targets(key: const ValueKey('page-targets'), desk: widget.desk),
    };
    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      behavior: HitTestBehavior.opaque,
      child: SafeArea(
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: CustomPaint(
                  painter: NotePainter(face: p.night ? p.strip : p.her, seed: 7717, p: p, amp: 2.2, lift: 1.3),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          for (final (i, name) in tabs.indexed)
                            Expanded(
                              child: GestureDetector(
                                key: ValueKey('desk-tab-$i'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => tab = i);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  child: Column(children: [
                                    Icon(icons[i], size: 20, color: tab == i ? p.rust : p.icon),
                                    const SizedBox(height: 2),
                                    Text(name, style: t.script.copyWith(fontSize: 18, color: tab == i ? p.rust : p.script), maxLines: 1),
                                    AnimatedContainer(
                                      duration: const Duration(milliseconds: 220),
                                      curve: Curves.easeOutBack,
                                      margin: const EdgeInsets.only(top: 3),
                                      height: 2.5,
                                      width: tab == i ? 46 : 0,
                                      decoration: BoxDecoration(color: p.rust, borderRadius: BorderRadius.circular(2)),
                                    ),
                                  ]),
                                ),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 10),
                        Flexible(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            transitionBuilder: (c, a) => FadeTransition(
                              opacity: a,
                              child: SlideTransition(position: Tween(begin: const Offset(0.03, 0), end: Offset.zero).animate(a), child: c),
                            ),
                            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topCenter, children: [...prev, ?cur]),
                            child: page,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- rough work

class _Board extends StatefulWidget {
  const _Board({super.key, required this.desk, this.kit});
  final SharedDesk desk;
  final MediaKit? kit;
  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  int ink = 0;
  double width = 2.5;
  bool clearArmed = false, sent = false;
  Timer? _disarm;

  @override
  void dispose() {
    _disarm?.cancel();
    super.dispose();
  }

  Future<void> sendCopy() async {
    final kit = widget.kit;
    final s = widget.desk.strokes;
    if (kit == null || s.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() => sent = true);
    final png = await renderDoodle(s, ruled: true);
    unawaited(kit.sendPhotos([png]).then((_) {}, onError: (_) {}));
    Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => sent = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.desk;
    final t = context.deskType;
    final strokes = d.strokes;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: DoodleCanvas(
            strokes: strokes,
            ink: ink,
            width: width,
            ruled: true,
            onStroke: (pts) => d.addStroke(pts, color: ink, width: width),
          ),
        ),
        const SizedBox(height: 8),
        DoodleTools(
          ink: ink,
          width: width,
          onInk: (i) => setState(() => ink = i),
          onWidth: (w) => setState(() => width = w),
          onUndo: strokes.any((s) => s.mine) ? d.undoStroke : null,
          clearArmed: clearArmed,
          onClear: strokes.isEmpty
              ? null
              : () {
                  if (clearArmed) {
                    HapticFeedback.mediumImpact();
                    d.clearBoard();
                    setState(() => clearArmed = false);
                    return;
                  }
                  setState(() => clearArmed = true);
                  _disarm?.cancel();
                  _disarm = Timer(const Duration(seconds: 3), () {
                    if (mounted) setState(() => clearArmed = false);
                  });
                },
        ),
        if (widget.kit != null) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              key: const ValueKey('board-send'),
              onTap: strokes.isEmpty ? null : sendCopy,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(sent ? 'sent to notes ✓' : 'send a copy to notes →', key: ValueKey(sent),
                    style: t.script.copyWith(fontSize: 19, color: strokes.isEmpty ? context.desk.pencil : context.desk.rust)),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- lists

/// A new row slides in and settles; rows already there when the page opened don't move.
class _Arrive extends StatelessWidget {
  const _Arrive({super.key, required this.fresh, required this.child});
  final bool fresh;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!fresh || (MediaQuery.maybeOf(context)?.disableAnimations ?? false)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      child: child,
      builder: (c, v, child) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, (1 - v) * -12), child: child),
      ),
    );
  }
}

/// Remembers which ids a list has shown, so only new ones animate in.
mixin _Seen<T extends StatefulWidget> on State<T> {
  final Set<String> _seen = {};
  bool _primed = false;
  bool fresh(String id) => _primed && !_seen.contains(id);
  void prime(Iterable<String> ids) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _seen.addAll(ids);
      _primed = true;
    });
  }
}

class _AddField extends StatefulWidget {
  const _AddField({super.key, required this.hint, required this.onAdd, this.second});
  final String hint;
  final String? second;
  final bool Function(String a, String b) onAdd;
  @override
  State<_AddField> createState() => _AddFieldState();
}

class _AddFieldState extends State<_AddField> {
  final a = TextEditingController(), b = TextEditingController();
  final focus = FocusNode();

  @override
  void dispose() {
    a.dispose();
    b.dispose();
    focus.dispose();
    super.dispose();
  }

  void submit() {
    if (widget.onAdd(a.text, b.text)) {
      HapticFeedback.lightImpact();
      a.clear();
      b.clear();
      focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final t = context.deskType;
    InputDecoration deco(String hint) => InputDecoration(isDense: true, border: InputBorder.none, hintText: hint, hintStyle: t.italic.copyWith(color: p.pencil, fontSize: 15));
    Widget field(TextEditingController c, String hint, String key, {FocusNode? f}) => Material(type: MaterialType.transparency, child: TextField(
          key: ValueKey(key),
          controller: c,
          focusNode: f,
          style: t.small.copyWith(fontSize: 15.5),
          cursorColor: p.rust,
          enableSuggestions: false,
          autocorrect: false,
          enableIMEPersonalizedLearning: false,
          decoration: deco(hint),
          onSubmitted: (_) => submit(),
        ));
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(border: Border.all(color: p.edge), borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            field(a, widget.hint, 'add-a', f: focus),
            if (widget.second != null) ...[Divider(height: 8, color: p.edge), field(b, widget.second!, 'add-b')],
          ]),
        ),
        GestureDetector(
          key: const ValueKey('add-go'),
          onTap: submit,
          child: Container(
            margin: const EdgeInsets.only(left: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: p.rust, shape: BoxShape.circle),
            child: const Icon(Icons.add_rounded, size: 20, color: Colors.white),
          ),
        ),
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(text, textAlign: TextAlign.center, style: context.deskType.script.copyWith(fontSize: 20, color: context.desk.pencil)),
      );
}

/// Who added it: a small dot, filled for mine, ringed for theirs. Never a name.
class _Who extends StatelessWidget {
  const _Who({required this.mine});
  final bool mine;
  @override
  Widget build(BuildContext context) => Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: mine ? context.desk.mine : null,
          border: Border.all(color: mine ? context.desk.mine : context.desk.rust, width: 1.6),
        ),
      );
}

// ---------------------------------------------------------------- study music

class _Music extends StatefulWidget {
  const _Music({super.key, required this.desk});
  final SharedDesk desk;
  @override
  State<_Music> createState() => _MusicState();
}

class _MusicState extends State<_Music> with _Seen {
  @override
  void initState() {
    super.initState();
    prime(widget.desk.tracks.map((x) => x.id));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final t = context.deskType;
    final list = widget.desk.tracks;
    WidgetsBinding.instance.addPostFrameCallback((_) => _seen.addAll(list.map((x) => x.id)));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${list.length} ${list.length == 1 ? 'track' : 'tracks'} for focus', style: t.script.copyWith(fontSize: 19)),
        const SizedBox(height: 6),
        Flexible(
          child: list.isEmpty
              ? const _Empty('nothing here yet. add the first track')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final x = list[i];
                    final link = x.v['l'] as String?;
                    return _Arrive(
                      key: ValueKey('track-${x.id}'),
                      fresh: fresh(x.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(children: [
                          SizedBox(width: 26, child: Text('${i + 1}', style: t.stampT.copyWith(color: p.pencil))),
                          Expanded(
                            child: GestureDetector(
                              onTap: link == null ? null : () => openLink(link),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(x.v['t'] as String? ?? '', style: t.small.copyWith(fontSize: 15.5), maxLines: 2, overflow: TextOverflow.ellipsis),
                                if (link != null)
                                  Text(Uri.tryParse(link)?.host ?? link, style: t.script.copyWith(fontSize: 16, color: p.rust), maxLines: 1, overflow: TextOverflow.ellipsis),
                              ]),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _Who(mine: x.mine),
                          if (link != null) _Small(key: ValueKey('play-${x.id}'), icon: Icons.play_arrow_rounded, label: 'Open', onTap: () => openLink(link)),
                          _Small(key: ValueKey('drop-${x.id}'), icon: Icons.close_rounded, label: 'Remove', onTap: () => widget.desk.remove(x.id)),
                        ]),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        _AddField(
          key: const ValueKey('add-track'),
          hint: 'Track name',
          second: 'Link (optional)',
          onAdd: (a, b) => widget.desk.addTrack(a, link: b) != null,
        ),
      ],
    );
  }
}

class _Small extends StatelessWidget {
  const _Small({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Padding(padding: const EdgeInsets.all(6), child: Icon(icon, size: 19, color: context.desk.icon)),
        ),
      );
}

// ---------------------------------------------------------------- targets

class _Targets extends StatefulWidget {
  const _Targets({super.key, required this.desk});
  final SharedDesk desk;
  @override
  State<_Targets> createState() => _TargetsState();
}

class _TargetsState extends State<_Targets> with _Seen {
  @override
  void initState() {
    super.initState();
    prime(widget.desk.targets.map((x) => x.id));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final t = context.deskType;
    final list = widget.desk.targets;
    final done = list.where((x) => x.v['d'] == true).length;
    WidgetsBinding.instance.addPostFrameCallback((_) => _seen.addAll(list.map((x) => x.id)));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(child: Text(list.isEmpty ? 'the jar is empty' : '$done of ${list.length} done', style: t.script.copyWith(fontSize: 19))),
          if (list.isNotEmpty)
            SizedBox(
              width: 90,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: list.isEmpty ? 0 : done / list.length),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (c, v, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: v, minHeight: 5, color: p.rust, backgroundColor: p.edge),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        Flexible(
          child: list.isEmpty
              ? const _Empty('drop in something to do together')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: list.length,
                  itemBuilder: (c, i) {
                    final x = list[i];
                    final isDone = x.v['d'] == true;
                    return _Arrive(
                      key: ValueKey('target-${x.id}'),
                      fresh: fresh(x.id),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(children: [
                          GestureDetector(
                            key: ValueKey('tick-${x.id}'),
                            onTap: () {
                              isDone ? HapticFeedback.selectionClick() : HapticFeedback.mediumImpact();
                              widget.desk.tick(x.id, !isDone);
                            },
                            child: _Box(done: isDone),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: _Struck(text: x.v['t'] as String? ?? '', done: isDone)),
                          _Who(mine: x.mine),
                          _Small(key: ValueKey('drop-${x.id}'), icon: Icons.close_rounded, label: 'Remove', onTap: () => widget.desk.remove(x.id)),
                        ]),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        _AddField(key: const ValueKey('add-target'), hint: 'Something to do together', onAdd: (a, _) => widget.desk.addTarget(a) != null),
      ],
    );
  }
}

/// A pencil box that fills with a tick that draws itself on.
class _Box extends StatelessWidget {
  const _Box({required this.done});
  final bool done;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: done ? 1 : 0),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (c, v, _) => Transform.scale(
        scale: 1 + 0.18 * (v * (1 - v) * 4).clamp(0.0, 1.0),
        child: CustomPaint(size: const Size(24, 24), painter: _BoxPainter(v, p.icon, p.rust)),
      ),
    );
  }
}

class _BoxPainter extends CustomPainter {
  _BoxPainter(this.v, this.line, this.tick);
  final double v;
  final Color line, tick;
  @override
  void paint(Canvas canvas, Size s) {
    final box = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(2, 3, s.width - 5, s.height - 5), const Radius.circular(4)), box);
    if (v <= 0) return;
    final path = Path()
      ..moveTo(5, 13)
      ..lineTo(10, 18)
      ..lineTo(22, 3);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * v),
      Paint()
        ..color = tick
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BoxPainter o) => o.v != v;
}

/// The text of a target; when done, a pencil line strikes through it from left to right.
class _Struck extends StatelessWidget {
  const _Struck({required this.text, required this.done});
  final String text;
  final bool done;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final t = context.deskType;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: done ? 1 : 0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubic,
      builder: (c, v, _) => Align(
        alignment: Alignment.centerLeft,
        child: CustomPaint(
          foregroundPainter: _StrikePainter(v, p.rust),
          child: Text(text, style: t.small.copyWith(fontSize: 15.5, color: Color.lerp(p.ink, p.pencil, v))),
        ),
      ),
    );
  }
}

class _StrikePainter extends CustomPainter {
  _StrikePainter(this.v, this.color);
  final double v;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    if (v <= 0) return;
    final y = s.height / 2 + 1;
    canvas.drawLine(
      Offset(0, y),
      Offset(s.width * v, y - 1.5 * v),
      Paint()
        ..color = color.withValues(alpha: 0.8)
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_StrikePainter o) => o.v != v;
}
