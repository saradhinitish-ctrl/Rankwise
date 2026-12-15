import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, Icon;

import '../theme.dart';
import '../widgets/paper.dart' show Grain;
import 'desk_art.dart';

// Looks: whole-screen moods for the notes area, each graded like a film. The paper desk (look 0) is the original;
// the other looks each bring their own light, colour grade, texture, type, note shapes and motion.
//
//  1 Velvet Noir  — candlelit oxblood and gold leaf against an emerald shadow (the red/green complementary grade of
//                   Hong Kong lamplit cinema). Engraved capitals, a calligraphic hand and a book serif.
//  4 Blue Hour    — moonlight grade: cobalt and cyan with a magenta horizon, slow fog and stars; a slim display serif.
//  5 Sugar Parlour — a pastel confection: striped pink walls, lavender light, symmetric gold framing, geometric caps.

/// One look: its number, its title and line for the chooser, and the colours and faces the notes use.
@immutable
class Look {
  const Look(this.id, this.title, this.line, this.palette);
  final int id;
  final String title, line;
  final DeskPalette? palette;
}

class Looks {
  /// For "after dark": the hour decides whether Velvet Noir sinks deeper. Tests pin it.
  static DateTime Function() clock = DateTime.now;

  static const velvet = DeskPalette(
    look: 1,
    board: Color(0xFF0B0507),
    strip: Color(0xFF0E0709),
    her: Color(0xFF13291F),
    herTo: Color(0xFF0C1A15),
    herInk: Color(0xFFEDE3D1),
    mine: Color(0xFF5E0F1E),
    mineTo: Color(0xFF3E0913),
    mineInk: Color(0xFFF8EBD9),
    rimHer: Color(0x47C9A45E),
    rimMine: Color(0x80D9B573),
    glowMine: Color(0x2EA3122E),
    hairline: Color(0x4DC9A45E),
    edge: Color(0x66000000),
    mineEdge: Color(0xFF2A0610),
    shadow: Color(0xE6000000),
    stampOnHer: Color(0xA6C2A36C),
    stampOnMine: Color(0xB3EBCF95),
    rust: Color(0xFFCDA766),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0x14C9A45E),
    script: Color(0xFFC9A66B),
    pencil: Color(0xFF8F7772),
    icon: Color(0xFFC9AE84),
    ink: Color(0xFFEFE3D0),
    glow: Color(0x55B5482A),
    link: Color(0xFFDDBB78),
    linkOnMine: Color(0xFFF3D697),
    mark: Color(0x4DCDA766),
    readTick: Color(0xFFF3D697),
    sendFill: Color(0xFF6E1222),
    sendInk: Color(0xFFEBCF95),
    radius: 6,
    bookFont: 'CormorantGaramond',
    bookWeight: 500,
    textSize: 19.5,
    penFont: 'CormorantGaramond',
    penItalic: true,
    penScale: 0.98,
    stampFont: 'Cinzel',
    stampWeight: 500,
    stampSpacing: 1.8,
    nameFont: 'Cinzel',
    nameWeight: 500,
    nameSize: 18,
    nameSpacing: 3.6,
    night: true,
  );

  static const blue = DeskPalette(
    look: 4,
    board: Color(0xFF0A1430),
    strip: Color(0xFF0A1430),
    her: Color(0xEB15233F),
    herTo: Color(0xEB0F1A33),
    herInk: Color(0xFFE9EFFB),
    mine: Color(0xFF3B5B95),
    mineTo: Color(0xFF2A4475),
    mineInk: Color(0xFFF7F9FF),
    rimHer: Color(0x38C8DAFF),
    rimMine: Color(0x80BCD2FF),
    glowMine: Color(0x222A4475),
    hairline: Color(0x38C8DAFF),
    edge: Color(0x66000000),
    mineEdge: Color(0xFF0E2552),
    shadow: Color(0xB302060F),
    stampOnHer: Color(0x99A9C1E6),
    stampOnMine: Color(0xB3DDE8FF),
    rust: Color(0xFFEFA8CF),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0x1AC8DAFF),
    script: Color(0xFFA9CCF2),
    pencil: Color(0xFF7C8DB2),
    icon: Color(0xFFC3D3EE),
    ink: Color(0xFFEAF0FC),
    glow: Color(0x557FB2FF),
    link: Color(0xFFA8DDF8),
    linkOnMine: Color(0xFFFFD6EC),
    mark: Color(0x4DEFA8CF),
    readTick: Color(0xFFF7C6E2),
    sendFill: Color(0xFFDCE6FA),
    sendInk: Color(0xFF1A2A50),
    radius: 18,
    bookFont: 'InstrumentSerif',
    bookWeight: 400,
    textSize: 18.5,
    penFont: 'InstrumentSerif',
    penItalic: true,
    penScale: 0.9,
    stampFont: 'Jost',
    stampWeight: 500,
    stampSpacing: 1.4,
    nameFont: 'InstrumentSerif',
    nameWeight: 400,
    nameSize: 28,
    nameItalic: true,
    nameSpacing: 0.2,
    night: true,
  );

  static const parlour = DeskPalette(
    look: 5,
    board: Color(0xFFF4CDD6),
    strip: Color(0xFFFFF7F4),
    her: Color(0xFFFFFBF8),
    herTo: Color(0xFFFFF4EF),
    herInk: Color(0xFF45233A),
    mine: Color(0xFF5B3B8B),
    mineTo: Color(0xFF462C70),
    mineInk: Color(0xFFFFF4F8),
    rimHer: Color(0x40C9A15A),
    rimMine: Color(0x8CE2C27E),
    hairline: Color(0x80C9A15A),
    edge: Color(0x22000000),
    mineEdge: Color(0xFF34205A),
    shadow: Color(0x33803450),
    stampOnHer: Color(0xA6A3506B),
    stampOnMine: Color(0xB3F3D9A6),
    rust: Color(0xFFB0375C),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0xE6FFF7F4),
    script: Color(0xFF9B3A5C),
    pencil: Color(0xFFA27A8B),
    icon: Color(0xFF6B3A5A),
    ink: Color(0xFF45233A),
    glow: Color(0x66FFFFFF),
    link: Color(0xFF9B2350),
    linkOnMine: Color(0xFFF6D894),
    mark: Color(0x66F7B3C8),
    readTick: Color(0xFFF6D894),
    sendFill: Color(0xFFB0375C),
    sendInk: Color(0xFFFFF4F8),
    radius: 20,
    bookFont: 'Jost',
    bookWeight: 400,
    textSize: 16,
    penFont: 'Jost',
    penScale: 0.68,
    stampFont: 'Jost',
    stampWeight: 500,
    stampSpacing: 1.8,
    nameFont: 'Jost',
    nameWeight: 500,
    nameSize: 19,
    nameSpacing: 2.4,
    night: false,
  );

  /// Neon Rain (2) and Golden Hour (3) were retired on 15 Dec; their numbers are not reused, and a device that had
  /// one chosen falls back to the paper desk.
  static const all = [
    Look(0, 'Paper Notes', 'The kraft desk, taped notes, a rubber stamp.', null),
    Look(1, 'Velvet Noir', 'Candlelight on oxblood and gold leaf. Deeper after midnight.', velvet),
    Look(4, 'Blue Hour', 'Moonlight, slow fog and a violet horizon.', blue),
    Look(5, 'Sugar Parlour', 'Pastel stripes, lavender light, gold trim.', parlour),
  ];

  static DeskPalette? paletteFor(int id) => all.where((l) => l.id == id).firstOrNull?.palette;

  /// A look that still exists, else the paper desk.
  static int known(int id) => all.any((l) => l.id == id) ? id : 0;
}

// ------------------------------------------------------------------ choice

/// The chosen look, kept per device (like text size): a single digit in the notes folder.
class LookChoice {
  static final current = ValueNotifier<int>(0);
  static File? _file;

  static Future<void> load(Directory dir) async {
    _file = File('${dir.path}/look');
    try {
      if (await _file!.exists()) {
        final v = int.tryParse((await _file!.readAsString()).trim()) ?? 0;
        current.value = Looks.known(v);
      }
    } catch (_) {}
  }

  static Future<void> set(int id) async {
    current.value = Looks.known(id);
    try {
      await _file?.writeAsString('${current.value}');
    } catch (_) {}
  }
}

/// Provides the look to everything below it. Only the notes area reads it; Practice never does.
class LookScope extends InheritedWidget {
  const LookScope({super.key, required this.look, required super.child});
  final int look;

  static DeskPalette? paletteOf(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<LookScope>();
    if (s == null) return null;
    if (context.rw.access.increaseContrast) return null;
    return Looks.paletteFor(s.look);
  }

  static int of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LookScope>()?.look ?? 0;

  @override
  bool updateShouldNotify(LookScope old) => old.look != look;
}

/// Follows [LookChoice] and rebuilds the scope when it changes.
class LookHost extends StatelessWidget {
  const LookHost({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: LookChoice.current,
        builder: (context, id, c) => LookScope(look: id, child: c!),
        child: child,
      );
}

// ------------------------------------------------------------------ notes, bars and buttons

/// A note in a look: a coloured glow and shadow under it, a graded face, a hairline rim, and a soft top light.
void paintLook(Canvas canvas, Size size, DeskPalette p, {required Color face, required bool mine, bool ghost = false, double lift = 1, bool plain = false}) {
  final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(math.min(p.radius, size.height / 2)));
  if (ghost) {
    final pen = Paint()
      ..color = p.pencil.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(r);
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, math.min(d + 3.5, m.length)), pen);
      }
    }
    return;
  }
  final glow = mine ? p.glowMine : p.glowHer;
  // Two shadows, as real light makes them: a soft ambient one that lifts the note, and a tight contact one under it.
  canvas.drawRRect(r.shift(Offset(0, 6 * lift)), Paint()
    ..color = p.shadow.withValues(alpha: p.shadow.a * 0.45)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * lift));
  canvas.drawRRect(r.shift(const Offset(0, 1.2)), Paint()
    ..color = p.shadow.withValues(alpha: p.shadow.a * 0.4)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4));
  if (glow != null) {
    canvas.drawRRect(r, Paint()
      ..color = glow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12 + 4 * lift));
  }
  final to = mine ? p.mineTo : p.herTo;
  final fill = Paint()..color = face;
  if (to != null && face != p.board && !plain) {
    fill.shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [face, to]);
  }
  canvas.drawRRect(r, fill);
  if (plain) return;
  // A soft top light: the key light catching the upper edge.
  canvas.save();
  canvas.clipRRect(r);
  canvas.drawRect(Rect.fromLTWH(0, 0, size.width, math.min(size.height, 26)), Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 26), [Color(p.night ? 0x12FFFFFF : 0x33FFFFFF), const Color(0x00FFFFFF)]));
  canvas.restore();
  final rim = mine ? p.rimMine : p.rimHer;
  if (rim != null) {
    canvas.drawRRect(r.deflate(0.4), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..shader = ui.Gradient.linear(Offset.zero, Offset(size.width * 0.3, size.height), [rim, rim.withValues(alpha: rim.a * 0.35)]));
  }
}

/// The header in a look: a graded band fading into the scene, with a hairline underneath.
void paintLookBar(Canvas canvas, Size s, DeskPalette p) {
  final rect = Rect.fromLTWH(0, -40, s.width, s.height + 40);
  canvas.drawRect(Rect.fromLTWH(0, s.height - 8, s.width, 22), Paint()
    ..shader = ui.Gradient.linear(Offset(0, s.height - 8), Offset(0, s.height + 14), [p.shadow.withValues(alpha: p.shadow.a * 0.5), const Color(0x00000000)]));
  canvas.drawRect(rect, Paint()
    ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [p.strip.withValues(alpha: 1), p.strip.withValues(alpha: 1)]));
  final line = p.hairline ?? p.edge;
  canvas.drawRect(Rect.fromLTWH(0, s.height - 0.8, s.width, 0.8), Paint()
    ..shader = ui.Gradient.linear(Offset(0, s.height), Offset(s.width, s.height), [line.withValues(alpha: 0), line, line, line.withValues(alpha: 0)], [0, 0.25, 0.75, 1]));
}

/// The writing field in a look: a rounded field with a hairline rim.
void paintLookField(Canvas canvas, Size size, DeskPalette p) {
  final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(math.min(24, size.height / 2)));
  canvas.drawRRect(r.shift(const Offset(0, 4)), Paint()
    ..color = p.shadow.withValues(alpha: p.shadow.a * 0.5)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
  canvas.drawRRect(r, Paint()..color = p.strip);
  final line = p.hairline ?? p.edge;
  canvas.drawRRect(r.deflate(0.4), Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8
    ..color = line);
}

/// A small label chip (dates, markers), where the paper desk uses tape.
class LookChip extends StatelessWidget {
  const LookChip({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.dateTape,
        borderRadius: BorderRadius.circular(p.radius > 12 ? 20 : 3),
        border: Border.all(color: (p.hairline ?? p.edge).withValues(alpha: 0.5), width: 0.6),
      ),
      child: child,
    );
  }
}

/// The send button in a look: a jewel of the look's accent with a soft halo and a highlight.
class LookSendPainter extends CustomPainter {
  LookSendPainter(this.p, this.icon, this.down);
  final DeskPalette p;
  final IconData icon;
  final bool down;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 3;
    final fill = p.sendFill ?? p.rust;
    if (!down) {
      canvas.drawCircle(c + const Offset(0, 3), r, Paint()
        ..color = p.shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    }
    canvas.drawCircle(c, r + 2, Paint()
      ..color = fill.withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    canvas.drawCircle(c, r, Paint()
      ..shader = ui.Gradient.radial(c - Offset(r * 0.3, r * 0.4), r * 1.5, [Color.lerp(fill, const Color(0xFFFFFFFF), 0.22)!, fill, Color.lerp(fill, const Color(0xFF000000), 0.3)!], [0, 0.55, 1]));
    canvas.drawCircle(c, r - 0.5, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..color = (p.rimMine ?? p.sendInk).withValues(alpha: 0.7));
    final tp = TextPainter(
      text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: r * 1.05, color: p.sendInk)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(LookSendPainter o) => o.down != down || o.icon != icon || o.p != p;
}

/// The header picture in a look: a round monogram on the look's own colours.
class LookMonogram extends StatelessWidget {
  const LookMonogram({super.key, required this.initial});
  final String initial;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.mine, p.mineTo ?? p.mine]),
        border: Border.all(color: p.rimMine ?? p.hairline ?? p.edge, width: 1),
        boxShadow: [BoxShadow(color: p.glowMine ?? p.shadow, blurRadius: 14)],
      ),
      child: Text(initial, style: context.deskType.name.copyWith(fontSize: 20, letterSpacing: 0, color: p.mineInk)),
    );
  }
}

// ------------------------------------------------------------------ the scene behind the notes

double _h(int i, int salt) {
  var x = (i * 374761393 + salt * 668265263) & 0x7fffffff;
  x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff;
  return (x & 0xffff) / 0xffff;
}

/// The moving scene behind the notes. It paints at most 30 times a second and holds still with Reduce Motion.
class LookBackdrop extends StatefulWidget {
  const LookBackdrop({super.key, required this.palette, this.time});
  final DeskPalette palette;

  /// A fixed moment, for snapshots and the chooser's still previews.
  final double? time;
  @override
  State<LookBackdrop> createState() => _LookBackdropState();
}

class _LookBackdropState extends State<LookBackdrop> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _t = ValueNotifier<double>(3);

  void _tick(Duration d) {
    final s = (d.inMilliseconds / 1000.0 * 30).floor() / 30 + 3;
    if (s != _t.value) _t.value = s;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = widget.time != null || context.rw.access.reduceMotion;
    if (still && _ticker.isActive) _ticker.stop();
    if (!still && !_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: SceneLookPainter(widget.palette, widget.time == null ? _t : ValueNotifier(widget.time!), late: _afterDark()),
          size: Size.infinite,
        ),
      );
}

/// Velvet Noir sinks deeper between midnight and five.
bool _afterDark() {
  final h = Looks.clock().hour;
  return h < 5;
}

class SceneLookPainter extends CustomPainter {
  SceneLookPainter(this.p, this.t, {this.late = false}) : super(repaint: t);
  final DeskPalette p;
  final ValueListenable<double> t;
  final bool late;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final time = t.value;
    switch (p.look) {
      case 1:
        _velvet(canvas, size, time);
      case 4:
        _blue(canvas, size, time);
      case 5:
        _parlour(canvas, size, time);
      default:
        canvas.drawRect(Offset.zero & size, Paint()..color = p.board);
    }
  }

  void _glow(Canvas c, Rect rect, Offset at, double r, Color col) =>
      c.drawRect(rect, Paint()..shader = ui.Gradient.radial(at, math.max(r, 1), [col, col.withValues(alpha: col.a * 0.45), col.withValues(alpha: 0)], [0, 0.4, 1]));

  void _vgrad(Canvas c, Rect rect, List<Color> cols, [List<double>? stops]) =>
      c.drawRect(rect, Paint()..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, cols, stops));

  // Candlelight, lit like a single practical: one warm key high on the right that falls off smoothly into near black,
  // a faint emerald return from the left, a little wine bounce off the floor. Nothing else competes with it.
  void _velvet(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final big = math.max(s.width, s.height);
    final k = late ? 0.55 : 1.0;
    _vgrad(c, rect, late ? const [Color(0xFF0C0306), Color(0xFF070204), Color(0xFF030102)] : const [Color(0xFF170609), Color(0xFF0D0406), Color(0xFF050203)], const [0, 0.55, 1]);
    // A candle breathes slowly and only sometimes stutters.
    final flick = 0.9 + 0.05 * math.sin(t * 1.7) + 0.03 * math.sin(t * 4.3 + 1.3) + (_h((t * 3).floor(), 5) < 0.08 ? -0.06 : 0);
    final key = Offset(s.width * 0.94, math.max(s.height * 0.1, 96));
    _glow(c, rect, key, big * 0.95, Color.fromRGBO(128, 24, 34, 0.34 * flick * k));
    _glow(c, rect, key, big * 0.42, Color.fromRGBO(214, 120, 64, 0.16 * flick * k));
    _glow(c, rect, key, big * 0.14, Color.fromRGBO(255, 196, 128, 0.10 * flick * k));
    _glow(c, rect, Offset(-s.width * 0.1, s.height * 0.55), big * 0.55, const Color(0x1C16584A));
    _glow(c, rect, Offset(s.width * 0.3, s.height * 1.1), big * 0.5, Color.fromRGBO(96, 10, 28, 0.28 * k));
    // Two slow veils of smoke crossing the light.
    for (var i = 0; i < 3; i++) {
      final y = (1.1 - ((t * (0.008 + _h(i, 3) * 0.006) + _h(i, 1)) % 1.0) * 1.3) * s.height;
      final x = (0.55 + 0.35 * _h(i, 2) + 0.05 * math.sin(t * 0.13 + i)) * s.width;
      final w = s.width * (0.7 + _h(i, 4) * 0.4);
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: w * 0.28), Paint()
        ..color = Color.fromRGBO(230, 190, 170, 0.022 * k)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 44));
    }
    // A few motes, only where the light reaches.
    final dust = Paint();
    for (var i = 0; i < 18; i++) {
      final y = (1.0 - ((t * (0.006 + _h(i, 7) * 0.01) + _h(i, 8)) % 1.0)) * s.height;
      final x = (0.45 + 0.55 * _h(i, 9) + 0.015 * math.sin(t * (0.3 + _h(i, 10)) + i)) * s.width;
      final lit = (1 - (Offset(x, y) - key).distance / (big * 0.8)).clamp(0.0, 1.0);
      final tw = 0.5 + 0.5 * math.sin(t * (0.8 + _h(i, 11)) + i * 1.7);
      dust.color = Color.fromRGBO(242, 206, 140, (0.1 + 0.45 * tw) * lit * k);
      c.drawCircle(Offset(x, y), 0.5 + _h(i, 12) * 0.9, dust);
    }
  }

  // Moonlight: cobalt overhead deepening to a violet horizon, a small high moon in thin haze with its faint 22° ring,
  // a scatter of fine stars, and slow fog low in the frame.
  void _blue(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final big = math.max(s.width, s.height);
    _vgrad(c, rect, const [Color(0xFF060C22), Color(0xFF0A1A3A), Color(0xFF122C52), Color(0xFF292A58)], const [0, 0.45, 0.82, 1]);
    _glow(c, rect, Offset(s.width * 0.5, s.height * 1.15), big * 0.65, const Color(0x40B04A8C));
    final moon = Offset(s.width * 0.8, math.max(s.height * 0.16, 132));
    _glow(c, rect, moon, big * 0.6, const Color(0x225F9BFF));
    _glow(c, rect, moon, 70, const Color(0x40C8DCFF));
    c.drawCircle(moon, 74, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = const Color(0x0DDCE8FF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    c.drawCircle(moon, 12.5, Paint()
      ..shader = ui.Gradient.radial(moon - const Offset(3, 3), 16, [const Color(0xFFFBFDFF), const Color(0xFFD9E5F7)])
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8));
    final star = Paint();
    for (var i = 0; i < 48; i++) {
      final x = _h(i, 70) * s.width;
      final y = _h(i, 71) * s.height * 0.7;
      if ((Offset(x, y) - moon).distance < 90) continue;
      final tw = 0.75 + 0.25 * math.sin(t * (0.4 + _h(i, 72) * 1.2) + i * 2.1);
      star.color = Color.fromRGBO(225, 236, 255, (0.15 + 0.5 * _h(i, 74)) * tw * (1 - y / (s.height * 0.8)));
      c.drawCircle(Offset(x, y), 0.35 + _h(i, 73) * 0.6, star);
    }
    for (var i = 0; i < 3; i++) {
      final w = s.width * (1.1 + _h(i, 80) * 0.6);
      final x = ((_h(i, 81) + t * (0.004 + _h(i, 82) * 0.004)) % 1.6 - 0.3) * s.width;
      final y = s.height * (0.55 + i * 0.17);
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: 110 + _h(i, 83) * 60), Paint()
        ..color = const Color(0x0FA8C8FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 46));
    }
  }

  // A pastel confection, kept quiet: tone-on-tone stripes, a lavender wash from above, one soft spotlight in the
  // centre, a single fine gold frame and a few slow glints.
  void _parlour(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final big = math.max(s.width, s.height);
    c.drawRect(rect, Paint()..color = const Color(0xFFF4CDD6));
    final stripe = Paint()..color = const Color(0xFFF0C3CE);
    for (var x = 0.0; x < s.width; x += 44) {
      c.drawRect(Rect.fromLTWH(x, 0, 18, s.height), stripe);
    }
    _vgrad(c, rect, const [Color(0x66CDBCEB), Color(0x1AE6C8F0), Color(0x00FFFFFF), Color(0x26D98AA2)], const [0, 0.35, 0.7, 1]);
    final breathe = 0.94 + 0.06 * math.sin(t * 0.5);
    _glow(c, rect, Offset(s.width * 0.5, s.height * 0.45), big * 0.6 * breathe, const Color(0x59FFF8F4));
    final inset = math.min(12.0, s.shortestSide * 0.028);
    c.drawRRect(RRect.fromRectAndRadius(rect.deflate(inset), const Radius.circular(16)), Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x8CC9A15A)
      ..strokeWidth = 0.8);
    final glint = Paint();
    for (var i = 0; i < 12; i++) {
      final x = _h(i, 90) * s.width + 6 * math.sin(t * 0.3 + i);
      final y = (1.05 - ((t * (0.006 + _h(i, 91) * 0.008) + _h(i, 92)) % 1.0) * 1.1) * s.height;
      final tw = 0.5 + 0.5 * math.sin(t * (0.9 + _h(i, 93)) + i);
      glint.color = Color.fromRGBO(255, 255, 255, 0.2 + 0.5 * tw);
      final r = 1.2 + _h(i, 94) * 1.4;
      final pth = Path()
        ..moveTo(x, y - r * 2.4)
        ..quadraticBezierTo(x, y, x + r * 2.4, y)
        ..quadraticBezierTo(x, y, x, y + r * 2.4)
        ..quadraticBezierTo(x, y, x - r * 2.4, y)
        ..quadraticBezierTo(x, y, x, y - r * 2.4);
      c.drawPath(pth, glint);
    }
  }

  @override
  bool shouldRepaint(SceneLookPainter o) => o.p != p || o.t != t || o.late != late;
}

// ------------------------------------------------------------------ the lens: grain, vignette and the opening

/// Over everything in a look: film grain, the lens vignette, and on opening (or a change of look) the scene fading
/// up out of black like a light coming on. Lets every touch through.
class LookVeil extends StatefulWidget {
  const LookVeil({super.key, this.reveal = true});
  final bool reveal;
  @override
  State<LookVeil> createState() => _LookVeilState();
}

class _LookVeilState extends State<LookVeil> with TickerProviderStateMixin {
  late final AnimationController _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final Ticker _grain = createTicker(_tick);
  final _frame = ValueNotifier<int>(0);
  int _look = -1;

  void _tick(Duration d) {
    final f = d.inMilliseconds ~/ 83; // grain moves at 12 frames a second, like film.
    if (f != _frame.value) _frame.value = f;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final look = context.desk.look;
    final still = context.rw.access.reduceMotion;
    if (look != _look) {
      _look = look;
      if (widget.reveal && !still && look != 0) {
        _open.forward(from: 0);
      } else {
        _open.value = 1;
      }
    }
    final grainOn = look != 0 && !still;
    if (grainOn && !_grain.isActive) _grain.start();
    if (!grainOn && _grain.isActive) _grain.stop();
  }

  @override
  void dispose() {
    _open.dispose();
    _grain.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    if (p.paper) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _VeilPainter(p, _frame, _open, Grain.image, late: p.look == 1 && _afterDark()),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _VeilPainter extends CustomPainter {
  _VeilPainter(this.p, this.frame, this.open, this.grain, {this.late = false}) : super(repaint: Listenable.merge([frame, open]));
  final DeskPalette p;
  final ValueListenable<int> frame;
  final Animation<double> open;
  final ui.Image? grain;
  final bool late;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final big = math.max(size.width, size.height);
    final centre = size.center(Offset.zero);
    // Vignette: dark looks fall off hard to black, light looks to a warm or rosy edge.
    final edge = switch (p.look) {
      1 => late ? const Color(0xE6000000) : const Color(0xB3000000),
      4 => const Color(0x8C020818),
      _ => const Color(0x40904060),
    };
    canvas.drawRect(rect, Paint()
      ..shader = ui.Gradient.radial(centre, big * 0.75, [edge.withValues(alpha: 0), edge.withValues(alpha: 0), edge], [0, 0.55, 1]));
    // Film grain, moved every frame.
    final g = grain;
    if (g != null) {
      final f = frame.value;
      final shift = Offset((_h(f, 1) * 256).floorToDouble(), (_h(f, 2) * 256).floorToDouble());
      canvas.drawRect(rect, Paint()
        ..shader = ImageShader(g, TileMode.repeated, TileMode.repeated, (Matrix4.identity()..translateByDouble(shift.dx, shift.dy, 0, 1)).storage)
        ..blendMode = p.night ? BlendMode.screen : BlendMode.multiply
        ..color = Color.fromRGBO(0, 0, 0, p.night ? 0.05 : 0.035));
    }
    // The opening: a black frame that lifts from the centre outwards, warm first, like a lamp catching.
    final o = Curves.easeOutCubic.transform(open.value.clamp(0, 1));
    if (o < 1) {
      final r = big * (0.05 + 1.1 * o);
      canvas.drawRect(rect, Paint()
        ..shader = ui.Gradient.radial(centre, r, [
          Color.fromRGBO(0, 0, 0, (1 - o) * 0.4),
          Color.fromRGBO(0, 0, 0, (1 - o) * 0.9),
          Color.fromRGBO(0, 0, 0, 1 - o * 0.6),
        ], const [0, 0.7, 1]));
    }
  }

  @override
  bool shouldRepaint(_VeilPainter o) => o.p != p || o.grain != grain || o.late != late;
}

// ------------------------------------------------------------------ the chooser

/// Opens the chooser: a still frame of every look, in its own light and type.
Future<void> showLooks(BuildContext context) {
  final current = LookScope.of(context);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x8C000000),
    transitionDuration: const Duration(milliseconds: 320),
    transitionBuilder: (c, a, _, child) {
      final e = Curves.easeOutCubic.transform(a.value);
      return Opacity(opacity: a.value, child: Transform.translate(offset: Offset(0, 40 * (1 - e)), child: child));
    },
    pageBuilder: (c, _, _) => _LookSheet(current: current),
  );
}

class _LookSheet extends StatelessWidget {
  const _LookSheet({required this.current});
  final int current;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width;
    final cols = wide < 420 ? 2 : 3;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xF20D0B0C),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0x33FFFFFF), width: 0.6),
                boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 30, offset: Offset(0, 10))],
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(left: 4, bottom: 12),
                      child: Text('Looks',
                          style: TextStyle(fontFamily: 'Cinzel', fontSize: 15, letterSpacing: 4, color: Color(0xFFE9DCC6), fontVariations: [FontVariation('wght', 600)])),
                    ),
                    LayoutBuilder(builder: (context, box) {
                      final w = (box.maxWidth - (cols - 1) * 10) / cols;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final l in Looks.all)
                            SizedBox(
                              width: w,
                              child: _LookCard(
                                look: l,
                                selected: l.id == current,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  LookChoice.set(l.id);
                                  Navigator.of(context).pop();
                                },
                              ),
                            ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LookCard extends StatelessWidget {
  const _LookCard({required this.look, required this.selected, required this.onTap});
  final Look look;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: look.title,
      child: GestureDetector(
        key: ValueKey('look-${look.id}'),
        onTap: onTap,
        child: LookScope(
          look: look.id,
          child: Builder(builder: (context) {
            final p = context.desk;
            final type = context.deskType;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 168,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: selected ? const Color(0xFFF1D79A) : const Color(0x26FFFFFF), width: selected ? 1.6 : 0.8),
              ),
              child: Stack(children: [
                Positioned.fill(child: p.paper ? const DeskBoard() : LookBackdrop(palette: p, time: 7)),
                Positioned(
                  left: 10,
                  right: 10,
                  top: 12,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Align(alignment: Alignment.centerLeft, child: _MiniNote(mine: false, text: 'did you solve it?')),
                    const SizedBox(height: 6),
                    Align(alignment: Alignment.centerRight, child: _MiniNote(mine: true, text: 'almost ✨')),
                  ]),
                ),
                if (!p.paper) const Positioned.fill(child: LookVeil(reveal: false)),
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 10,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(
                        child: Text(look.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: type.name.copyWith(fontSize: math.min(p.nameSize, 20) * 0.85, color: p.ink, letterSpacing: p.nameSpacing.clamp(-0.5, 2.0))),
                      ),
                      if (selected) Icon(Icons.check_circle_rounded, size: 16, color: p.rust),
                    ]),
                    const SizedBox(height: 2),
                    Text(look.line, maxLines: 2, overflow: TextOverflow.ellipsis, style: type.small.copyWith(fontSize: 11, height: 1.2, color: p.ink.withValues(alpha: 0.78))),
                  ]),
                ),
              ]),
            );
          }),
        ),
      ),
    );
  }
}

class _MiniNote extends StatelessWidget {
  const _MiniNote({required this.mine, required this.text});
  final bool mine;
  final String text;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    return CustomPaint(
      painter: NotePainter(face: mine ? p.mine : p.her, seed: mine ? 4 : 9, p: p, dark: mine),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 5, 9, 5),
        child: Text(text, style: type.text.copyWith(fontSize: p.textSize * 0.72, height: 1.2, color: mine ? p.mineInk : p.herInk)),
      ),
    );
  }
}

/// Breath on glass: the typing sign in a look. The fog swells and thins once a cycle; three lights pass through it.
class LookBreathPainter extends CustomPainter {
  LookBreathPainter(this.p, this.t);
  final DeskPalette p;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final breath = 0.5 - 0.5 * math.cos(t * 2 * math.pi);
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(2, 3, size.width - 4, size.height - 6), Radius.circular(math.min(p.radius, 14)));
    canvas.drawRRect(r.inflate(2 + 3 * breath), Paint()
      ..color = (p.glowHer ?? p.her).withValues(alpha: 0.25 + 0.25 * breath)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 + 4 * breath));
    canvas.drawRRect(r, Paint()..color = p.her.withValues(alpha: 0.35 + 0.3 * breath));
    canvas.drawRRect(r.deflate(0.4), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = (p.rimHer ?? p.hairline ?? p.edge).withValues(alpha: 0.3 + 0.4 * breath));
    for (var i = 0; i < 3; i++) {
      final phase = ((t * 3 - i * 0.45) % 3) / 3;
      final lit = math.max(0.0, math.sin(phase * math.pi));
      final at = Offset(size.width / 2 + (i - 1) * 13, size.height / 2 - 2 * lit);
      canvas.drawCircle(at, 3.2 + lit, Paint()
        ..color = p.script.withValues(alpha: 0.35 * lit)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.drawCircle(at, 2.4, Paint()..color = p.herInk.withValues(alpha: 0.35 + 0.6 * lit));
    }
  }

  @override
  bool shouldRepaint(LookBreathPainter o) => o.t != t || o.p != p;
}
