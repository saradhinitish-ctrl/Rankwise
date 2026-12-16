import 'dart:typed_data';
import 'dart:ui' as ui;

import 'desk_card.dart';

/// Draws the desk card as a picture, for the Android home-screen widget (the Mac draws the same design natively in
/// DeskCard.swift). 304 × 164 logical units; [scale] gives the pixel density of the PNG.
class DeskPaint {
  static const width = 304.0, height = 164.0;

  static Future<Uint8List> png(DeskFace f, {required bool night, double scale = 3, int count = 0, int info = 0}) =>
      band(f, night: night, top: 0, bottom: height, scale: scale, count: count, info: info);

  /// Where the Android card splits: the label and countdown above (tap the count to change its unit), the rules,
  /// bar and bottom line below (tap to change what it shows).
  static const split = 108.0;

  /// Infos for the bottom line, in tap order: today's questions, the exam date, a formula of the day.
  static const infos = 3;

  /// A horizontal slice of the card, [top] to [bottom] in card units.
  static Future<Uint8List> band(DeskFace f,
      {required bool night, required double top, required double bottom, double scale = 3, int count = 0, int info = 0}) async {
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.scale(scale);
    c.translate(0, -top);
    c.clipRect(ui.Rect.fromLTRB(0, top, width, bottom));
    paint(c, f, night: night, count: count, info: info);
    final img = await rec.endRecording().toImage((width * scale).round(), ((bottom - top) * scale).round());
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }

  static void paint(ui.Canvas c, DeskFace f, {required bool night, int count = 0, int info = 0}) {
    final k = _Ink.of(night);
    const card = ui.Rect.fromLTWH(0, 0, width, height);
    final rr = ui.RRect.fromRectAndRadius(card, const ui.Radius.circular(7));

    // Paper: a soft wash and a fixed grain, framed by the book's double rule.
    c.drawRRect(rr, ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(0, 0), const ui.Offset(0, height), [k.paperHi, k.paper]));
    c.save();
    c.clipRRect(rr);
    var seed = 0x5EEDCA5E;
    double next() {
      seed = (seed * 6364136223846793005 + 1442695040888963407) & 0xFFFFFFFFFFFFFFFF;
      return ((seed >> 33) & 0x7FFFFFFF) / 2147483648.0;
    }

    final dot = ui.Paint();
    for (var i = 0; i < 1400; i++) {
      final x = next() * width, y = next() * height, w = 0.6 + next() * 0.9, h = 0.6 + next() * 0.9;
      dot.color = k.ink.withValues(alpha: 0.025 + next() * 0.035);
      c.drawOval(ui.Rect.fromLTWH(x, y, w, h), dot);
    }
    c.restore();
    c.drawRRect(rr.deflate(0.5), ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = k.rule);
    c.drawRRect(ui.RRect.fromRectAndRadius(card.deflate(4.375), const ui.Radius.circular(4)), ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..color = k.rule.withValues(alpha: 0.55));

    // The red bookmark ribbon, notched.
    const rx = 264.0, rw = 14.0, rh = 38.0;
    final ribbon = ui.Path()
      ..moveTo(rx, 0)
      ..lineTo(rx + rw, 0)
      ..lineTo(rx + rw, rh)
      ..lineTo(rx + rw / 2, rh - 6)
      ..lineTo(rx, rh)
      ..close();
    c.drawShadow(ribbon, const ui.Color(0xFF000000), 1, false);
    c.drawPath(ribbon, ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(0, 0), const ui.Offset(0, rh), [k.ribbonLo, k.ribbon, k.ribbon], [0, 0.4, 1]));

    const left = 24.0, inner = 256.0;
    // Label.
    final label = _para([(f.label, 'IMFellSC', 11.0, k.coral, false)], letterSpacing: 1.4, width: inner - 20);
    c.drawParagraph(label, const ui.Offset(left, 18));

    // Figure line: "13 months to go." with the full stop as the turn mark.
    final (figure, unit) = count > 0 && count < f.counts.length ? f.counts[count] : (f.figure, f.unit);
    final big = unit.isEmpty ? 40.0 : 58.0;
    ui.Paragraph fig(double s) => _para([
          (figure, 'IMFell', big * s, k.ink, false),
          (unit, 'IMFell', 28 * s, k.ink, false),
          ('.', 'IMFell', big * s, f.turn ? k.green : k.coral, false),
        ], letterSpacing: -0.6, width: 2000);
    var s = 1.0;
    var p = fig(s);
    while (p.maxIntrinsicWidth > inner && s > 0.6) {
      s -= 0.05;
      p = fig(s);
    }
    c.drawParagraph(p, ui.Offset(left, 89 - p.alphabeticBaseline)); // old-style figures (3, 4, 5, 7, 9) descend: kept clear of the rules and the slice line

    // The double rule, today's bar, and the line under it.
    final ink = ui.Paint()..color = k.ink;
    c.drawRect(const ui.Rect.fromLTWH(left, 110.9, inner, 1.4), ink);
    c.drawRect(const ui.Rect.fromLTWH(left, 114.3, inner, 0.7), ink);
    const bar = ui.Rect.fromLTWH(left, 123, inner, 3);
    void track(double frac) {
      c.drawRRect(ui.RRect.fromRectAndRadius(bar, const ui.Radius.circular(1.5)), ui.Paint()..color = k.inkFaint.withValues(alpha: 0.22));
      if (frac > 0) {
        c.drawRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(left, 123, inner * frac, 3), const ui.Radius.circular(1.5)), ui.Paint()..color = k.pencil);
      }
    }

    void line(String l, String r, {ui.Color? lc, ui.Color? rc}) {
      c.drawParagraph(_para([(l, 'Caslon', 12.0, lc ?? k.inkSoft, true)], width: inner), const ui.Offset(left, 132));
      c.drawParagraph(_para([(r, 'Caslon', 12.0, rc ?? k.coral, true)], width: inner, align: ui.TextAlign.right), const ui.Offset(left, 132));
    }

    switch (info % infos) {
      case 1:
        // The exam date, and the year before it as a bar that fills up.
        track(f.days <= 0 ? 1.0 : (1 - f.days / 365).clamp(0.0, 1.0));
        line(f.examDay.isEmpty ? '' : 'Exam on ${f.examDay}', f.days > 1 ? '${f.days} days' : (f.days == 1 ? '1 day' : ''));
      case 2:
        // A formula of the day, under a small heading where the bar would be.
        final (formula, subject) = DeskFormulas.all[f.formula % DeskFormulas.all.length];
        c.drawParagraph(_para([('FORMULA OF THE DAY', 'IMFellSC', 7.5, k.inkFaint, false)], letterSpacing: 1.2, width: inner), const ui.Offset(left, 118));
        line(formula, subject, lc: k.ink, rc: k.inkFaint);
      default:
        track(f.goal <= 0 ? 0.0 : (f.done / f.goal).clamp(0.0, 1.0));
        line('${f.done} of ${f.goal} today', f.streak > 0 ? '${f.streak}-day streak' : 'No streak yet', rc: f.streak > 0 ? k.coral : k.inkFaint);
    }
  }

  static ui.Paragraph _para(List<(String, String, double, ui.Color, bool)> runs,
      {double letterSpacing = 0, required double width, ui.TextAlign align = ui.TextAlign.left}) {
    final b = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: align, maxLines: 1));
    for (final (text, family, size, color, italic) in runs) {
      if (text.isEmpty) continue;
      b.pushStyle(ui.TextStyle(
          color: color, fontFamily: family, fontSize: size, letterSpacing: letterSpacing, fontStyle: italic ? ui.FontStyle.italic : ui.FontStyle.normal));
      b.addText(text);
      b.pop();
    }
    return b.build()..layout(ui.ParagraphConstraints(width: width));
  }
}

/// Colours from shared/design/tokens.json (day / night), as on the Mac card.
class _Ink {
  const _Ink(this.paper, this.paperHi, this.ink, this.inkSoft, this.inkFaint, this.rule, this.coral, this.green, this.ribbon, this.ribbonLo, this.pencil);
  final ui.Color paper, paperHi, ink, inkSoft, inkFaint, rule, coral, green, ribbon, ribbonLo, pencil;
  static _Ink of(bool night) => night
      ? const _Ink(ui.Color(0xFF1C1A16), ui.Color(0xFF25221C), ui.Color(0xFFEDE3CF), ui.Color(0xFFB3A78E), ui.Color(0xFF867B66), ui.Color(0xFF3A352C),
          ui.Color(0xFFE69480), ui.Color(0xFF93C2A2), ui.Color(0xFFA4382A), ui.Color(0xFF6E2219), ui.Color(0xFFEDE3CF))
      : const _Ink(ui.Color(0xFFF2EAD9), ui.Color(0xFFF7F1E4), ui.Color(0xFF1F1B16), ui.Color(0xFF5E5444), ui.Color(0xFF8B7C64), ui.Color(0xFFD6C8AC),
          ui.Color(0xFF9C2F1F), ui.Color(0xFF2F5A3E), ui.Color(0xFFB23A2A), ui.Color(0xFF7A2418), ui.Color(0xFF2A241C));
}
