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
    // The number and its unit in full ink, "to go" a step softer, so the eye lands on the count.
    final soft = unit.endsWith(' to go') ? ' to go' : '';
    final word = unit.substring(0, unit.length - soft.length);
    ui.Paragraph fig(double s) => _para([
          (figure, 'IMFell', big * s, k.ink, false),
          (word, 'IMFell', 28 * s, k.ink, false),
          (soft, 'IMFell', 28 * s, k.inkSoft, false),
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
    // Below the rules, each view is set the same way, like a page of the book: a small-caps heading with its bar
    // (or a dotted leader) running to a folio numeral (i, ii, iii, which view this is), then one line in Caslon.
    final which = info % infos;
    const eyebrowY = 119.5, barMid = 124.4, lineY = 132.5;
    final heading = _para([(['TODAY', 'THE EXAM', 'FORMULA OF THE DAY'][which], 'IMFellSC', 8.0, k.inkFaint, false)], letterSpacing: 1.4, width: inner);
    c.drawParagraph(heading, const ui.Offset(left, eyebrowY));
    final folio = _para([(['i', 'ii', 'iii'][which], 'Caslon', 9.0, k.inkFaint, true)], width: inner, align: ui.TextAlign.right);
    c.drawParagraph(folio, const ui.Offset(left, eyebrowY - 0.6));
    final from = left + heading.longestLine + 9, to = left + inner - folio.longestLine - 8;
    if (which == 2) {
      // A dotted leader, as in a book's contents.
      final dots = ui.Paint()..color = k.inkFaint.withValues(alpha: 0.6);
      for (var x = from; x <= to; x += 3.2) {
        c.drawCircle(ui.Offset(x, barMid + 0.6), 0.45, dots);
      }
    } else {
      final frac = which == 1 ? (f.days <= 0 ? 1.0 : (1 - f.days / 730).clamp(0.0, 1.0)) : (f.goal <= 0 ? 0.0 : (f.done / f.goal).clamp(0.0, 1.0));
      final track = ui.Rect.fromLTRB(from, barMid - 1.1, to, barMid + 1.1);
      c.drawRRect(ui.RRect.fromRectAndRadius(track, const ui.Radius.circular(1.1)), ui.Paint()..color = k.inkFaint.withValues(alpha: 0.2));
      if (frac > 0) {
        c.drawRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTRB(from, track.top, from + (to - from) * frac, track.bottom), const ui.Radius.circular(1.1)),
            ui.Paint()..color = k.pencil);
      }
    }

    void right(List<(String, String, double, ui.Color, bool)> runs, {double dy = 0}) =>
        c.drawParagraph(_para(runs, width: inner, align: ui.TextAlign.right, letterSpacing: runs.first.$2 == 'IMFellSC' ? 1.1 : 0), ui.Offset(left, lineY + dy));
    void leftLine(List<(String, String, double, ui.Color, bool)> runs) => c.drawParagraph(_para(runs, width: inner - 70), const ui.Offset(left, lineY));
    switch (which) {
      case 1:
        leftLine([(f.examDay, 'Caslon', 12.0, k.inkSoft, true)]);
        right([(f.days > 1 ? '${f.days} days' : (f.days == 1 ? '1 day' : 'today'), 'Caslon', 12.0, k.coral, true)]);
      case 2:
        final (formula, subject) = DeskFormulas.all[f.formula % DeskFormulas.all.length];
        leftLine([(formula, 'Caslon', 12.0, k.ink, true)]);
        right([(subject.toUpperCase(), 'IMFellSC', 8.5, k.inkFaint, false)], dy: 3.2);
      default:
        leftLine([('${f.done}', 'Caslon', 12.0, k.ink, true), (' of ${f.goal} questions', 'Caslon', 12.0, k.inkSoft, true)]);
        right([(f.streak > 0 ? '${f.streak}-day streak' : 'No streak yet', 'Caslon', 12.0, f.streak > 0 ? k.coral : k.inkFaint, true)]);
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
