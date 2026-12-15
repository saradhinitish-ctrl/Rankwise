import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../theme.dart';
import '../widgets/keycap.dart' show springOf;
import 'looks.dart';

// The Room's materials: a kraft board, torn paper notes, washi tape, date-stamp ink, die-cut stickers and a rubber
// stamp. Everything comes from seeded noise, so each note is a little different but never changes between launches.

/// A [Curve] that follows a motion token's spring from 0 to 1 (5.7), overshoot included.
/// Use [duration] for the controller so the curve ends exactly when the spring settles.
class SpringCurve extends Curve {
  SpringCurve(this.spring)
      : _sim = SpringSimulation(springOf(spring), 0, 1, 0),
        _t = _settle(spring);
  final Spring spring;
  final SpringSimulation _sim;
  final double _t;

  static final Map<Spring, double> _cache = {};
  static double _settle(Spring s) => _cache.putIfAbsent(s, () {
        final sim = SpringSimulation(springOf(s), 0, 1, 0, tolerance: const Tolerance(distance: 0.002, velocity: 0.03));
        var t = 0.0;
        while (!sim.isDone(t) && t < 3) {
          t += 1 / 240;
        }
        return math.max(t, s.duration);
      });

  Duration get duration => Duration(microseconds: (_t * 1e6).round());

  @override
  double transformInternal(double t) => _sim.x(t * _t);
}

/// A stable small number from a string.
int seedOf(String s) => s.codeUnits.fold<int>(17, (a, c) => (a * 31 + c) & 0x7fffffff);

/// A fixed tilt for a note, about −1.3° … +1.3°, from its id.
double tiltOf(String id) => ((((seedOf(id) * 7919) % 9) - 4) * 0.32) * math.pi / 180;

/// The four texture tiles, rendered by tools/make_desk_textures.js from the same filters as the approved mockup.
class DeskTextures {
  static ui.Image? board, tooth, flecks, ink;
  static Future<void> load([AssetBundle? bundle]) async {
    if (board != null) return;
    Future<ui.Image> one(String n) async {
      final data = await (bundle ?? rootBundle).load('assets/desk/$n.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      return (await codec.getNextFrame()).image;
    }

    tooth = await one('tooth');
    flecks = await one('flecks');
    ink = await one('ink');
    board = await one('board');
  }

  static Paint tile(ui.Image img, {double opacity = 1, BlendMode mode = BlendMode.srcOver, Offset shift = Offset.zero, ColorFilter? filter}) => Paint()
    ..shader = ImageShader(img, TileMode.repeated, TileMode.repeated, (Matrix4.identity()..translateByDouble(shift.dx, shift.dy, 0, 1)).storage)
    ..blendMode = mode
    ..colorFilter = filter
    ..color = Color.fromRGBO(0, 0, 0, opacity);
}

/// The Room's own colours: Day (a kraft desk by a window) and Night (the same desk under a lamp).
@immutable
class DeskPalette {
  const DeskPalette({
    required this.board,
    required this.strip,
    required this.her,
    required this.herInk,
    required this.mine,
    required this.mineInk,
    required this.edge,
    required this.mineEdge,
    required this.shadow,
    required this.stampOnHer,
    required this.stampOnMine,
    required this.rust,
    required this.tape,
    required this.tapeOnDark,
    required this.dateTape,
    required this.script,
    required this.pencil,
    required this.icon,
    required this.ink,
    required this.glow,
    required this.night,
    this.look = 0,
    this.herTo,
    this.mineTo,
    this.rimHer,
    this.rimMine,
    this.glowHer,
    this.glowMine,
    this.radius = 3,
    this.hairline,
    this.link = const Color(0xFF8A3B22),
    this.linkOnMine = const Color(0xFFE9C98F),
    this.mark = const Color(0xA6F2CF63),
    this.readTick = const Color(0xFFF2D9A8),
    this.sendFill,
    this.sendInk = const Color(0xFFF6ECDC),
    this.bookFont = 'Newsreader',
    this.penFont = 'NanumPen',
    this.stampFont = 'CourierPrime',
    this.nameFont = 'Newsreader',
    this.textSize = 16.5,
    this.penScale = 1,
    this.bookWeight = 400,
    this.nameWeight = 500,
    this.nameSize = 25,
    this.nameSpacing = -0.3,
    this.nameItalic = false,
    this.penItalic = false,
    this.stampSpacing = 0.6,
    this.stampWeight = 700,
    this.stampItalic = false,
    this.dateInk,
    this.dateCaps = false,
    this.labelFont,
    this.bookVariations = const [],
  });
  final Color board, strip, her, herInk, mine, mineInk, edge, mineEdge, shadow, stampOnHer, stampOnMine, rust, tape, tapeOnDark, dateTape, script, pencil, icon, ink, glow;
  final bool night;

  /// Which look this is (see looks.dart); 0 is the paper desk, the only one with tape, tilt and torn edges.
  final int look;
  bool get paper => look == 0;

  /// Looks other than paper: a second face colour for a soft top-to-bottom grade, a hairline rim and a coloured glow.
  final Color? herTo, mineTo, rimHer, rimMine, glowHer, glowMine, hairline, sendFill;
  final double radius;
  final Color link, linkOnMine, mark, readTick, sendInk;
  final String bookFont, penFont, stampFont, nameFont;
  final double textSize, penScale, bookWeight, nameWeight, nameSize, nameSpacing, stampSpacing, stampWeight;
  final bool nameItalic, penItalic, stampItalic;

  /// The day label's ink in a look (null: the paper desk's own).
  final Color? dateInk;

  /// Day labels in spaced capitals (Blue Hour's clock face).
  final bool dateCaps;

  /// A face for small labels (day labels, the header's status line); null: the pen face.
  final String? labelFont;
  final List<FontVariation> bookVariations;

  static const day = DeskPalette(
    board: Color(0xFFE9DFCD),
    strip: Color(0xFFF8F2E6),
    her: Color(0xFFFBF7EE),
    herInk: Color(0xFF2A241E),
    mine: Color(0xFF2C3442),
    mineInk: Color(0xFFEFE6D6),
    edge: Color(0x2E5A3C1E),
    mineEdge: Color(0xFF161B24),
    shadow: Color(0x473C2814),
    stampOnHer: Color(0xFFA24A30),
    stampOnMine: Color(0xFFD8C29A),
    rust: Color(0xFFA9452C),
    tape: Color(0x9ED6BE8C),
    tapeOnDark: Color(0xC7E8D6AA),
    dateTape: Color(0xADB0C4B2),
    script: Color(0xFF8B6A45),
    pencil: Color(0xFF7D6A55),
    icon: Color(0xFF5B4C3E),
    ink: Color(0xFF2A241E),
    glow: Color(0x33C8965A),
    night: false,
  );

  static const nightDesk = DeskPalette(
    board: Color(0xFF201C18),
    strip: Color(0xFF39322A),
    her: Color(0xFFE7DECD),
    herInk: Color(0xFF241E19),
    mine: Color(0xFF3B4A63),
    mineInk: Color(0xFFF1E8D8),
    edge: Color(0x80000000),
    mineEdge: Color(0xFF1E2532),
    shadow: Color(0xA6000000),
    stampOnHer: Color(0xFF9C4329),
    stampOnMine: Color(0xFFE0CDA6),
    rust: Color(0xFFB9533A),
    tape: Color(0x9EC9AE78),
    tapeOnDark: Color(0xA6D9C597),
    dateTape: Color(0x998FA894),
    script: Color(0xFFC9A97E),
    pencil: Color(0xFFB4A48D),
    icon: Color(0xFFBFAE98),
    ink: Color(0xFFEDE3D2),
    glow: Color(0x30F5C98A),
    night: true,
  );

  static DeskPalette of(BuildContext context) => LookScope.paletteOf(context) ?? (context.rw.night ? nightDesk : day);
}

/// The Room's type: a book face for what you write, a pen script in the margins, a date stamp for times.
class DeskType {
  DeskType(this.scale, this.p);
  final double scale;
  final DeskPalette p;
  static const book = 'Newsreader', pen = 'NanumPen', stamp = 'CourierPrime';
  static const _fallback = ['Inter', 'Apple Color Emoji', 'Noto Color Emoji'];

  FontWeight _w(double w) => FontWeight.values[((w / 100).round() - 1).clamp(0, 8)];
  List<FontVariation> get _bookVar => p.paper ? const [] : [FontVariation('wght', p.bookWeight), ...p.bookVariations];

  TextStyle get text => TextStyle(
      fontFamily: p.bookFont, fontFamilyFallback: _fallback, fontSize: p.textSize * scale, height: 22 / 16.5, color: p.herInk,
      fontWeight: _w(p.bookWeight), fontVariations: _bookVar);
  TextStyle get name => TextStyle(
      fontFamily: p.nameFont, fontSize: p.nameSize, height: 1.0, fontWeight: _w(p.nameWeight), fontStyle: p.nameItalic ? FontStyle.italic : FontStyle.normal,
      fontVariations: [FontVariation('wght', p.nameWeight), ...p.bookVariations], letterSpacing: p.nameSpacing, color: p.ink);
  TextStyle get script => TextStyle(
      fontFamily: p.penFont, fontFamilyFallback: _fallback, fontSize: 21 * scale * p.penScale, height: 1.0, color: p.script,
      fontStyle: p.penItalic ? FontStyle.italic : FontStyle.normal);

  /// A size meant for the pen hand, adjusted for this look's margin face (a script face reads smaller than a mono one).
  double penAt(double size) => size * p.penScale;
  TextStyle get stampT => TextStyle(
      fontFamily: p.stampFont, fontSize: 11.5, height: 1.2, fontWeight: _w(p.stampWeight), fontVariations: p.paper ? const [] : [FontVariation('wght', p.stampWeight)],
      letterSpacing: p.stampSpacing, fontStyle: p.stampItalic ? FontStyle.italic : FontStyle.normal, fontFeatures: const [FontFeature.tabularFigures()]);
  TextStyle get small => TextStyle(
      fontFamily: p.bookFont, fontFamilyFallback: _fallback, fontSize: (p.textSize - 2) * scale, height: 1.3, color: p.ink,
      fontWeight: _w(p.bookWeight), fontVariations: _bookVar);
  /// Colour emoji, even where the book face has its own black-and-white glyph (☀, ❤).
  TextStyle get emoji => const TextStyle(fontFamily: 'Apple Color Emoji', fontFamilyFallback: ['Noto Color Emoji'], height: 1.1);
  TextStyle get italic => TextStyle(
      fontFamily: p.bookFont, fontFamilyFallback: _fallback, fontStyle: FontStyle.italic, fontSize: p.textSize * scale, height: 22 / 16.5, color: p.ink,
      fontWeight: _w(p.bookWeight), fontVariations: _bookVar);
}

bool _emojiChar(String c) => c.runes.any((r) => r == 0xFE0F || r >= 0x1F000 || (r >= 0x2600 && r <= 0x27BF) || (r >= 0x2B00 && r <= 0x2BFF));

/// Splits plain text spans so emoji draw in the colour emoji face; the plain text stays the same.
List<InlineSpan> colourEmoji(List<InlineSpan> spans, TextStyle emoji) {
  final out = <InlineSpan>[];
  for (final s in spans) {
    if (s is! TextSpan || s.text == null || s.children != null || !s.text!.characters.any(_emojiChar)) {
      out.add(s);
      continue;
    }
    final buf = StringBuffer();
    void flush() {
      if (buf.isEmpty) return;
      out.add(TextSpan(text: buf.toString(), style: s.style, recognizer: s.recognizer, mouseCursor: s.mouseCursor));
      buf.clear();
    }

    for (final c in s.text!.characters) {
      if (_emojiChar(c)) {
        flush();
        out.add(TextSpan(text: c, style: (s.style ?? const TextStyle()).merge(emoji), recognizer: s.recognizer));
      } else {
        buf.write(c);
      }
    }
    flush();
  }
  return out;
}

extension DeskContext on BuildContext {
  DeskPalette get desk => DeskPalette.of(this);
  DeskType get deskType => DeskType(rw.textScale, DeskPalette.of(this));
}

// ------------------------------------------------------------------ torn edges

double _hash(int i, int seed) {
  var h = (i * 374761393 + seed * 668265263) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
  return (h & 0xffff) / 0xffff;
}

/// Smooth 1-D value noise, roughly −1…1, with wavelength [w], plus a little fine tooth.
double _edgeNoise(double x, int seed, double w) {
  final i = (x / w).floor();
  final f = x / w - i;
  final s = f * f * (3 - 2 * f);
  final a = _hash(i, seed), b = _hash(i + 1, seed);
  final fine = _hash((x / 2.2).floor(), seed + 7) - 0.5;
  return (a + (b - a) * s) * 2 - 1 + fine * 0.5;
}

final Map<(int, int, int, int, int), Path> _paths = {};

/// A rounded rectangle whose outline wanders in and out by up to [amp], as deckled paper does.
Path deckled(Size size, int seed, {double amp = 1.7, double radius = 3, double wavelength = 9}) {
  final key = (size.width.round(), size.height.round(), seed, (amp * 10).round(), (wavelength * 10).round());
  final hit = _paths[key];
  if (hit != null) return hit;
  final base = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
  final out = Path();
  for (final m in base.computeMetrics()) {
    var first = true;
    for (var d = 0.0; d <= m.length; d += 2.5) {
      final t = m.getTangentForOffset(d)!;
      final n = Offset(t.vector.dy, -t.vector.dx);
      final p = t.position + n * (_edgeNoise(d, seed, wavelength) * amp * 0.5);
      if (first) {
        out.moveTo(p.dx, p.dy);
        first = false;
      } else {
        out.lineTo(p.dx, p.dy);
      }
    }
    out.close();
  }
  if (_paths.length > 600) _paths.clear();
  return _paths[key] = out;
}

/// A paper note: soft cast shadow, a hairline paper edge, the face, and its texture (tooth on light paper,
/// flecks in dark card). [ghost] draws only a dashed pencil outline (a removed line).
class NotePainter extends CustomPainter {
  NotePainter({required this.face, required this.seed, required this.p, this.dark = false, this.ghost = false, this.lift = 1, this.amp = 1.7, this.plain = false, this.radius = 3});
  final Color face;
  final int seed;
  final DeskPalette p;
  final bool dark, ghost, plain;
  final double lift, amp, radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (!p.paper) return paintLook(canvas, size, p, face: face, mine: dark, ghost: ghost, lift: lift, plain: plain);
    final path = deckled(size, seed, amp: plain ? 0 : amp, radius: radius);
    if (ghost) {
      final pen = Paint()
        ..color = p.pencil.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round;
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 8) {
          canvas.drawPath(m.extractPath(d, math.min(d + 4.5, m.length)), pen);
        }
      }
      return;
    }
    canvas.drawPath(path.shift(Offset(0, 4 * lift)), Paint()
      ..color = p.shadow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3.2 * lift));
    canvas.drawPath(path.shift(const Offset(0, 1)), Paint()..color = dark ? p.mineEdge : p.edge);
    canvas.drawPath(path, Paint()..color = face);
    if (plain) return;
    canvas.save();
    canvas.clipPath(path);
    final shift = Offset((seed % 97).toDouble(), (seed % 131).toDouble());
    if (dark) {
      if (DeskTextures.flecks != null) canvas.drawRect(Offset.zero & size, DeskTextures.tile(DeskTextures.flecks!, opacity: 0.8, mode: BlendMode.screen, shift: shift));
    } else if (DeskTextures.tooth != null) {
      canvas.drawRect(Offset.zero & size, DeskTextures.tile(DeskTextures.tooth!, opacity: 0.7, mode: BlendMode.multiply, shift: shift));
      // Faint laid lines, like good writing paper.
      final laid = Paint()..color = const Color(0x0A5A3C1E);
      for (var y = 5.0; y < size.height; y += 4) {
        canvas.drawRect(Rect.fromLTWH(0, y, size.width, 0.6), laid);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(NotePainter o) => o.face != face || o.seed != seed || o.p != p || o.ghost != ghost || o.lift != lift || o.plain != plain;
}

/// A piece of washi tape: translucent, faintly striped, with torn short ends.
class Tape extends StatelessWidget {
  const Tape({super.key, this.width = 34, this.height = 13, this.angle = 0, this.color, this.seed = 1, this.multiply, this.child});
  final double width, height, angle;
  final Color? color;
  final int seed;
  final bool? multiply;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    // Outside the paper desk there is no tape: a bare strip disappears and a labelled one becomes a small chip.
    if (!p.paper) return child == null ? const SizedBox.shrink() : LookChip(child: child!);
    return Transform.rotate(
      angle: angle,
      child: CustomPaint(
        painter: _TapePainter(color ?? p.tape, seed, multiply: multiply ?? !p.night),
        child: child ?? SizedBox(width: width, height: height),
      ),
    );
  }
}

class _TapePainter extends CustomPainter {
  _TapePainter(this.color, this.seed, {required this.multiply});
  final Color color;
  final int seed;
  final bool multiply;
  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()..moveTo(_hash(0, seed + 3) * 3, 0);
    path.lineTo(s.width - _hash(0, seed) * 3, 0);
    var k = 1;
    for (var y = 2.6; y < s.height; y += 2.6, k++) {
      path.lineTo(s.width - _hash(k, seed) * 3, y);
    }
    path.lineTo(s.width - _hash(k, seed) * 3, s.height);
    path.lineTo(_hash(k, seed + 3) * 3, s.height);
    for (var y = s.height - 2.6; y > 0; y -= 2.6) {
      k--;
      path.lineTo(_hash(k, seed + 3) * 3, y);
    }
    path.close();
    canvas.drawPath(path.shift(const Offset(0, 0.6)), Paint()..color = const Color(0x14000000));
    canvas.drawPath(path, Paint()
      ..color = color
      ..blendMode = multiply ? BlendMode.multiply : BlendMode.srcOver);
    canvas.save();
    canvas.clipPath(path);
    final stripe = Paint()..color = const Color(0x24FFFFFF);
    for (var x = 2.0; x < s.width; x += 6) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 2.2, s.height), stripe);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TapePainter o) => o.color != color || o.seed != seed || o.multiply != multiply;
}

/// Text pressed with a date stamper: the ink is patchy where the rubber didn't quite meet the paper.
class StampText extends StatelessWidget {
  const StampText(this.text, {super.key, required this.color, this.seed = 0, this.size});
  final String text;
  final Color color;
  final int seed;
  final double? size;
  @override
  Widget build(BuildContext context) {
    final t = Text(text, style: context.deskType.stampT.copyWith(color: color, fontSize: size, letterSpacing: size == null ? null : size! * 0.12));
    final ink = DeskTextures.ink;
    if (ink == null || context.rw.access.increaseContrast || !context.desk.paper) return t;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => ImageShader(ink, TileMode.repeated, TileMode.repeated,
          (Matrix4.identity()..translateByDouble(-(seed % 200).toDouble(), -(seed % 77).toDouble(), 0, 1)).storage),
      child: Opacity(opacity: 0.88, child: t),
    );
  }
}

/// A die-cut sticker of any child (an emoji, usually): a paper-white edge all round and a small drop shadow.
class DieCut extends StatelessWidget {
  const DieCut({super.key, required this.child, this.edge = 2.5, this.angle = 0});
  final Widget child;
  final double edge, angle;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    // In a look, a big emoji floats in the scene's light instead of being cut out of paper.
    if (!p.paper) {
      return Transform.rotate(
        angle: angle * 0.4,
        child: DecoratedBox(
          decoration: BoxDecoration(boxShadow: [BoxShadow(color: p.glowMine ?? p.shadow, blurRadius: 24, spreadRadius: -6)], shape: BoxShape.circle),
          child: child,
        ),
      );
    }
    final paper = p.night ? const Color(0xFFEDE4D3) : const Color(0xFFFFFCF6);
    Widget tinted(Color c, Offset o) => Transform.translate(
          offset: o,
          child: ColorFiltered(colorFilter: ColorFilter.mode(c, BlendMode.srcIn), child: child),
        );
    return Transform.rotate(
      angle: angle,
      child: Stack(clipBehavior: Clip.none, children: [
        ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 1.6, sigmaY: 1.6), child: tinted(p.shadow, Offset(0, edge + 1.2))),
        for (var k = 0; k < 12; k++) tinted(paper, Offset(math.cos(k * math.pi / 6) * edge, math.sin(k * math.pi / 6) * edge)),
        child,
      ]),
    );
  }
}

/// The send stamp: a rust rubber stamp with a carved arrow, inked unevenly. When there is nothing to send it
/// rests faded. Pressing pushes it into the paper and lifts its shadow.
class RubberStamp extends StatefulWidget {
  const RubberStamp({super.key, required this.onPressed, required this.inked, required this.icon, required this.semanticLabel, this.size = 52});
  final VoidCallback? onPressed;
  final bool inked;
  final IconData icon;
  final String semanticLabel;
  final double size;
  @override
  State<RubberStamp> createState() => _RubberStampState();
}

class _RubberStampState extends State<RubberStamp> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final still = context.rw.access.reduceMotion;
    final release = SpringCurve(Motion.release);
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => down = true),
        onTapCancel: () => setState(() => down = false),
        onTapUp: (_) => setState(() => down = false),
        onTap: widget.onPressed == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                widget.onPressed!();
              },
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: down && !still ? 0.88 : 1),
          duration: down ? const Duration(milliseconds: 80) : release.duration,
          curve: down ? Curves.easeOut : release,
          builder: (c, s, child) => Transform.scale(scale: s, child: child),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: widget.inked ? 1 : (p.paper ? 0.62 : 0.82),
            child: Transform.rotate(
              angle: p.paper ? -9 * math.pi / 180 : 0,
              child: SizedBox.square(
                dimension: widget.size,
                child: CustomPaint(painter: p.paper ? _StampPainter(p.rust, const Color(0xFFF6ECDC), widget.icon, down) : LookSendPainter(p, widget.icon, down)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StampPainter extends CustomPainter {
  _StampPainter(this.ink, this.paper, this.icon, this.down);
  final Color ink, paper;
  final IconData icon;
  final bool down;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    if (!down) canvas.drawCircle(c + const Offset(0, 3.5), r - 2, Paint()..color = const Color(0x4D000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5));
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawCircle(c, r - 1, Paint()..color = ink);
    canvas.drawCircle(c, r * 0.73, Paint()
      ..color = paper
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5);
    final tp = TextPainter(
      text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: r * 0.95, color: paper)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
    if (DeskTextures.ink != null) canvas.drawRect(Offset.zero & size, DeskTextures.tile(DeskTextures.ink!, mode: BlendMode.dstIn, shift: const Offset(31, 17)));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StampPainter o) => o.down != down || o.icon != icon || o.ink != ink;
}

/// The header: a strip of cream paper laid over the board, torn along its bottom edge.
class TornStrip extends StatelessWidget {
  const TornStrip({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _StripPainter(context.desk), child: child);
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.p);
  final DeskPalette p;
  @override
  void paint(Canvas canvas, Size s) {
    if (!p.paper) return paintLookBar(canvas, s, p);
    final path = Path()..moveTo(-4, -40);
    path.lineTo(s.width + 4, -40);
    for (var x = s.width + 4; x >= -4; x -= 2.2) {
      path.lineTo(x, s.height - 4 + _edgeNoise(x, 11, 7) * 3.2);
    }
    path.close();
    canvas.drawPath(path.shift(const Offset(0, 3)), Paint()
      ..color = p.shadow
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5));
    canvas.drawPath(path, Paint()..color = p.strip);
    if (DeskTextures.tooth != null) {
      canvas.save();
      canvas.clipPath(path);
      canvas.drawRect(Rect.fromLTWH(0, -40, s.width, s.height + 40),
          DeskTextures.tile(DeskTextures.tooth!, opacity: p.night ? 0.35 : 0.75, mode: p.night ? BlendMode.screen : BlendMode.multiply));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_StripPainter o) => o.p != p;
}

/// The composer's slip of paper: cream, torn at the ends, with a pencil line to write on.
class PaperSlip extends StatelessWidget {
  const PaperSlip({super.key, required this.child, this.seed = 5});
  final Widget child;
  final int seed;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return CustomPaint(
      painter: _SlipPainter(p, seed),
      child: child,
    );
  }
}

class _SlipPainter extends CustomPainter {
  _SlipPainter(this.p, this.seed);
  final DeskPalette p;
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    if (!p.paper) return paintLookField(canvas, size, p);
    NotePainter(face: p.strip, seed: seed, p: p, amp: 2.6, lift: 1.1).paint(canvas, size);
    final y = size.height - 14;
    final line = Path();
    for (var x = 14.0; x <= size.width - 14; x += 3) {
      final yy = y + _edgeNoise(x, seed + 2, 50) * 0.6;
      x == 14 ? line.moveTo(x, yy) : line.lineTo(x, yy);
    }
    canvas.drawPath(line, Paint()
      ..color = p.pencil.withValues(alpha: 0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_SlipPainter o) => o.p != p;
}

/// The desk under everything: kraft board, the light falling on it, fibres, and one faint old coffee ring.
class DeskBoard extends StatelessWidget {
  const DeskBoard({super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    if (!p.paper) return LookBackdrop(palette: p);
    return RepaintBoundary(child: CustomPaint(painter: _BoardPainter(p, context.rw.access.increaseContrast), size: Size.infinite));
  }
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.p, this.plain);
  final DeskPalette p;
  final bool plain;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = p.board);
    if (plain) return;
    final big = math.max(size.width, size.height);
    void light(Offset c, double r, Color col) => canvas.drawRect(rect, Paint()..shader = ui.Gradient.radial(c, r, [col, col.withValues(alpha: 0)]));
    light(Offset(size.width * 0.95, size.height * 0.08), big * 0.5, p.glow);
    light(Offset(size.width * 0.02, size.height * 0.72), big * 0.4, p.night ? const Color(0x1A000000) : const Color(0x1F96785A));
    final board = DeskTextures.board;
    if (board != null) {
      canvas.drawRect(
          rect,
          p.night
              ? DeskTextures.tile(board, opacity: 0.25, mode: BlendMode.screen, filter: const ColorFilter.matrix([
                  -0.6, 0, 0, 0, 150, //
                  0, -0.6, 0, 0, 130,
                  0, 0, -0.6, 0, 105,
                  0, 0, 0, 1, 0,
                ]))
              : DeskTextures.tile(board, opacity: 0.85, mode: BlendMode.multiply));
    }
    final ring = Offset(size.width * 0.13, size.height * 0.56);
    canvas.drawCircle(ring, 50, Paint()
      ..color = (p.night ? const Color(0xFFE6D2B4) : const Color(0xFF785028)).withValues(alpha: p.night ? 0.04 : 0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));
  }

  @override
  bool shouldRepaint(_BoardPainter o) => o.p != p || o.plain != plain;
}

/// "writing" with a pencil line that draws itself, lifts, and draws again (the typing indicator).
class PencilWriting extends StatefulWidget {
  const PencilWriting({super.key});
  @override
  State<PencilWriting> createState() => _PencilWritingState();
}

class _PencilWritingState extends State<PencilWriting> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.rw.access.reduceMotion) {
      c.value = 0.7;
      c.stop();
    } else if (!c.isAnimating) {
      c.repeat();
    }
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.deskType;
    final p = context.desk;
    // In a look: breath on glass. A patch of fog swells and fades where their note will land, three lights inside.
    if (!p.paper) return AnimatedBuilder(animation: c, builder: (_, _) => CustomPaint(size: const Size(78, 34), painter: LookBreathPainter(p, c.value)));
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
      Text('writing', style: t.script.copyWith(color: p.pencil)),
      const SizedBox(width: 8),
      AnimatedBuilder(
        animation: c,
        builder: (_, _) => CustomPaint(size: const Size(46, 14), painter: _ScribblePainter(c.value, p.pencil)),
      ),
    ]);
  }
}

class _ScribblePainter extends CustomPainter {
  _ScribblePainter(this.t, this.color);
  final double t;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final draw = (t / 0.7).clamp(0.0, 1.0);
    final fade = t < 0.85 ? 1.0 : 1 - (t - 0.85) / 0.15;
    final path = Path()
      ..moveTo(2, 9)
      ..cubicTo(7, 2, 10, 14, 15, 8)
      ..cubicTo(20, 2, 22, 13, 27, 7)
      ..cubicTo(32, 2, 34, 11, 40, 7);
    final paint = Paint()
      ..color = color.withValues(alpha: 0.85 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final m in path.computeMetrics()) {
      final end = m.length * Curves.easeInOut.transform(draw);
      canvas.drawPath(m.extractPath(0, end), paint);
      final tip = m.getTangentForOffset(end)?.position;
      if (tip != null && draw < 1) canvas.drawLine(tip, tip + const Offset(5, -5), Paint()..color = color.withValues(alpha: 0.7)..strokeWidth = 2.4..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(_ScribblePainter o) => o.t != t || o.color != color;
}

/// A line ruled by hand in pencil (the unread divider), slightly wavy.
class PencilRule extends StatelessWidget {
  const PencilRule({super.key, required this.color, this.seed = 1});
  final Color color;
  final int seed;
  @override
  Widget build(BuildContext context) => SizedBox(height: 6, child: CustomPaint(painter: _RulePainter(color, seed), size: const Size(double.infinity, 6)));
}

class _RulePainter extends CustomPainter {
  _RulePainter(this.color, this.seed);
  final Color color;
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var x = 0.0; x <= size.width; x += 3) {
      final y = size.height / 2 + _edgeNoise(x, seed, 40) * 0.9;
      x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(path, Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_RulePainter o) => o.color != color;
}

/// The other person's picture: a small polaroid taped to the header strip, holding their initial.
class Polaroid extends StatelessWidget {
  const Polaroid({super.key, required this.initial});
  final String initial;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    if (!p.paper) return LookMonogram(initial: initial);
    return Transform.rotate(
      angle: -4.5 * math.pi / 180,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
        CustomPaint(
          painter: NotePainter(face: const Color(0xFFFDFBF6), seed: 3, p: p, amp: 0.6, radius: 1),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFC9A07C), Color(0xFF7D5A42)]),
              ),
              child: Text(initial, style: context.deskType.name.copyWith(fontSize: 22, color: const Color(0xFFF6ECDC))),
            ),
          ),
        ),
        Positioned(top: -6, child: Tape(width: 26, height: 10, angle: 0.08, seed: 9, color: p.tape)),
      ]),
    );
  }
}
