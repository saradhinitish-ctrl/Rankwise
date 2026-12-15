import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../margin/media_kit.dart';
import '../../margin/shared_desk.dart';
import 'desk_art.dart';

/// Pen colours for doodles and the rough-work board: graphite, rust, ink blue, green and a highlighter.
const doodleInks = [Color(0xFF2A241E), Color(0xFFA9452C), Color(0xFF2F5D9E), Color(0xFF3F7A4A), Color(0x99E8B931)];
const doodleWidths = [2.5, 5.0, 10.0];

/// The paper every doodle is drawn on, day or night, so it reads the same on both sides.
const doodlePaper = Color(0xFFFBF7EE);

/// A square sheet of paper to draw on with a finger, a pen or a mouse. Points are kept in 0..1 of the sheet so a
/// stroke looks the same on a phone and a Mac. Strokes that appear from elsewhere write themselves on.
class DoodleCanvas extends StatefulWidget {
  const DoodleCanvas({super.key, required this.strokes, required this.onStroke, this.ink = 0, this.width = 2.5, this.ruled = false});
  final List<Stroke> strokes;
  final void Function(List<Offset> points) onStroke;
  final int ink;
  final double width;

  /// Faint ruled lines, like a rough-work page.
  final bool ruled;

  @override
  State<DoodleCanvas> createState() => _DoodleCanvasState();
}

class _DoodleCanvasState extends State<DoodleCanvas> with TickerProviderStateMixin {
  List<Offset>? live;
  final Set<String> _known = {};
  final Map<String, AnimationController> _drawing = {};
  bool _first = true;

  @override
  void didUpdateWidget(DoodleCanvas old) {
    super.didUpdateWidget(old);
    _noteNew();
  }

  void _noteNew() {
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    for (final s in widget.strokes) {
      if (!_known.add(s.id) || _first || s.mine || still) continue;
      final c = AnimationController(vsync: this, duration: Duration(milliseconds: (180 + s.points.length * 4).clamp(200, 900)))..forward();
      c.addListener(() => setState(() {}));
      c.addStatusListener((st) {
        if (st == AnimationStatus.completed) {
          _drawing.remove(s.id)?.dispose();
        }
      });
      _drawing[s.id] = c;
    }
    _first = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _noteNew();
  }

  @override
  void dispose() {
    for (final c in _drawing.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        Offset norm(Offset p) => Offset((p.dx / size.width).clamp(0.0, 1.0), (p.dy / size.height).clamp(0.0, 1.0));
        return Listener(
          key: const ValueKey('doodle-canvas'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => setState(() => live = [norm(e.localPosition)]),
          onPointerMove: (e) {
            if (live == null) return;
            setState(() => live!.add(norm(e.localPosition)));
          },
          onPointerUp: (e) {
            final pts = live;
            setState(() => live = null);
            if (pts == null) return;
            // A tap leaves a dot.
            widget.onStroke(pts.length == 1 ? [pts.first, pts.first + const Offset(0.001, 0.001)] : pts);
          },
          onPointerCancel: (_) => setState(() => live = null),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: CustomPaint(
              size: size,
              painter: DoodlePainter(
                strokes: widget.strokes,
                progress: {for (final e in _drawing.entries) e.key: Curves.easeOutCubic.transform(e.value.value)},
                live: live,
                liveInk: widget.ink,
                liveWidth: widget.width,
                ruled: widget.ruled,
                rule: context.desk.edge,
              ),
            ),
          ),
        );
      }),
    );
  }
}

class DoodlePainter extends CustomPainter {
  DoodlePainter({required this.strokes, this.progress = const {}, this.live, this.liveInk = 0, this.liveWidth = 2.5, this.ruled = false, this.rule = const Color(0x22000000)});
  final List<Stroke> strokes;
  final Map<String, double> progress;
  final List<Offset>? live;
  final int liveInk;
  final double liveWidth;
  final bool ruled;
  final Color rule;

  static void paintStroke(Canvas canvas, Size size, List<Offset> pts, int ink, double width, {double upTo = 1}) {
    if (pts.isEmpty) return;
    final n = (pts.length * upTo).ceil().clamp(1, pts.length);
    final scale = size.shortestSide / 360; // widths are for a 360-point sheet
    final paint = Paint()
      ..color = doodleInks[ink.clamp(0, doodleInks.length - 1)]
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width * scale
      ..isAntiAlias = true;
    Offset at(int i) => Offset(pts[i].dx * size.width, pts[i].dy * size.height);
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    if (n == 1) {
      path.lineTo(at(0).dx + 0.01, at(0).dy);
    }
    // Smooth: a curve through the midpoints, with each point as the control.
    for (var i = 1; i < n - 1; i++) {
      final a = at(i), b = at(i + 1);
      path.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
    }
    if (n > 1) path.lineTo(at(n - 1).dx, at(n - 1).dy);
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = doodlePaper);
    if (ruled) {
      final r = Paint()
        ..color = rule
        ..strokeWidth = 1;
      for (var y = size.height / 14; y < size.height; y += size.height / 14) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), r);
      }
      canvas.drawLine(Offset(size.width * 0.1, 0), Offset(size.width * 0.1, size.height), r..color = const Color(0x33A9452C));
    }
    for (final s in strokes) {
      paintStroke(canvas, size, s.points, s.color, s.width, upTo: progress[s.id] ?? 1);
    }
    final l = live;
    if (l != null) paintStroke(canvas, size, l, liveInk, liveWidth);
  }

  @override
  bool shouldRepaint(DoodlePainter old) => true;
}

/// Renders strokes on paper as a PNG, [px] pixels square.
Future<Uint8List> renderDoodle(List<Stroke> strokes, {int px = 1080, bool ruled = false}) async {
  final rec = ui.PictureRecorder();
  final size = Size(px.toDouble(), px.toDouble());
  DoodlePainter(strokes: strokes, ruled: ruled, rule: const Color(0x2E5A3C1E)).paint(Canvas(rec), size);
  final img = await rec.endRecording().toImage(px, px);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data!.buffer.asUint8List();
}

/// Pen colour dots, pen sizes, undo and clear: the strip under a doodle.
class DoodleTools extends StatelessWidget {
  const DoodleTools({super.key, required this.ink, required this.width, required this.onInk, required this.onWidth, this.onUndo, this.onClear, this.clearArmed = false});
  final int ink;
  final double width;
  final ValueChanged<int> onInk;
  final ValueChanged<double> onWidth;
  final VoidCallback? onUndo, onClear;
  final bool clearArmed;

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return Row(children: [
      Expanded(
        child: Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (i, c) in doodleInks.indexed)
          GestureDetector(
            key: ValueKey('ink-$i'),
            onTap: () {
              HapticFeedback.selectionClick();
              onInk(i);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutBack,
              width: ink == i ? 30 : 24,
              height: ink == i ? 30 : 24,
              decoration: BoxDecoration(
                color: c.withValues(alpha: 1),
                shape: BoxShape.circle,
                border: Border.all(color: ink == i ? p.ink : p.edge, width: ink == i ? 2.5 : 1),
              ),
            ),
          ),
        const SizedBox(width: 6),
        for (final w in doodleWidths)
          GestureDetector(
            key: ValueKey('width-$w'),
            onTap: () => onWidth(w),
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: width == w ? p.glow : null),
              child: Container(width: 3 + w, height: 3 + w, decoration: BoxDecoration(color: p.icon, shape: BoxShape.circle)),
            ),
          ),
      ],
        ),
      ),
        if (onUndo != null) _Tool(key: const ValueKey('doodle-undo'), icon: Icons.undo_rounded, label: 'Undo', onTap: onUndo!),
        if (onClear != null)
          _Tool(key: const ValueKey('doodle-clear'), icon: clearArmed ? Icons.delete_forever_rounded : Icons.delete_outline_rounded,
              label: clearArmed ? 'Tap again to clear' : 'Clear', onTap: onClear!, hot: clearArmed),
    ]);
  }
}

class _Tool extends StatelessWidget {
  const _Tool({super.key, required this.icon, required this.label, required this.onTap, this.hot = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool hot;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Padding(padding: const EdgeInsets.all(6), child: Icon(icon, size: 22, color: hot ? context.desk.rust : context.desk.icon)),
          ),
        ),
      );
}

/// Opens the doodle sheet: draw, then send it into the notes as a picture.
Future<void> showDoodle(BuildContext context, MediaKit kit) => Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0x66000000),
      transitionDuration: const Duration(milliseconds: 260),
      reverseTransitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (c, a, b) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: DoodleSheet(kit: kit)),
      ),
    ));

class DoodleSheet extends StatefulWidget {
  const DoodleSheet({super.key, required this.kit, this.onSent});
  final MediaKit kit;
  final VoidCallback? onSent;
  @override
  State<DoodleSheet> createState() => DoodleSheetState();
}

class DoodleSheetState extends State<DoodleSheet> {
  final List<Stroke> strokes = [];
  int ink = 0;
  double width = 2.5;
  bool sending = false, clearArmed = false;
  Timer? _disarm;
  int _n = 0;

  @override
  void dispose() {
    _disarm?.cancel();
    super.dispose();
  }

  Future<void> send() async {
    if (strokes.isEmpty || sending) return;
    setState(() => sending = true);
    HapticFeedback.lightImpact();
    final png = await renderDoodle(strokes);
    unawaited(widget.kit.sendPhotos([png]).then((_) {}, onError: (_) {}));
    widget.onSent?.call();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final t = context.deskType;
    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: GestureDetector(
          onTap: () {},
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: CustomPaint(
                painter: NotePainter(face: p.night ? p.strip : p.her, seed: 4441, p: p, amp: 2.2, lift: 1.3),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(child: Text('Doodle', style: t.name.copyWith(fontSize: 26))),
                        Text('draw something', style: t.script.copyWith(fontSize: 19)),
                      ]),
                      const SizedBox(height: 10),
                      Flexible(
                        child: DoodleCanvas(
                          strokes: strokes,
                          ink: ink,
                          width: width,
                          onStroke: (pts) => setState(() {
                            final s = Stroke.simplify(pts);
                            strokes.add(Stroke('d${_n++}', s, ink, width, true, _n));
                          }),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DoodleTools(
                        ink: ink,
                        width: width,
                        onInk: (i) => setState(() => ink = i),
                        onWidth: (w) => setState(() => width = w),
                        onUndo: strokes.isEmpty ? null : () => setState(() => strokes.removeLast()),
                        clearArmed: clearArmed,
                        onClear: strokes.isEmpty
                            ? null
                            : () {
                                if (clearArmed) {
                                  setState(() {
                                    strokes.clear();
                                    clearArmed = false;
                                  });
                                  return;
                                }
                                setState(() => clearArmed = true);
                                _disarm?.cancel();
                                _disarm = Timer(const Duration(seconds: 3), () {
                                  if (mounted) setState(() => clearArmed = false);
                                });
                              },
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerRight,
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 160),
                          opacity: strokes.isEmpty ? 0.4 : 1,
                          child: GestureDetector(
                            key: const ValueKey('doodle-send'),
                            onTap: send,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                              decoration: BoxDecoration(color: p.rust, borderRadius: BorderRadius.circular(22)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                if (sending)
                                  const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                else
                                  const Icon(Icons.arrow_upward_rounded, size: 18, color: Colors.white),
                                const SizedBox(width: 8),
                                Text('Send', style: t.small.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                              ]),
                            ),
                          ),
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
    );
  }
}
