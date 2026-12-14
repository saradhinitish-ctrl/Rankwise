import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme.dart';

/// The practice-book texture tiles (assets/book, made by tools/make_book_textures.js), decoded once and shared.
class BookTextures {
  static ui.Image? tooth, mottle, weave, bite;
  static bool get ready => tooth != null;

  static Future<void> load([AssetBundle? bundle]) async {
    if (ready) return;
    Future<ui.Image> one(String n) async {
      final data = await (bundle ?? rootBundle).load('assets/book/$n.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      return (await codec.getNextFrame()).image;
    }

    mottle = await one('mottle');
    weave = await one('weave');
    bite = await one('bite');
    tooth = await one('tooth');
  }

  static Paint tile(ui.Image image, {required BlendMode blend, required double opacity, double scale = 1}) => Paint()
    ..shader = ImageShader(image, TileMode.repeated, TileMode.repeated, (Matrix4.identity()..scaleByDouble(scale, scale, 1, 1)).storage)
    ..blendMode = blend
    ..color = Color.fromRGBO(0, 0, 0, opacity);
}

/// Bottle-green book cloth: the cover the sidebar is made of. Raking light from the top left, woven threads,
/// a darker band where the cover turns over the board at its right edge.
class ClothPanel extends StatelessWidget {
  const ClothPanel({super.key, this.child, this.spine = true});
  final Widget? child;
  final bool spine;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _ClothPainter(rw.p.cloth, rw.p.clothDeep, rw.access.increaseContrast ? null : BookTextures.weave,
            rw.access.increaseContrast ? null : BookTextures.mottle, spine),
        child: child,
      ),
    );
  }
}

class _ClothPainter extends CustomPainter {
  _ClothPainter(this.cloth, this.deep, this.weave, this.mottle, this.spine);
  final Color cloth, deep;
  final ui.Image? weave, mottle;
  final bool spine;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final lit = Color.lerp(cloth, const Color(0xFFFFFFFF), 0.07)!;
    canvas.drawRect(rect, Paint()
      ..shader = RadialGradient(center: const Alignment(-0.4, -1.1), radius: 1.6, colors: [lit, cloth, deep], stops: const [0, 0.55, 1])
          .createShader(rect));
    if (weave != null) canvas.drawRect(rect, BookTextures.tile(weave!, blend: BlendMode.overlay, opacity: 0.55));
    if (mottle != null) canvas.drawRect(rect, BookTextures.tile(mottle!, blend: BlendMode.multiply, opacity: 0.45));
    if (spine) {
      final edge = Rect.fromLTWH(size.width - 22, 0, 22, size.height);
      canvas.drawRect(edge, Paint()
        ..shader = const LinearGradient(colors: [Color(0x00000000), Color(0x66000000)]).createShader(edge));
    }
  }

  @override
  bool shouldRepaint(_ClothPainter o) => o.cloth != cloth || o.weave != weave || o.spine != spine;
}

/// Gold foil stamped into cloth: a raking-light gradient through the letters, a dark bevel above and a faint
/// highlight below, as if pressed in.
class FoilText extends StatelessWidget {
  const FoilText(this.text, {super.key, required this.style, this.maxLines = 1});
  final String text;
  final TextStyle style;
  final int maxLines;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        begin: const Alignment(-1, -0.4),
        end: const Alignment(1, 0.4),
        colors: p.foilRamp,
        stops: const [0, 0.25, 0.5, 0.72, 1],
      ).createShader(r),
      child: Text(text, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style.copyWith(
        color: p.foil,
        shadows: const [Shadow(color: Color(0x73000000), offset: Offset(0, -1)), Shadow(color: Color(0x14FFFFFF), offset: Offset(0, 1))],
      )),
    );
  }
}

/// Text blind-debossed into cloth: the cloth's own colour, lifted a touch, with a dark edge above and light below.
class DebossText extends StatelessWidget {
  const DebossText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(
        color: context.pal.clothInk,
        shadows: const [Shadow(color: Color(0x8C000000), offset: Offset(0, -1)), Shadow(color: Color(0x12FFFFFF), offset: Offset(0, 1))],
      ));
}

/// The silk ribbon marker hanging from the head of the book, with a swallowtail end.
class Ribbon extends StatelessWidget {
  const Ribbon({super.key, this.width = 20, this.length = 360});
  final double width, length;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width + 4, length + 4), painter: _RibbonPainter(context.rw.night ? const Color(0xFF8A3426) : const Color(0xFF9C2F1F)));
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.silk);
  final Color silk;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - 4, h = size.height - 4;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h)
      ..lineTo(w / 2, h - 10)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(path.shift(const Offset(2, 2)), Paint()
      ..color = const Color(0x59281408)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    final dark = Color.lerp(silk, const Color(0xFF000000), 0.35)!;
    final light = Color.lerp(silk, const Color(0xFFFFFFFF), 0.08)!;
    canvas.drawPath(path, Paint()
      ..shader = LinearGradient(colors: [dark, light, silk, dark], stops: const [0, 0.45, 0.7, 1]).createShader(Rect.fromLTWH(0, 0, w, h)));
    final sheen = Paint()
      ..color = const Color(0x1FFFDCC8)
      ..strokeWidth = 0.6;
    canvas.drawLine(Offset(w * 0.22, 0), Offset(w * 0.22, h - 6), sheen);
    canvas.drawLine(Offset(w * 0.78, 0), Offset(w * 0.78, h - 6), sheen);
  }

  @override
  bool shouldRepaint(_RibbonPainter o) => o.silk != silk;
}

/// A rubber stamp in red ink, slightly rotated, with the ink bitten away where the stamp did not touch.
class InkStamp extends StatelessWidget {
  const InkStamp({super.key, required this.big, required this.small, this.angle = -4, this.color});
  final String big, small;
  final double angle;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final ink = color ?? context.pal.margin;
    final box = Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 5),
      decoration: BoxDecoration(border: Border.all(color: ink, width: 2.2), borderRadius: BorderRadius.circular(3)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(big, style: TextStyle(fontFamily: RwFonts.stamp, fontWeight: FontWeight.w700, fontSize: 21, height: 1.1, letterSpacing: 3, color: ink)),
        Text(small, style: TextStyle(fontFamily: RwFonts.stamp, fontWeight: FontWeight.w700, fontSize: 12, height: 1.2, letterSpacing: 2.4, color: ink)),
      ]),
    );
    return Transform.rotate(angle: angle * math.pi / 180, child: Opacity(opacity: 0.9, child: Bitten(child: box)));
  }
}

/// Masks its child with the ink-bite tile, so flat colour reads as printed or stamped ink.
class Bitten extends StatelessWidget {
  const Bitten({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final bite = BookTextures.bite;
    if (bite == null || context.rw.access.increaseContrast) return child;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => ImageShader(bite, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage),
      child: child,
    );
  }
}

/// An answer-sheet bubble: an empty ring with a number, or shaded in with soft pencil strokes.
class PencilBubble extends StatelessWidget {
  const PencilBubble({super.key, required this.filled, this.label, this.size = 24, this.seed = 0});
  final bool filled;
  final String? label;
  final double size;
  final int seed;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BubblePainter(ring: p.inkSoft, lead: Color.lerp(p.graphite, p.ink, context.rw.night ? 0.7 : 0.25)!, filled: filled, seed: seed),
        child: filled || label == null
            ? null
            : Center(child: Text(label!, style: context.type.caption.copyWith(fontSize: size * 0.36, height: 1, color: p.inkFaint))),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.ring, required this.lead, required this.filled, required this.seed});
  final Color ring, lead;
  final bool filled;
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 0.6;
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = ring);
    if (!filled) return;
    // Hatched graphite: short parallel strokes at a hand angle, slightly uneven in weight, clipped to the ring.
    final rnd = math.Random(seed * 7919 + 17);
    final angle = (-35 + rnd.nextDouble() * 70) * math.pi / 180;
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r + 0.8)));
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    for (double y = -r - 1; y <= r + 1; y += 1.15) {
      final paint = Paint()
        ..color = lead.withValues(alpha: 0.72 + rnd.nextDouble() * 0.26)
        ..strokeWidth = 0.9 + rnd.nextDouble() * 0.6
        ..strokeCap = StrokeCap.round;
      final wobble = rnd.nextDouble() * 1.5;
      canvas.drawLine(Offset(-r - 2 + wobble, y), Offset(r + 2 - wobble, y + (rnd.nextDouble() - 0.5) * 0.8), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BubblePainter o) => o.filled != filled || o.ring != ring || o.seed != seed;
}

/// A printed double rule: a heavy line over a hairline, as under a book's running head.
class DoubleRule extends StatelessWidget {
  const DoubleRule({super.key});
  @override
  Widget build(BuildContext context) {
    final ink = context.rw.pencil;
    return SizedBox(
      height: 4,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(height: 1.5, color: ink),
        const SizedBox(height: 1.5),
        Container(height: 0.75, color: ink),
      ]),
    );
  }
}

/// Roman numerals for list items in a printed paper (i, ii, iii …).
String roman(int n) {
  const map = [(10, 'x'), (9, 'ix'), (5, 'v'), (4, 'iv'), (1, 'i')];
  var out = '';
  var v = n;
  for (final (k, s) in map) {
    while (v >= k) {
      out += s;
      v -= k;
    }
  }
  return out;
}

/// One page margin for every screen: 20 on a phone, 40 on a desk, so edges line up from screen to screen.
EdgeInsets pagePadding(BuildContext context) =>
    MediaQuery.sizeOf(context).width < 600 ? const EdgeInsets.fromLTRB(20, 20, 20, 32) : const EdgeInsets.fromLTRB(40, 32, 40, 40);

/// The head of a page in the practice book: the title in Fell with a red full stop, an italic standfirst,
/// an optional action at the right, and the double rule underneath.
class PageHead extends StatelessWidget {
  const PageHead(this.title, {super.key, this.standfirst, this.trailing, this.size});
  final String title;
  final String? standfirst;
  final Widget? trailing;
  final double? size;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final narrow = MediaQuery.sizeOf(context).width < 720;
    final style = t.figure(size ?? (narrow ? 40 : 52));
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Flexible(child: Text(title, style: style, maxLines: 2, overflow: TextOverflow.ellipsis)),
                Text('.', style: style.copyWith(color: rw.p.coralText)),
              ]),
              if (standfirst != null) ...[
                const SizedBox(height: 4),
                Text(standfirst!, style: t.aside.copyWith(fontSize: narrow ? 14.5 : 16)),
              ],
            ]),
          ),
          if (trailing != null) Padding(padding: const EdgeInsets.only(bottom: 6, left: 16), child: trailing),
        ]),
        const SizedBox(height: 14),
        const DoubleRule(),
      ]),
    );
  }
}
