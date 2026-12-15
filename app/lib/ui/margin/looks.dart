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
// the other five each bring their own light, colour grade, texture, type, note shapes and motion.
//
//  1 Velvet Noir  — candlelit oxblood and gold leaf against an emerald shadow (the red/green complementary grade of
//                   Hong Kong lamplit cinema). Engraved capitals, a calligraphic hand and a book serif.
//  2 Neon Rain    — wet night streets: magenta and cyan practicals, rain streaks, bokeh, a grotesk and a mono HUD.
//  3 Golden Hour  — magic hour on open fields: a low sun, god rays, an anamorphic flare and drifting dust; a soft serif.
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
    board: Color(0xFF12070A),
    strip: Color(0xF2150A0D),
    her: Color(0xFF13302A),
    herTo: Color(0xFF0B1F1B),
    herInk: Color(0xFFF1E4CC),
    mine: Color(0xFF7A1628),
    mineTo: Color(0xFF4E0B18),
    mineInk: Color(0xFFFBEBD6),
    rimHer: Color(0x80C9A45E),
    rimMine: Color(0xB3E2BE76),
    glowHer: Color(0x33103F33),
    glowMine: Color(0x66A3122E),
    hairline: Color(0x66C9A45E),
    edge: Color(0x66000000),
    mineEdge: Color(0xFF2A0610),
    shadow: Color(0xCC000000),
    stampOnHer: Color(0xCCC9A45E),
    stampOnMine: Color(0xCCF1D79A),
    rust: Color(0xFFD9B26A),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0x2EC9A45E),
    script: Color(0xFFD2AE6E),
    pencil: Color(0xFFA88883),
    icon: Color(0xFFDCBE8C),
    ink: Color(0xFFF3E6D3),
    glow: Color(0x55B5482A),
    link: Color(0xFFE8C27A),
    linkOnMine: Color(0xFFF6D894),
    mark: Color(0x66D4AF6A),
    readTick: Color(0xFFF6D894),
    sendFill: Color(0xFF8E1B2E),
    sendInk: Color(0xFFF1D79A),
    radius: 5,
    bookFont: 'CormorantGaramond',
    bookWeight: 500,
    textSize: 19,
    penFont: 'PinyonScript',
    penScale: 0.95,
    stampFont: 'Cinzel',
    stampWeight: 600,
    stampSpacing: 1.6,
    nameFont: 'Cinzel',
    nameWeight: 500,
    nameSize: 19,
    nameSpacing: 3.2,
    night: true,
  );

  static const neon = DeskPalette(
    look: 2,
    board: Color(0xFF05070D),
    strip: Color(0xF00A0E18),
    her: Color(0xF0101826),
    herTo: Color(0xF00A0F1A),
    herInk: Color(0xFFDDF6FF),
    mine: Color(0xF0300A35),
    mineTo: Color(0xF01B0622),
    mineInk: Color(0xFFFFE6F6),
    rimHer: Color(0xCC2BE3EA),
    rimMine: Color(0xFFFF4FAE),
    glowHer: Color(0x552BE3EA),
    glowMine: Color(0x77FF3EA5),
    hairline: Color(0x662BE3EA),
    edge: Color(0x80000000),
    mineEdge: Color(0xFF12040F),
    shadow: Color(0xCC000000),
    stampOnHer: Color(0xB32BE3EA),
    stampOnMine: Color(0xCCFFA6D8),
    rust: Color(0xFFFF4FAE),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0x262BE3EA),
    script: Color(0xFF39E8EE),
    pencil: Color(0xFF7F8CA6),
    icon: Color(0xFFA6EEF5),
    ink: Color(0xFFE6F7FF),
    glow: Color(0x55FF2E93),
    link: Color(0xFF7DF9FF),
    linkOnMine: Color(0xFFFFC2E6),
    mark: Color(0x66FF3EA5),
    readTick: Color(0xFF7DF9FF),
    sendFill: Color(0xFFFF2E93),
    sendInk: Color(0xFFFFFFFF),
    radius: 14,
    bookFont: 'SpaceGrotesk',
    bookWeight: 400,
    textSize: 15.5,
    penFont: 'JetBrainsMono',
    penScale: 0.64,
    stampFont: 'JetBrainsMono',
    stampWeight: 500,
    stampSpacing: 1.2,
    nameFont: 'SpaceGrotesk',
    nameWeight: 600,
    nameSize: 21,
    nameSpacing: 0.4,
    night: true,
  );

  static const golden = DeskPalette(
    look: 3,
    board: Color(0xFFF3CF9C),
    strip: Color(0xF2FFF6E8),
    her: Color(0xFFFFFBF2),
    herTo: Color(0xFFFFF1DC),
    herInk: Color(0xFF3A2416),
    mine: Color(0xFFBF6A33),
    mineTo: Color(0xFF9A4821),
    mineInk: Color(0xFFFFF3E2),
    rimHer: Color(0x66FFFFFF),
    rimMine: Color(0x55FFD9A0),
    glowHer: Color(0x40B86A2E),
    glowMine: Color(0x55A04A1C),
    hairline: Color(0x40A0643A),
    edge: Color(0x22000000),
    mineEdge: Color(0xFF7A3616),
    shadow: Color(0x55823C14),
    stampOnHer: Color(0xB3A0643A),
    stampOnMine: Color(0xCCFFE2BC),
    rust: Color(0xFFB8572A),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0x80FFF4E2),
    script: Color(0xFF8E4E26),
    pencil: Color(0xFF9A7458),
    icon: Color(0xFF6E4126),
    ink: Color(0xFF3A2416),
    glow: Color(0x99FFD08A),
    link: Color(0xFFA6431B),
    linkOnMine: Color(0xFFFFE4A8),
    mark: Color(0x80FFD36E),
    readTick: Color(0xFFFFF0C8),
    sendFill: Color(0xFFB8572A),
    sendInk: Color(0xFFFFF3E2),
    radius: 20,
    bookFont: 'Fraunces',
    bookWeight: 400,
    bookVariations: [FontVariation('SOFT', 100), FontVariation('opsz', 14)],
    textSize: 16.5,
    penFont: 'Caveat',
    penScale: 1.04,
    stampFont: 'Jost',
    stampWeight: 500,
    stampSpacing: 1.4,
    nameFont: 'Fraunces',
    nameWeight: 600,
    nameSize: 26,
    nameItalic: true,
    nameSpacing: -0.4,
    night: false,
  );

  static const blue = DeskPalette(
    look: 4,
    board: Color(0xFF0B1636),
    strip: Color(0xF00C1838),
    her: Color(0xD91B2D52),
    herTo: Color(0xD9132242),
    herInk: Color(0xFFE8EFFF),
    mine: Color(0xFF2F63B0),
    mineTo: Color(0xFF1D4486),
    mineInk: Color(0xFFF7FAFF),
    rimHer: Color(0x66BFD8FF),
    rimMine: Color(0x998FC7FF),
    glowHer: Color(0x33000000),
    glowMine: Color(0x553C7BD8),
    hairline: Color(0x4DBFD8FF),
    edge: Color(0x66000000),
    mineEdge: Color(0xFF0E2552),
    shadow: Color(0xAA02060F),
    stampOnHer: Color(0xB3A8C8F0),
    stampOnMine: Color(0xCCDDEBFF),
    rust: Color(0xFFFF8BCB),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0x2EBFD8FF),
    script: Color(0xFF9FD8FF),
    pencil: Color(0xFF8193B8),
    icon: Color(0xFFC6DAFA),
    ink: Color(0xFFEAF1FF),
    glow: Color(0x557FB2FF),
    link: Color(0xFF9FE3FF),
    linkOnMine: Color(0xFFFFD1EC),
    mark: Color(0x66FF8BCB),
    readTick: Color(0xFFFFC3E6),
    sendFill: Color(0xFFE9F1FF),
    sendInk: Color(0xFF13285A),
    radius: 18,
    bookFont: 'InstrumentSerif',
    bookWeight: 400,
    textSize: 18.5,
    penFont: 'InstrumentSerif',
    penScale: 0.92,
    stampFont: 'Jost',
    stampWeight: 500,
    stampSpacing: 1.5,
    nameFont: 'InstrumentSerif',
    nameWeight: 400,
    nameSize: 29,
    nameItalic: true,
    nameSpacing: 0,
    night: true,
  );

  static const parlour = DeskPalette(
    look: 5,
    board: Color(0xFFF5C6D1),
    strip: Color(0xEBFFF5F2),
    her: Color(0xFFFFF8F3),
    herTo: Color(0xFFFFF1EC),
    herInk: Color(0xFF4A2638),
    mine: Color(0xFF5E3C91),
    mineTo: Color(0xFF4A2C78),
    mineInk: Color(0xFFFFF2F7),
    rimHer: Color(0x66C9A15A),
    rimMine: Color(0xB3E2C27E),
    glowHer: Color(0x33B0506E),
    glowMine: Color(0x444A2C78),
    hairline: Color(0x99C9A15A),
    edge: Color(0x22000000),
    mineEdge: Color(0xFF34205A),
    shadow: Color(0x408A3A56),
    stampOnHer: Color(0xB3A3506B),
    stampOnMine: Color(0xCCF3D9A6),
    rust: Color(0xFFB8325A),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0xCCFFF5F2),
    script: Color(0xFF9B3A5C),
    pencil: Color(0xFFA77B8C),
    icon: Color(0xFF6B3A5A),
    ink: Color(0xFF4A2638),
    glow: Color(0x66FFFFFF),
    link: Color(0xFF9B2350),
    linkOnMine: Color(0xFFF6D894),
    mark: Color(0x80F7B3C8),
    readTick: Color(0xFFF6D894),
    sendFill: Color(0xFFB8325A),
    sendInk: Color(0xFFFFF2F7),
    radius: 22,
    bookFont: 'Jost',
    bookWeight: 400,
    textSize: 16,
    penFont: 'Jost',
    penScale: 0.7,
    stampFont: 'Jost',
    stampWeight: 600,
    stampSpacing: 2.2,
    nameFont: 'Jost',
    nameWeight: 600,
    nameSize: 20,
    nameSpacing: 4,
    night: false,
  );

  static const all = [
    Look(0, 'Paper Notes', 'The kraft desk, taped notes, a rubber stamp.', null),
    Look(1, 'Velvet Noir', 'Candlelight on oxblood and gold leaf. Deeper after midnight.', velvet),
    Look(2, 'Neon Rain', 'Wet streets at night, magenta and cyan in the rain.', neon),
    Look(3, 'Golden Hour', 'A low sun, warm haze and drifting dust.', golden),
    Look(4, 'Blue Hour', 'Moonlight, slow fog and a violet horizon.', blue),
    Look(5, 'Sugar Parlour', 'Pastel stripes, lavender light, gold trim.', parlour),
  ];

  static DeskPalette? paletteFor(int id) => id <= 0 || id >= all.length ? null : all[id].palette;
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
        current.value = v.clamp(0, Looks.all.length - 1);
      }
    } catch (_) {}
  }

  static Future<void> set(int id) async {
    current.value = id.clamp(0, Looks.all.length - 1);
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
  canvas.drawRRect(r.shift(Offset(0, 5 * lift)), Paint()
    ..color = p.shadow.withValues(alpha: p.shadow.a * 0.7)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * lift));
  if (glow != null) {
    canvas.drawRRect(r.inflate(1), Paint()
      ..color = glow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 + 4 * lift));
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
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 26), [const Color(0x1FFFFFFF), const Color(0x00FFFFFF)]));
  canvas.restore();
  final rim = mine ? p.rimMine : p.rimHer;
  if (rim != null) {
    canvas.drawRRect(r.deflate(0.4), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = p.look == 2 ? 1.1 : 0.8
      ..shader = ui.Gradient.linear(Offset.zero, Offset(size.width * 0.3, size.height), [rim, rim.withValues(alpha: rim.a * 0.35)]));
  }
}

/// The header in a look: a graded band fading into the scene, with a hairline underneath.
void paintLookBar(Canvas canvas, Size s, DeskPalette p) {
  final rect = Rect.fromLTWH(0, -40, s.width, s.height + 40);
  canvas.drawRect(Rect.fromLTWH(0, s.height - 8, s.width, 22), Paint()
    ..shader = ui.Gradient.linear(Offset(0, s.height - 8), Offset(0, s.height + 14), [p.shadow.withValues(alpha: p.shadow.a * 0.5), const Color(0x00000000)]));
  canvas.drawRect(rect, Paint()
    ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [p.strip.withValues(alpha: 1), p.strip.withValues(alpha: 0.97)]));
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
      case 2:
        _neon(canvas, size, time);
      case 3:
        _golden(canvas, size, time);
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

  // Candlelight: a warm flickering key top right, an emerald shadow fill low left, smoke and gold dust in the air.
  void _velvet(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final big = math.max(s.width, s.height);
    _vgrad(c, rect, late ? const [Color(0xFF12050A), Color(0xFF0A0306), Color(0xFF040102)] : const [Color(0xFF1E0610), Color(0xFF12040A), Color(0xFF050103)], const [0, 0.55, 1]);
    final flick = 0.82 + 0.1 * math.sin(t * 2.3) + 0.06 * math.sin(t * 5.7 + 1.3) + 0.03 * math.sin(t * 13.1);
    final k = late ? 0.6 : 1.0;
    _glow(c, rect, Offset(s.width * 0.86, s.height * 0.1), big * 0.85 * (0.97 + 0.03 * flick), Color.fromRGBO(176, 22, 52, 0.42 * flick * k));
    _glow(c, rect, Offset(s.width * 0.88, s.height * 0.1), big * 0.3, Color.fromRGBO(255, 170, 90, 0.22 * flick * k));
    _glow(c, rect, Offset(s.width * -0.05, s.height * 0.6), big * 0.6, const Color(0x4014584A));
    _glow(c, rect, Offset(s.width * 0.15, s.height * 1.05), big * 0.5, Color.fromRGBO(120, 14, 36, 0.35 * k));
    // Smoke: soft veils rising and drifting.
    for (var i = 0; i < 5; i++) {
      final sp = 0.012 + _h(i, 3) * 0.01;
      final y = (1.15 - ((t * sp + _h(i, 1)) % 1.0) * 1.4) * s.height;
      final x = (_h(i, 2) + 0.06 * math.sin(t * 0.21 + i)) * s.width;
      final w = s.width * (0.5 + _h(i, 4) * 0.5);
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: w * 0.32), Paint()
        ..color = Color.fromRGBO(235, 205, 190, 0.035 + 0.02 * _h(i, 5))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 38));
    }
    // Gold dust catching the candle.
    final dust = Paint();
    for (var i = 0; i < 42; i++) {
      final sp = 0.008 + _h(i, 7) * 0.02;
      final y = (1.05 - ((t * sp + _h(i, 8)) % 1.0) * 1.1) * s.height;
      final x = (_h(i, 9) + 0.02 * math.sin(t * (0.3 + _h(i, 10)) + i)) * s.width;
      final tw = 0.5 + 0.5 * math.sin(t * (1 + _h(i, 11) * 2) + i * 1.7);
      dust.color = Color.fromRGBO(240, 200, 120, (0.15 + 0.5 * tw) * (0.4 + 0.6 * (1 - y / s.height)) * k);
      c.drawCircle(Offset(x, y), 0.6 + _h(i, 12) * 1.3, dust);
    }
    // A damask whisper: faint diagonal lattice in gold.
    final lattice = Paint()
      ..color = const Color(0x08D4AF6A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
    for (var d = -s.height; d < s.width; d += 46) {
      c.drawLine(Offset(d, 0), Offset(d + s.height, s.height), lattice);
      c.drawLine(Offset(d + s.height, 0), Offset(d, s.height), lattice);
    }
  }

  // Night street in the rain: two neon practicals, wet reflections, bokeh and falling streaks.
  void _neon(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final big = math.max(s.width, s.height);
    _vgrad(c, rect, const [Color(0xFF0A0C1C), Color(0xFF06070F), Color(0xFF030409)], const [0, 0.5, 1]);
    final buzz = (_h((t * 9).floor(), 41) < 0.06) ? 0.45 : 1.0;
    final pulse = 0.85 + 0.15 * math.sin(t * 1.4);
    _glow(c, rect, Offset(s.width * -0.05, s.height * 0.12), big * 0.75, Color.fromRGBO(255, 46, 147, 0.38 * buzz * pulse));
    _glow(c, rect, Offset(s.width * 1.05, s.height * 0.5), big * 0.7, Color.fromRGBO(30, 220, 235, 0.28 * (1.1 - pulse * 0.2)));
    _glow(c, rect, Offset(s.width * 0.5, s.height * 1.08), big * 0.55, const Color(0x447A2EFF));
    // Wet street: long vertical smears of the lights below.
    for (var i = 0; i < 9; i++) {
      final x = _h(i, 20) * s.width;
      final cyan = i.isEven;
      final a = 0.06 + 0.05 * math.sin(t * 0.8 + i);
      c.drawRect(Rect.fromLTWH(x, s.height * 0.62, 6 + _h(i, 21) * 18, s.height * 0.4), Paint()
        ..shader = ui.Gradient.linear(Offset(0, s.height * 0.62), Offset(0, s.height), [
          (cyan ? const Color(0xFF2BE3EA) : const Color(0xFFFF3EA5)).withValues(alpha: 0),
          (cyan ? const Color(0xFF2BE3EA) : const Color(0xFFFF3EA5)).withValues(alpha: a),
        ])
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }
    // Bokeh: out-of-focus lights drifting very slowly.
    for (var i = 0; i < 16; i++) {
      final x = ((_h(i, 30) + t * 0.004 * (_h(i, 31) - 0.5)) % 1.0) * s.width;
      final y = _h(i, 32) * s.height;
      final r = 10 + _h(i, 33) * 34;
      final col = [const Color(0xFFFF3EA5), const Color(0xFF2BE3EA), const Color(0xFF9B6BFF), const Color(0xFFFFB86B)][i % 4];
      final a = 0.06 + 0.06 * (0.5 + 0.5 * math.sin(t * 0.5 + i));
      c.drawCircle(Offset(x, y), r, Paint()
        ..color = col.withValues(alpha: a)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.25));
    }
    // Rain: fast thin streaks, slightly slanted.
    final rain = Paint()
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round;
    const slant = 0.18;
    for (var i = 0; i < 110; i++) {
      final speed = 700 + _h(i, 40) * 500;
      final len = 12 + _h(i, 42) * 22;
      final span = s.height + 80;
      final y = ((t * speed + _h(i, 43) * span) % span) - 40;
      final x = _h(i, 44) * (s.width + 60) - 30 + (y * slant);
      rain.color = Color.fromRGBO(190, 230, 255, 0.10 + 0.16 * _h(i, 45));
      c.drawLine(Offset(x, y), Offset(x - len * slant, y - len), rain);
    }
  }

  // Magic hour: the sun just above frame right, god rays, an anamorphic streak, ghosts and floating dust.
  void _golden(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final big = math.max(s.width, s.height);
    _vgrad(c, rect, const [Color(0xFFFCE3B4), Color(0xFFF6C58E), Color(0xFFEEA88A), Color(0xFFD98B7A)], const [0, 0.4, 0.8, 1]);
    final sun = Offset(s.width * 0.84, math.max(s.height * 0.13, 118));
    _glow(c, rect, sun, big * 1.0, const Color(0x88FFD28A));
    _glow(c, rect, sun, big * 0.32, const Color(0xAAFFE0A0));
    // The sun itself, burnt out to white with a bloom, the way film clips a light source.
    c.drawCircle(sun, 46, Paint()
      ..color = const Color(0xCCFFF8E6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22));
    c.drawCircle(sun, 22, Paint()
      ..color = const Color(0xFFFFFDF6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    // God rays fanning down-left, swaying a touch.
    final sway = 0.04 * math.sin(t * 0.15);
    for (var i = 0; i < 8; i++) {
      final a0 = math.pi * 0.52 + i * 0.12 + sway + _h(i, 50) * 0.05;
      final w = 0.025 + _h(i, 51) * 0.04;
      final path = Path()
        ..moveTo(sun.dx, sun.dy)
        ..lineTo(sun.dx + math.cos(a0 - w) * big * 1.6, sun.dy + math.sin(a0 - w) * big * 1.6)
        ..lineTo(sun.dx + math.cos(a0 + w) * big * 1.6, sun.dy + math.sin(a0 + w) * big * 1.6)
        ..close();
      final a = 0.13 + 0.07 * math.sin(t * 0.3 + i * 1.3);
      c.drawPath(path, Paint()
        ..shader = ui.Gradient.radial(sun, big * 1.2, [Color.fromRGBO(255, 246, 220, a), const Color(0x00FFF6DC)])
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    }
    // Anamorphic streak through the sun.
    c.drawOval(Rect.fromCenter(center: sun, width: s.width * 1.6, height: 7), Paint()
      ..color = const Color(0x8CFFF0D0)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    // Lens ghosts on the line through the centre.
    final centre = s.center(Offset.zero);
    for (var i = 1; i <= 3; i++) {
      final f = 0.55 + i * 0.35;
      final at = Offset.lerp(sun, centre, f)!;
      c.drawCircle(at, 14.0 + i * 12, Paint()
        ..color = [const Color(0x33FFB070), const Color(0x26B0FFE0), const Color(0x2EFF9AB0)][i - 1]
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    }
    // A warm field haze along the bottom.
    _vgrad(c, Rect.fromLTWH(0, s.height * 0.72, s.width, s.height * 0.28), const [Color(0x00C8773E), Color(0x33B8622F)]);
    // Dust motes in the backlight.
    final mote = Paint();
    for (var i = 0; i < 46; i++) {
      final x = ((_h(i, 60) + t * 0.006 * (_h(i, 61) - 0.3)) % 1.0) * s.width + 6 * math.sin(t * 0.7 + i);
      final y = ((_h(i, 62) - t * 0.004 * _h(i, 63)) % 1.0) * s.height + 5 * math.cos(t * 0.5 + i * 2);
      final near = 1 - (Offset(x, y) - sun).distance / big;
      final tw = 0.5 + 0.5 * math.sin(t * (0.8 + _h(i, 64)) + i);
      mote.color = Color.fromRGBO(255, 248, 225, (0.2 + 0.6 * tw) * near.clamp(0.15, 1));
      mote.maskFilter = _h(i, 65) > 0.7 ? const MaskFilter.blur(BlurStyle.normal, 1.6) : null;
      c.drawCircle(Offset(x, y), 0.7 + _h(i, 66) * (_h(i, 65) > 0.7 ? 2.6 : 1.2), mote);
    }
  }

  // Moonlight: cobalt to teal with a violet horizon, a haloed moon, stars and drifting fog.
  void _blue(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final big = math.max(s.width, s.height);
    _vgrad(c, rect, const [Color(0xFF070F2A), Color(0xFF0C1F45), Color(0xFF14325A), Color(0xFF2A2858)], const [0, 0.45, 0.8, 1]);
    _glow(c, rect, Offset(s.width * 0.5, s.height * 1.12), big * 0.7, const Color(0x55B04A8C));
    final moon = Offset(s.width * 0.8, math.max(s.height * 0.16, 132));
    _glow(c, rect, moon, big * 0.55, const Color(0x335F9BFF));
    _glow(c, rect, moon, 90, const Color(0x55BFD8FF));
    c.drawCircle(moon, 17, Paint()..shader = ui.Gradient.radial(moon - const Offset(4, 4), 22, [const Color(0xFFF4F8FF), const Color(0xFFC9DAF5)]));
    c.drawCircle(moon + const Offset(5, -2), 3.2, Paint()..color = const Color(0x22506A9A));
    c.drawCircle(moon + const Offset(-6, 5), 2.2, Paint()..color = const Color(0x1A506A9A));
    // Stars.
    final star = Paint();
    for (var i = 0; i < 70; i++) {
      final x = _h(i, 70) * s.width;
      final y = _h(i, 71) * s.height * 0.75;
      final tw = 0.5 + 0.5 * math.sin(t * (0.6 + _h(i, 72) * 2.2) + i * 2.1);
      star.color = Color.fromRGBO(220, 235, 255, (0.12 + 0.6 * tw) * (1 - y / (s.height * 0.8)));
      c.drawCircle(Offset(x, y), 0.4 + _h(i, 73) * 0.9, star);
    }
    // Fog banks crossing slowly.
    for (var i = 0; i < 4; i++) {
      final w = s.width * (0.9 + _h(i, 80) * 0.8);
      final x = ((_h(i, 81) + t * (0.006 + _h(i, 82) * 0.006)) % 1.6 - 0.3) * s.width;
      final y = s.height * (0.35 + i * 0.18);
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: w, height: 90 + _h(i, 83) * 80), Paint()
        ..color = Color.fromRGBO(168, 200, 255, 0.05 + 0.03 * _h(i, 84))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40));
    }
  }

  // A pastel confection: striped wallpaper, a lavender wash from above, a centred spotlight, gold framing, sugar.
  void _parlour(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final big = math.max(s.width, s.height);
    c.drawRect(rect, Paint()..color = const Color(0xFFF5C6D1));
    final stripe = Paint()..color = const Color(0xFFF0B6C5);
    for (var x = 0.0; x < s.width; x += 36) {
      c.drawRect(Rect.fromLTWH(x, 0, 14, s.height), stripe);
    }
    _vgrad(c, rect, const [Color(0x88C8B4EC), Color(0x22E6C8F0), Color(0x00FFFFFF), Color(0x33D98AA2)], const [0, 0.35, 0.7, 1]);
    final breathe = 0.9 + 0.1 * math.sin(t * 0.6);
    _glow(c, rect, Offset(s.width * 0.5, s.height * 0.42), big * 0.55 * breathe, const Color(0x66FFF6F0));
    // Gold double frame, perfectly centred.
    final frame = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x99C9A15A)
      ..strokeWidth = 1.2;
    final inset = math.min(14.0, s.shortestSide * 0.03);
    c.drawRRect(RRect.fromRectAndRadius(rect.deflate(inset), const Radius.circular(18)), frame);
    c.drawRRect(RRect.fromRectAndRadius(rect.deflate(inset + 5), const Radius.circular(14)), frame..strokeWidth = 0.6);
    // Sugar sparkles rising slowly.
    final sugar = Paint();
    for (var i = 0; i < 34; i++) {
      final x = _h(i, 90) * s.width + 8 * math.sin(t * 0.4 + i);
      final y = (1.05 - ((t * (0.01 + _h(i, 91) * 0.012) + _h(i, 92)) % 1.0) * 1.1) * s.height;
      final tw = 0.5 + 0.5 * math.sin(t * (1.2 + _h(i, 93)) + i);
      sugar.color = Color.fromRGBO(255, 255, 255, 0.25 + 0.55 * tw);
      final r = 0.8 + _h(i, 94) * 1.6;
      if (i % 5 == 0) {
        // A little four-point twinkle.
        final pth = Path()
          ..moveTo(x, y - r * 2.6)
          ..quadraticBezierTo(x, y, x + r * 2.6, y)
          ..quadraticBezierTo(x, y, x, y + r * 2.6)
          ..quadraticBezierTo(x, y, x - r * 2.6, y)
          ..quadraticBezierTo(x, y, x, y - r * 2.6);
        c.drawPath(pth, sugar);
      } else {
        c.drawCircle(Offset(x, y), r, sugar);
      }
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
      2 => const Color(0x99000000),
      3 => const Color(0x4D7A3412),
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
        ..color = Color.fromRGBO(0, 0, 0, p.night ? 0.06 : 0.07));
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
