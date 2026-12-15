import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;

import '../../margin/keepsakes.dart';
import '../../margin/media.dart';
import '../../margin/media_kit.dart';
import '../../margin/thread.dart' show Line, LineState;
import 'desk_art.dart';
import 'media_view.dart';

/// Time capsule (Kira, 15 Dec): photos and voice notes sealed in with an "Open when" note, opening together on the
/// day. Built from the notes' palette (context.desk / context.deskType) so it follows every look.

/// What is going into the capsule while it is being written. Each item is encrypted and uploaded as it is added.
class CapsuleDraft extends ChangeNotifier {
  final List<Att> items = [];
  bool busy = false;
  static const max = 20;

  void add(Att a) {
    if (items.length >= max) return;
    items.add(a);
    notifyListeners();
  }

  void remove(Att a) {
    items.remove(a);
    notifyListeners();
  }

  void clear() {
    items.clear();
    notifyListeners();
  }

  void setBusy(bool v) {
    busy = v;
    notifyListeners();
  }
}

/// The tray under the note while writing: add photos, record a voice, and the little stack of what's sealed in.
class CapsuleTray extends StatefulWidget {
  const CapsuleTray({super.key, required this.draft});
  final CapsuleDraft draft;
  @override
  State<CapsuleTray> createState() => _CapsuleTrayState();
}

class _CapsuleTrayState extends State<CapsuleTray> with SingleTickerProviderStateMixin {
  late final AnimationController _rec = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  StreamSubscription<double>? _levels;
  final List<double> _db = [];
  DateTime? _since;
  Timer? _tick;

  CapsuleDraft get d => widget.draft;

  @override
  void initState() {
    super.initState();
    d.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    d.removeListener(_changed);
    _levels?.cancel();
    _tick?.cancel();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _photos(MediaKit kit) async {
    final pick = kit.pick;
    if (pick == null) return;
    final files = await pick();
    d.setBusy(true);
    try {
      for (final f in files.where((f) => f.isPhoto)) {
        final thumb = await Photos.thumbnail(f.bytes);
        final p = await Photos.prepare(f.bytes);
        d.add(await kit.store.add(AttKind.photo, p.bytes, w: p.w, h: p.h, thumb: thumb));
        unawaited(HapticFeedback.selectionClick());
      }
    } catch (_) {
      // An unreadable file is skipped; the rest stay.
    } finally {
      d.setBusy(false);
    }
  }

  Future<void> _record(MediaKit kit) async {
    final r = kit.recorder;
    if (r == null) return;
    if (_since != null) {
      final took = DateTime.now().difference(_since!);
      _since = null;
      _tick?.cancel();
      await _levels?.cancel();
      _rec.stop();
      final bytes = await r.stop();
      setState(() {});
      if (bytes == null || took < const Duration(milliseconds: 700)) return;
      d.setBusy(true);
      try {
        d.add(await kit.store.add(AttKind.voice, bytes, ms: took.inMilliseconds, wave: waveOf(_db), mime: 'audio/mp4'));
        unawaited(HapticFeedback.mediumImpact());
      } finally {
        d.setBusy(false);
      }
      return;
    }
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!await r.permitted()) return;
    _db.clear();
    await r.start();
    _levels = r.levels.listen(_db.add);
    _since = DateTime.now();
    if (!still) unawaited(_rec.repeat(reverse: true));
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_since != null && DateTime.now().difference(_since!) >= MediaKit.maxVoice) unawaited(_record(kit));
      setState(() {});
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final kit = MediaScope.of(context);
    if (kit == null) return const SizedBox.shrink();
    final p = context.desk;
    final type = context.deskType;
    final recording = _since != null;
    final secs = recording ? DateTime.now().difference(_since!).inSeconds : 0;
    Widget chip({required Key key, required IconData icon, required String label, VoidCallback? onTap, bool hot = false}) => GestureDetector(
          key: key,
          onTap: onTap,
          child: AnimatedBuilder(
            animation: _rec,
            builder: (context, child) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: hot ? Color.lerp(p.her, p.rust, 0.18 + 0.22 * _rec.value) : p.her,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: hot ? p.rust : p.edge),
              ),
              child: child,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 17, color: hot ? p.rust : p.icon),
              const SizedBox(width: 6),
              Text(label, style: type.small.copyWith(color: p.ink)),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Seal in photos and voices too (optional)', style: type.italic.copyWith(color: p.pencil, fontSize: 15)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (kit.pick != null)
          chip(key: const ValueKey('capsule-photos'), icon: Icons.photo_outlined, label: 'Photos', onTap: d.busy || recording ? null : () => unawaited(_photos(kit))),
        if (kit.recorder != null)
          chip(
            key: const ValueKey('capsule-voice'),
            icon: recording ? Icons.stop_rounded : Icons.mic_none_rounded,
            label: recording ? 'Done · ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}' : 'Record a voice',
            hot: recording,
            onTap: d.busy ? null : () => unawaited(_record(kit)),
          ),
        if (d.busy) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Sealing in…', style: type.small.copyWith(color: p.pencil))),
      ]),
      if (d.items.isNotEmpty) ...[
        const SizedBox(height: 10),
        SizedBox(
          height: 74,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final (i, a) in d.items.indexed) _TrayItem(key: ValueKey('capsule-item-${a.blob}'), att: a, index: i, onRemove: () => d.remove(a)),
          ]),
        ),
      ],
    ]);
  }
}

/// One thing in the tray: a photo's thumbnail or a voice's length, with a small × to take it out. Lands with a
/// little drop, like a keepsake placed in a box.
class _TrayItem extends StatelessWidget {
  const _TrayItem({super.key, required this.att, required this.index, required this.onRemove});
  final Att att;
  final int index;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final tilt = ((index * 37) % 7 - 3) * 0.02;
    final body = att.kind == AttKind.photo && att.thumb != null
        ? ClipRRect(borderRadius: BorderRadius.circular(5), child: Image.memory(att.thumb!, width: 64, height: 64, fit: BoxFit.cover, gaplessPlayback: true))
        : Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: p.her, borderRadius: BorderRadius.circular(5), border: Border.all(color: p.edge)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.graphic_eq_rounded, color: p.rust, size: 22),
              Text(_len(att.ms), style: type.small.copyWith(fontSize: 12, color: p.pencil)),
            ]),
          );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0, 1),
        child: Transform.translate(offset: Offset(0, -16 * (1 - v)), child: Transform.rotate(angle: tilt * v, child: child)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(right: 10, top: 6),
        child: Stack(clipBehavior: Clip.none, children: [
          DecoratedBox(decoration: BoxDecoration(boxShadow: [BoxShadow(color: p.shadow, blurRadius: 4, offset: const Offset(0, 2))]), child: body),
          Positioned(
            top: -6,
            right: -6,
            child: GestureDetector(
              onTap: onRemove,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(color: p.strip, shape: BoxShape.circle, border: Border.all(color: p.edge)),
                child: Icon(Icons.close_rounded, size: 13, color: p.icon),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

String _len(int ms) {
  final s = (ms / 1000).round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// How a capsule reads on its envelope: "3 photos · 1 voice".
String capsuleSummary(Letter l) {
  if (l.att.isEmpty) return '${l.blobs.length} sealed in';
  final photos = l.att.where((a) => a.kind == AttKind.photo).length, voices = l.att.where((a) => a.kind == AttKind.voice).length;
  return [
    if (photos > 0) '$photos ${photos == 1 ? 'photo' : 'photos'}',
    if (voices > 0) '$voices ${voices == 1 ? 'voice' : 'voices'}',
  ].join(' · ');
}

/// An opened capsule's keepsakes: the photos as one album, then each voice, appearing one after another.
class CapsuleContents extends StatelessWidget {
  const CapsuleContents({super.key, required this.letter});
  final Letter letter;
  @override
  Widget build(BuildContext context) {
    final kit = MediaScope.of(context);
    if (kit == null || letter.att.isEmpty) return const SizedBox.shrink();
    final p = context.desk;
    final photos = [for (final a in letter.att) if (a.kind == AttKind.photo) a];
    final voices = [for (final a in letter.att) if (a.kind == AttKind.voice) a];
    Line line(String suffix, List<Att> att) =>
        Line(id: '${letter.id}-$suffix', mine: letter.mine, at: letter.openAt, text: '', state: LineState.read, att: att);
    final parts = <Widget>[
      if (photos.isNotEmpty) LayoutBuilder(builder: (context, box) => Album(line: line('p', photos), kit: kit, width: math.min(box.maxWidth, 420))),
      for (final (i, v) in voices.indexed) VoiceBubble(line: line('v$i', [v]), kit: kit, fg: p.ink),
    ];
    return ListenableBuilder(
      listenable: Listenable.merge([kit.store, kit.deck]),
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, w) in parts.indexed) _Unfold(delay: Duration(milliseconds: 260 + 140 * i), child: Padding(padding: const EdgeInsets.only(top: 14), child: w)),
      ]),
    );
  }
}

/// Each keepsake rises into place a beat after the one before, once.
class _Unfold extends StatefulWidget {
  const _Unfold({required this.delay, required this.child});
  final Duration delay;
  final Widget child;
  @override
  State<_Unfold> createState() => _UnfoldState();
}

class _UnfoldState extends State<_Unfold> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 560));
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(widget.delay, () {
      if (mounted) unawaited(_c.forward());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _c.value = 1;
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final v = Curves.easeOutCubic.transform(_c.value);
          return Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: Transform.scale(scale: 0.97 + 0.03 * v, child: child)));
        },
        child: widget.child,
      );
}

/// The seal on a capsule's envelope: a wax disc with a heart that breathes faintly while it waits, and cracks open
/// (a springy turn and fade to an open lock) the moment the day comes. An already-open capsule just shows open.
class CapsuleSeal extends StatefulWidget {
  const CapsuleSeal({super.key, required this.sealed, this.size = 30});
  final bool sealed;
  final double size;
  @override
  State<CapsuleSeal> createState() => _CapsuleSealState();
}

class _CapsuleSealState extends State<CapsuleSeal> with TickerProviderStateMixin {
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: widget.sealed ? 0 : 1);
  late final AnimationController _breathe = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));

  bool get _still => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBreath();
  }

  void _syncBreath() {
    if (widget.sealed && !_still) {
      if (!_breathe.isAnimating) unawaited(_breathe.repeat(reverse: true));
    } else {
      _breathe.stop();
    }
  }

  @override
  void didUpdateWidget(CapsuleSeal old) {
    super.didUpdateWidget(old);
    if (old.sealed && !widget.sealed) {
      if (_still) {
        _open.value = 1;
      } else {
        unawaited(_open.forward(from: 0));
        unawaited(HapticFeedback.mediumImpact());
      }
    } else if (!old.sealed && widget.sealed) {
      _open.value = 0;
    }
    _syncBreath();
  }

  @override
  void dispose() {
    _open.dispose();
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final size = widget.size;
    return AnimatedBuilder(
      animation: Listenable.merge([_open, _breathe]),
      builder: (context, _) {
        final v = Curves.elasticOut.transform(_open.value);
        final b = Curves.easeInOut.transform(_breathe.value);
        final opened = _open.value > 0.35;
        return Transform.rotate(
          angle: -0.5 * v,
          child: Transform.scale(
            scale: 1 + 0.04 * b * (1 - _open.value),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.lerp(p.rust, p.her, 0.7 * _open.value),
                border: Border.all(color: p.rust, width: 1.5),
                boxShadow: [BoxShadow(color: p.rust.withValues(alpha: (0.2 + 0.25 * b) * (1 - _open.value)), blurRadius: 5 + 6 * b)],
              ),
              child: Icon(opened ? Icons.lock_open_rounded : Icons.favorite_rounded, size: size * 0.5, color: opened ? p.rust : _on(p.rust)),
            ),
          ),
        );
      },
    );
  }
}

/// Readable text over [c].
Color _on(Color c) => c.computeLuminance() > 0.45 ? const Color(0xFF1B1410) : const Color(0xFFFBF3EA);
