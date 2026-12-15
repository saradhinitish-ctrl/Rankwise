import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, Material, MaterialType;

import '../../margin/media.dart';
import '../../margin/media_kit.dart';
import '../../margin/thread.dart';
import 'desk_art.dart';

/// Gives the conversation's widgets the media kit without threading it through every constructor.
class MediaScope extends InheritedWidget {
  const MediaScope({super.key, required this.kit, required super.child});
  final MediaKit kit;
  static MediaKit? of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<MediaScope>()?.kit;
  @override
  bool updateShouldNotify(MediaScope old) => old.kit != kit;
}

String sizeLabel(int n) => n < 1024 * 1024 ? '${(n / 1024).ceil()} KB' : '${(n / 1024 / 1024).toStringAsFixed(1)} MB';
String durLabel(int ms) {
  final s = (ms / 1000).round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// The media part of a line: an album of photos, a voice note or a file. Its size is fixed by what the line carries,
/// so nothing moves when the full photo arrives (11.15).
class MediaBlock extends StatelessWidget {
  const MediaBlock({super.key, required this.line, required this.fg, this.maxWidth = 300});
  final Line line;
  final Color fg;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final kit = MediaScope.of(context);
    final a = line.att.first;
    if (kit == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([kit.store, kit.deck]),
      builder: (context, _) => switch (a.kind) {
        AttKind.photo => line.once ? _OnceTile(line: line, kit: kit, fg: fg) : Album(line: line, kit: kit, width: maxWidth),
        AttKind.voice => VoiceBubble(line: line, kit: kit, fg: fg),
        AttKind.file => _FileTile(att: a, kit: kit, fg: fg),
      },
    );
  }
}

/// One photo, or a grid of 2 to 4 with "+N" beyond 4.
class Album extends StatelessWidget {
  const Album({super.key, required this.line, required this.kit, required this.width});
  final Line line;
  final MediaKit kit;
  final double width;

  @override
  Widget build(BuildContext context) {
    final ps = line.att;
    if (ps.length == 1) {
      final a = ps.first;
      final h = (width / a.aspect).clamp(80.0, 420.0);
      return SizedBox(width: width, height: h, child: PhotoTile(att: a, line: line, kit: kit, index: 0));
    }
    const gap = 3.0;
    final shown = ps.take(4).toList();
    final cell = (width - gap) / 2;
    final rows = shown.length <= 2 ? 1 : 2;
    return SizedBox(
      width: width,
      height: rows * cell + (rows - 1) * gap,
      child: Wrap(spacing: gap, runSpacing: gap, children: [
        for (var i = 0; i < shown.length; i++)
          SizedBox(
            width: shown.length == 3 && i == 2 ? width : cell,
            height: cell,
            child: Stack(fit: StackFit.expand, children: [
              PhotoTile(att: shown[i], line: line, kit: kit, index: i),
              if (i == 3 && ps.length > 4)
                IgnorePointer(
                  child: ColoredBox(
                    color: const Color(0x99201812),
                    child: Center(child: Text('+${ps.length - 4}', style: context.deskType.name.copyWith(color: const Color(0xFFFFF8EC), fontSize: 26))),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}

/// A photo cell: the full image once it is here, the thumbnail before that, paper before that; a ring while it moves.
class PhotoTile extends StatefulWidget {
  const PhotoTile({super.key, required this.att, required this.line, required this.kit, required this.index});
  final Att att;
  final Line line;
  final MediaKit kit;
  final int index;
  @override
  State<PhotoTile> createState() => _PhotoTileState();
}

class _PhotoTileState extends State<PhotoTile> {
  Uint8List? full;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PhotoTile old) {
    super.didUpdateWidget(old);
    if (old.att.blob != widget.att.blob) _load();
  }

  Future<void> _load() async {
    if (widget.att.blob.isEmpty) return;
    try {
      final b = await widget.kit.store.bytes(widget.att);
      if (mounted && b != null) setState(() => full = b);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final a = widget.att;
    final prog = a.blob.isEmpty ? 0.0 : widget.kit.store.progress[a.blob];
    final img = full ?? a.thumb;
    return GestureDetector(
      key: ValueKey('photo-${widget.line.id}-${widget.index}'),
      onTap: full == null ? null : () => openViewer(context, widget.kit, widget.line, widget.index),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: Stack(fit: StackFit.expand, children: [
          ColoredBox(color: p.pencil.withValues(alpha: 0.12)),
          if (img != null)
            Image.memory(img, key: ValueKey(full == null ? 'thumb' : 'full'), fit: BoxFit.cover, gaplessPlayback: true, filterQuality: FilterQuality.medium),
          if (prog != null || a.blob.isEmpty)
            Center(child: SizedBox.square(dimension: 34, child: CustomPaint(key: const ValueKey('photo-progress'), painter: _Ring(prog ?? 0, p.rust)))),
        ]),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring(this.v, this.c);
  final double v;
  final Color c;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawCircle(s.center(Offset.zero), s.width / 2, Paint()..color = const Color(0xAAFFF8EC));
    canvas.drawArc(r.deflate(4), -math.pi / 2, 2 * math.pi * v.clamp(0.02, 1), false, Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_Ring o) => o.v != v;
}

/// View once (11.15): a blurred card until opened; then gone here, "Opened" for the sender.
class _OnceTile extends StatelessWidget {
  const _OnceTile({required this.line, required this.kit, required this.fg});
  final Line line;
  final MediaKit kit;
  final Color fg;
  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final a = line.att.first;
    final label = line.mine ? (line.opened ? 'Photo · opened' : 'Photo · view once') : (line.opened ? 'Photo · opened' : 'Photo · view once · tap to open');
    return GestureDetector(
      key: ValueKey('once-${line.id}'),
      onTap: line.mine || line.opened ? null : () => openViewer(context, kit, line, 0, once: true),
      child: SizedBox(
        width: 220,
        height: 120,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Stack(fit: StackFit.expand, children: [
            if (a.thumb != null && !line.opened)
              ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14), child: Image.memory(a.thumb!, fit: BoxFit.cover))
            else
              ColoredBox(color: context.desk.pencil.withValues(alpha: 0.15)),
            Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(line.opened ? Icons.check_circle_outline_rounded : Icons.filter_1_rounded, size: 20, color: fg),
              const SizedBox(width: 6),
              Flexible(child: Text(label, style: t.small.copyWith(color: fg))),
            ])),
          ]),
        ),
      ),
    );
  }
}

class _FileTile extends StatelessWidget {
  const _FileTile({required this.att, required this.kit, required this.fg});
  final Att att;
  final MediaKit kit;
  final Color fg;
  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final prog = kit.store.progress[att.blob];
    return GestureDetector(
      key: ValueKey('file-${att.blob}'),
      onTap: () async {
        final b = await kit.store.bytes(att);
        if (b != null && context.mounted) await exportWithWarning(context, kit, att.name ?? 'file', b);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.description_outlined, size: 30, color: fg),
          const SizedBox(width: 8),
          Flexible(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(att.name ?? 'File', style: t.text.copyWith(color: fg), maxLines: 2, overflow: TextOverflow.ellipsis),
              Text(prog == null ? sizeLabel(att.size) : '${sizeLabel(att.size)} · ${(prog * 100).round()}%', style: t.small.copyWith(color: fg.withValues(alpha: 0.75))),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Voice note: play, 60-bar waveform (tap or drag to scrub), duration, speed, and the played mark (11.16).
class VoiceBubble extends StatelessWidget {
  const VoiceBubble({super.key, required this.line, required this.kit, required this.fg});
  final Line line;
  final MediaKit kit;
  final Color fg;
  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final a = line.att.first;
    final deck = kit.deck;
    final on = deck.current == line.id;
    final frac = on && a.ms > 0 ? deck.positionMs / a.ms : 0.0;
    void scrubAt(Offset local, double w) {
      HapticFeedback.selectionClick();
      deck.scrub(line, local.dx / w);
    }

    return SizedBox(
      width: 260,
      child: Row(children: [
        GestureDetector(
          key: ValueKey('voice-play-${line.id}'),
          onTap: () => deck.toggle(line),
          child: Semantics(
            button: true,
            label: on && deck.playing ? 'Pause' : 'Play',
            child: SizedBox.square(dimension: 36, child: Icon(on && deck.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 30, color: fg)),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => GestureDetector(
              key: ValueKey('voice-wave-${line.id}'),
              onTapDown: (d) => scrubAt(d.localPosition, c.maxWidth),
              onHorizontalDragUpdate: (d) => scrubAt(d.localPosition, c.maxWidth),
              child: SizedBox(height: 30, child: CustomPaint(size: Size(c.maxWidth, 30), painter: Waveform(a.wave, frac, fg.withValues(alpha: 0.35), fg))),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          Text(durLabel(on ? deck.positionMs : a.ms), style: t.small.copyWith(color: fg, fontSize: 12.5)),
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (on)
              GestureDetector(
                key: ValueKey('voice-speed-${line.id}'),
                onTap: deck.cycleSpeed,
                child: Text('${deck.speed == 1 ? '1' : deck.speed}×', style: t.small.copyWith(color: fg, fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(width: 4),
            // Mine: the mic turns blue once the other person has played it. Theirs: shows I played it.
            Icon(Icons.mic_rounded, key: ValueKey('voice-mic-${line.id}'), size: 14, color: line.played ? const Color(0xFF4F86C6) : fg.withValues(alpha: 0.6)),
          ]),
        ]),
      ]),
    );
  }
}

class Waveform extends CustomPainter {
  Waveform(this.bars, this.done, this.rest, this.ink);
  final List<int> bars;
  final double done;
  final Color rest, ink;
  @override
  void paint(Canvas canvas, Size s) {
    if (bars.isEmpty) return;
    final w = s.width / bars.length;
    for (var i = 0; i < bars.length; i++) {
      final h = math.max(2.0, bars[i] / 100 * s.height);
      final x = i * w + w / 2;
      canvas.drawLine(Offset(x, (s.height - h) / 2), Offset(x, (s.height + h) / 2), Paint()
        ..color = (i + 0.5) / bars.length <= done ? ink : rest
        ..strokeWidth = math.max(1.5, w * 0.55)
        ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(Waveform o) => o.done != done || o.bars != bars || o.ink != ink;
}

// ---------------------------------------------------------------- viewer

/// Opens the photo viewer from a bubble: zoom (pinch, double click 2×), ←/→ through every photo, Esc or swipe
/// down to close. View once: shown once, never exportable, gone on close.
Future<void> openViewer(BuildContext context, MediaKit kit, Line line, int index, {bool once = false}) async {
  final items = once
      ? [(line: line, att: line.att[index])]
      : [for (final l in kit.thread.lines) if (!l.gone && !l.once && !l.staged) for (final a in l.att) if (a.kind == AttKind.photo) (line: l, att: a)];
  final start = items.indexWhere((x) => x.line.id == line.id && x.att == line.att[index]);
  await Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: const Color(0xF0151210),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (c, a, b) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: Viewer(kit: kit, items: items, start: math.max(0, start), once: once)),
    ),
  ));
  if (once) await kit.viewedOnce(line);
}

class Viewer extends StatefulWidget {
  const Viewer({super.key, required this.kit, required this.items, required this.start, this.once = false});
  final MediaKit kit;
  final List<({Line line, Att att})> items;
  final int start;
  final bool once;
  @override
  State<Viewer> createState() => ViewerState();
}

class ViewerState extends State<Viewer> {
  late int i = widget.start;
  final zoom = TransformationController();
  Uint8List? bytes;
  String? note;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final b = await widget.kit.store.bytes(widget.items[i].att);
    if (mounted) setState(() => bytes = b);
  }

  void go(int d) {
    final n = i + d;
    if (n < 0 || n >= widget.items.length) return;
    setState(() {
      i = n;
      bytes = null;
      zoom.value = Matrix4.identity();
    });
    _load();
  }

  void _doubleTap(TapDownDetails d) {
    if (zoom.value.getMaxScaleOnAxis() > 1.01) {
      zoom.value = Matrix4.identity();
    } else {
      final p = d.localPosition;
      zoom.value = Matrix4.identity()
        ..translateByDouble(-p.dx, -p.dy, 0, 1)
        ..scaleByDouble(2, 2, 1, 1);
    }
  }

  TapDownDetails? _dt;

  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    const ink = Color(0xFFF6EEDF);
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.arrowLeft): _Go(-1),
        SingleActivator(LogicalKeyboardKey.arrowRight): _Go(1),
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: {
          _Go: CallbackAction<_Go>(onInvoke: (g) => go(g.d)),
          DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) => Navigator.of(context).maybePop()),
        },
        child: Focus(
          autofocus: true,
          child: GestureDetector(
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) > 600) Navigator.of(context).maybePop();
            },
            child: Stack(children: [
              Positioned.fill(
                child: GestureDetector(
                  onDoubleTapDown: (d) => _dt = d,
                  onDoubleTap: () => _dt == null ? null : _doubleTap(_dt!),
                  child: InteractiveViewer(
                    transformationController: zoom,
                    minScale: 1,
                    maxScale: 6,
                    child: Center(
                      child: bytes == null
                          ? const SizedBox.shrink()
                          : Image.memory(bytes!, key: const ValueKey('viewer-image'), fit: BoxFit.contain, filterQuality: FilterQuality.high),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 18,
                left: 18,
                right: 18,
                child: Row(children: [
                  _ViewerTap(key: const ValueKey('viewer-close'), icon: Icons.close_rounded, label: 'Close', onTap: () => Navigator.of(context).maybePop()),
                  const Spacer(),
                  if (widget.once) Text('View once', style: t.script.copyWith(color: ink)),
                  if (!widget.once && widget.kit.export != null && bytes != null)
                    GestureDetector(
                      key: const ValueKey('viewer-export'),
                      onTap: () async {
                        final ok = await exportWithWarning(context, widget.kit, 'photo-${i + 1}.jpg', bytes!);
                        if (mounted && ok) setState(() => note = 'Saved.');
                      },
                      child: Text('Export…', style: t.script.copyWith(color: ink)),
                    ),
                ]),
              ),
              if (widget.items.length > 1)
                Positioned(
                  bottom: 20,
                  left: 0,
                  right: 0,
                  child: Center(child: Text('${i + 1} of ${widget.items.length}${note == null ? '' : ' · $note'}', style: t.small.copyWith(color: ink))),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Go extends Intent {
  const _Go(this.d);
  final int d;
}

class _ViewerTap extends StatelessWidget {
  const _ViewerTap({super.key, required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(onTap: onTap, child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, size: 26, color: const Color(0xFFF6EEDF)))),
      );
}

/// "Export…" (11.15, leak row 28): the only way a photo or file leaves the protected storage, after a one-line warning.
Future<bool> exportWithWarning(BuildContext context, MediaKit kit, String name, Uint8List bytes) async {
  final save = kit.export;
  if (save == null) return false;
  final go = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cancel',
    barrierColor: const Color(0x66000000),
    pageBuilder: (c, a, b) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: PaperSlip(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('The saved copy is a normal file, outside this protected space.', style: c.deskType.text),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                GestureDetector(key: const ValueKey('export-cancel'), onTap: () => Navigator.of(c).pop(false), child: Text('Cancel', style: c.deskType.script)),
                const SizedBox(width: 22),
                GestureDetector(key: const ValueKey('export-go'), onTap: () => Navigator.of(c).pop(true), child: Text('Save a copy', style: c.deskType.script.copyWith(color: c.desk.rust))),
              ]),
            ]),
          ),
        ),
      ),
    ),
  );
  if (go != true) return false;
  return save(name, bytes);
}

// ---------------------------------------------------------------- before sending

/// The preview sheet (11.15): up to 10 items, remove any, a caption, HD, view once.
class AttachSheet extends StatefulWidget {
  const AttachSheet({super.key, required this.kit, required this.items});
  final MediaKit kit;
  final List<Picked> items;
  @override
  State<AttachSheet> createState() => AttachSheetState();
}

class AttachSheetState extends State<AttachSheet> {
  late final items = widget.items.take(MediaKit.maxPerSend).toList();
  final caption = TextEditingController();
  bool hd = false, once = false;

  Future<void> send() async {
    final photos = [for (final x in items) if (x.isPhoto) x.bytes];
    final files = [for (final x in items) if (!x.isPhoto) x];
    Navigator.of(context).pop();
    if (photos.isNotEmpty) await widget.kit.sendPhotos(photos, caption: caption.text.trim(), hd: hd, once: once && photos.length == 1);
    for (final f in files) {
      await widget.kit.sendFile(f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk, t = context.deskType;
    final onlyOnePhoto = items.length == 1 && items.single.isPhoto;
    Widget toggle(String key, String label, bool v, ValueChanged<bool> f) => GestureDetector(
          key: ValueKey(key),
          onTap: () => setState(() => f(!v)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(v ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 20, color: p.icon),
            const SizedBox(width: 4),
            Text(label, style: t.small),
          ]),
        );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: PaperSlip(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                height: 92,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (var i = 0; i < items.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Stack(children: [
                        SizedBox.square(
                          dimension: 84,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: items[i].isPhoto
                                ? Image.memory(items[i].bytes, fit: BoxFit.cover, cacheWidth: 168)
                                : ColoredBox(color: p.pencil.withValues(alpha: 0.12), child: Center(child: Text(items[i].name, style: t.small.copyWith(fontSize: 11), maxLines: 3, textAlign: TextAlign.center))),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          child: GestureDetector(
                            key: ValueKey('attach-remove-$i'),
                            onTap: () => setState(() {
                              items.removeAt(i);
                              if (items.isEmpty) Navigator.of(context).pop();
                            }),
                            child: Icon(Icons.cancel_rounded, size: 20, color: p.rust),
                          ),
                        ),
                      ]),
                    ),
                ]),
              ),
              Material(
                type: MaterialType.transparency,
                child: TextField(
                  key: const ValueKey('attach-caption'),
                  controller: caption,
                  style: t.text,
                  decoration: InputDecoration(border: InputBorder.none, hintText: 'Add a caption', hintStyle: t.italic.copyWith(color: p.pencil)),
                ),
              ),
              Wrap(spacing: 18, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                toggle('attach-hd', 'HD', hd, (v) => hd = v),
                if (onlyOnePhoto) toggle('attach-once', 'View once', once, (v) => once = v),
              ]),
              if (once && onlyOnePhoto)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Opens once, then it is gone. A screenshot can still be taken.', style: t.small.copyWith(fontSize: 12.5, color: p.pencil)),
                ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: RubberStamp(key: const ValueKey('attach-send'), icon: Icons.arrow_upward_rounded, inked: true, onPressed: send, semanticLabel: 'Send'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

Future<void> showAttach(BuildContext context, MediaKit kit, List<Picked> items) async {
  if (items.isEmpty) return;
  await Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: true,
    barrierColor: const Color(0x66000000),
    pageBuilder: (c, a, b) => FadeTransition(opacity: a, child: AttachSheet(kit: kit, items: items)),
  ));
}

// ---------------------------------------------------------------- recording

/// Replaces the composer while recording (11.16): live waveform, timer, pause and resume, cancel (Esc), stop to
/// review (play the draft, delete or send). Stops by itself at 15 minutes.
class RecorderBar extends StatefulWidget {
  const RecorderBar({super.key, required this.kit, required this.onClose, this.clock, this.held = false, this.drag = Offset.zero});
  final MediaKit kit;
  final VoidCallback onClose;
  final DateTime Function()? clock;

  /// Recording while the mic is held down (5.8): slide left to cancel, slide up to lock, let go to send.
  final bool held;

  /// How far the held finger has moved from where it pressed.
  final Offset drag;

  /// How far to slide before letting go cancels or locks.
  static const cancelAt = 110.0, lockAt = 70.0;
  @override
  State<RecorderBar> createState() => RecorderBarState();
}

class RecorderBarState extends State<RecorderBar> {
  final levels = <double>[];
  StreamSubscription<double>? _sub;
  Timer? _tick;
  Duration took = Duration.zero;
  DateTime? _since;
  bool paused = false, reviewing = false, playing = false;
  Uint8List? draft;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  late final Future<void> _started;

  @override
  void initState() {
    super.initState();
    _started = _begin();
  }

  /// Let go of a held mic: a very short press is a slip and is dropped, anything longer is sent at once.
  Future<void> stopAndSend() async {
    await _started;
    if (!mounted || _since == null) return;
    if (elapsed < const Duration(milliseconds: 700)) {
      await cancel();
      return;
    }
    await stop();
    if (mounted) await send();
  }

  Future<void> _begin() async {
    final r = widget.kit.recorder!;
    if (!await r.permitted()) {
      widget.onClose();
      return;
    }
    await r.start();
    _since = _now();
    _sub = r.levels.listen((d) => setState(() => levels.add(d)));
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!paused && _since != null) {
        setState(() {});
        if (elapsed >= MediaKit.maxVoice) stop();
      }
    });
  }

  Duration get elapsed => took + (paused || _since == null || reviewing ? Duration.zero : _now().difference(_since!));

  Future<void> pauseResume() async {
    final r = widget.kit.recorder!;
    if (paused) {
      await r.resume();
      _since = _now();
    } else {
      took = elapsed;
      await r.pause();
    }
    setState(() => paused = !paused);
  }

  Future<void> stop() async {
    took = elapsed;
    _tick?.cancel();
    await _sub?.cancel();
    final b = await widget.kit.recorder!.stop();
    if (!mounted) return;
    setState(() {
      draft = b;
      reviewing = true;
    });
  }

  Future<void> cancel() async {
    _tick?.cancel();
    await _sub?.cancel();
    if (!reviewing) await widget.kit.recorder!.cancel();
    await widget.kit.deck.player.stop();
    widget.onClose();
  }

  Future<void> send() async {
    final d = draft;
    await widget.kit.deck.player.stop();
    widget.onClose();
    if (d != null) await widget.kit.sendVoice(d, took, levels);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk, t = context.deskType;
    final bars = waveOf(levels.isEmpty ? const [-60.0] : levels.sublist(math.max(0, levels.length - 60)));
    Widget tap(String key, IconData icon, String label, VoidCallback onTap, {Color? color}) => Semantics(
          button: true,
          label: label,
          child: GestureDetector(key: ValueKey(key), onTap: onTap, child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, size: 24, color: color ?? p.icon))),
        );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): cancel},
      child: Focus(
        autofocus: true,
        child: PaperSlip(
          key: const ValueKey('recorder'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            child: Row(children: [
              tap('rec-cancel', Icons.delete_outline_rounded, reviewing ? 'Delete' : 'Cancel', cancel, color: p.rust),
              if (!reviewing) ...[
                Container(width: 9, height: 9, decoration: BoxDecoration(shape: BoxShape.circle, color: paused ? p.pencil : p.rust)),
                const SizedBox(width: 8),
              ],
              Text(durLabel(elapsed.inMilliseconds), key: const ValueKey('rec-time'), style: t.small),
              const SizedBox(width: 10),
              Expanded(
                child: Opacity(
                  opacity: widget.held ? (1 - (-widget.drag.dx / RecorderBar.cancelAt).clamp(0.0, 0.7)) : 1,
                  child: SizedBox(height: 28, child: CustomPaint(painter: Waveform(bars, reviewing ? 1 : 0, p.pencil.withValues(alpha: 0.5), p.ink))),
                ),
              ),
              if (widget.held && !reviewing) ...[
                _SlideHint(drag: widget.drag, color: p.pencil, style: t.small),
              ] else if (!reviewing) ...[
                tap('rec-pause', paused ? Icons.mic_rounded : Icons.pause_rounded, paused ? 'Resume' : 'Pause', pauseResume),
                tap('rec-stop', Icons.stop_rounded, 'Stop', stop),
              ] else ...[
                tap('rec-play', playing ? Icons.pause_rounded : Icons.play_arrow_rounded, 'Play draft', () async {
                  if (draft == null) return;
                  if (playing) {
                    await widget.kit.deck.player.pause();
                  } else {
                    await widget.kit.deck.player.play(draft!);
                  }
                  setState(() => playing = !playing);
                }),
                RubberStamp(key: const ValueKey('rec-send'), icon: Icons.arrow_upward_rounded, inked: true, onPressed: send, semanticLabel: 'Send'),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// "‹ Slide to cancel" with a padlock above: both follow the held finger, the bin lid lifts as it nears the edge.
class _SlideHint extends StatelessWidget {
  const _SlideHint({required this.drag, required this.color, required this.style});
  final Offset drag;
  final Color color;
  final TextStyle style;
  @override
  Widget build(BuildContext context) {
    final left = (-drag.dx).clamp(0.0, RecorderBar.cancelAt);
    final up = (-drag.dy).clamp(0.0, RecorderBar.lockAt);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Transform.translate(
        offset: Offset(-left * 0.6, 0),
        child: Opacity(
          opacity: 1 - left / RecorderBar.cancelAt * 0.6,
          child: Text('‹ Slide to cancel', key: const ValueKey('rec-slide'), style: style.copyWith(color: color)),
        ),
      ),
      const SizedBox(width: 10),
      Transform.translate(
        offset: Offset(0, -up * 0.5),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(up >= RecorderBar.lockAt * 0.9 ? Icons.lock_rounded : Icons.lock_open_rounded, size: 18, color: color),
          Icon(Icons.keyboard_arrow_up_rounded, size: 14, color: color.withValues(alpha: 0.5 + 0.5 * up / RecorderBar.lockAt)),
        ]),
      ),
      const SizedBox(width: 8),
    ]);
  }
}

/// Drag and drop into the conversation on the Mac (11.15). Nothing can be dragged out (leak row 28): no media widget
/// is a drag source.
class DropIn extends StatefulWidget {
  const DropIn({super.key, required this.kit, required this.child});
  final MediaKit kit;
  final Widget child;
  @override
  State<DropIn> createState() => _DropInState();
}

class _DropInState extends State<DropIn> {
  bool over = false;
  @override
  Widget build(BuildContext context) {
    if (!Platform.isMacOS) return widget.child;
    return DropTarget(
      onDragEntered: (_) => setState(() => over = true),
      onDragExited: (_) => setState(() => over = false),
      onDragDone: (d) async {
        setState(() => over = false);
        final items = <Picked>[];
        for (final f in d.files.take(MediaKit.maxPerSend)) {
          items.add(Picked(f.name, await f.readAsBytes(), mime: f.mimeType));
        }
        if (context.mounted) await showAttach(context, widget.kit, items);
      },
      child: Stack(children: [
        widget.child,
        if (over) Positioned.fill(child: IgnorePointer(child: ColoredBox(color: context.desk.rust.withValues(alpha: 0.08)))),
      ]),
    );
  }
}
