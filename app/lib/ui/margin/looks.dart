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

// Looks: whole-screen moods for the notes area, each built like a film set: one place, one motivated light, a grade,
// and type that belongs to it. The paper desk (look 0) is the original. The notes are lit by the scene's light rather
// than glowing on their own.
//
//  1 Velvet Noir   — a lamplit corridor at night. One warm practical (a silk-shaded wall lamp, ~2000 K) on damask
//                    wallpaper, hard 8:1 falloff into a green-black room, cool street light striped by a blind. Red is
//                    rationed: only your notes are crimson silk, with gold piping; hers are ivory letter paper. On a
//                    wide window the room is seen through a doorway. Bodoni Moda, Libre Caslon.
//  4 Blue Hour     — a high hotel window twenty minutes after sunset: cool sky outside, warm tungsten inside. Window
//                    mullions, a skyline with anamorphic (oval) bokeh, a lamp's reflection on the glass. Her notes are
//                    cool glass, yours are warm lamplight. Instrument Sans, IBM Plex Mono for the clock.
//  5 Sugar Parlour — a pastry shop shot square-on: high-key soft light from above, pastel walls, an arched panel,
//                    a striped awning, ticket-shaped notes with a double rule (vanilla hers, pistachio yours). On a wide
//                    window the notes sit in a centred Academy-style frame between two sconces. Jost caps, Josefin Slab.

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
    board: Color(0xFF060908),
    strip: Color(0xFF030504),
    her: Color(0xFFEEDCB9),
    herTo: Color(0xFFDCC49B),
    herInk: Color(0xFF2B1A12),
    mine: Color(0xFF8F1527),
    mineTo: Color(0xFF6A0D1B),
    mineInk: Color(0xFFF7E8D2),
    rimHer: Color(0x40FFFFFF),
    rimMine: Color(0x8CD6AA5C),
    hairline: Color(0x998A7048),
    edge: Color(0x99000000),
    mineEdge: Color(0xFF4F0812),
    shadow: Color(0xF2000000),
    stampOnHer: Color(0xFF7D6650),
    stampOnMine: Color(0xFFD9B98A),
    rust: Color(0xFFB52436),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0x00000000),
    dateInk: Color(0xFFBFA477),
    script: Color(0xFFBFA477),
    pencil: Color(0xFF8A7A66),
    icon: Color(0xFFC7A774),
    ink: Color(0xFFEADCC2),
    glow: Color(0x55B5482A),
    link: Color(0xFF8A1A2A),
    linkOnMine: Color(0xFFF1D9A6),
    mark: Color(0x66D6AA5C),
    readTick: Color(0xFFF1D9A6),
    sendFill: Color(0xFF9C1426),
    sendInk: Color(0xFFF1D9A6),
    radius: 2,
    bookFont: 'Caslon',
    bookWeight: 400,
    textSize: 16.5,
    penFont: 'BodoniModa',
    penItalic: true,
    penScale: 0.82,
    stampFont: 'BodoniModa',
    stampWeight: 400,
    stampItalic: true,
    stampSpacing: 0.4,
    nameFont: 'BodoniModa',
    nameWeight: 500,
    nameSize: 27,
    nameItalic: true,
    nameSpacing: 0.2,
    night: true,
  );

  static const blue = DeskPalette(
    look: 4,
    board: Color(0xFF0A1630),
    strip: Color(0xCC060C1C),
    her: Color(0x24CDDCFA),
    herTo: Color(0x17CDDCFA),
    herInk: Color(0xFFEEF4FF),
    mine: Color(0xFFF7E3C6),
    mineTo: Color(0xFFECC9A0),
    mineInk: Color(0xFF1F2234),
    rimHer: Color(0x33BED7FF),
    rimMine: Color(0x80FFFFFF),
    glowMine: Color(0x40FFB46E),
    hairline: Color(0x59AAC3EB),
    edge: Color(0x66000000),
    mineEdge: Color(0xFFB98A5E),
    shadow: Color(0x99000510),
    stampOnHer: Color(0xFF93A9CC),
    stampOnMine: Color(0xFF7A5D44),
    rust: Color(0xFFEFB77F),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0x00000000),
    dateInk: Color(0xFFA9BDE0),
    script: Color(0xFFA9BDE0),
    pencil: Color(0xFF7E93B8),
    icon: Color(0xFFCFDCF2),
    ink: Color(0xFFEEF3FF),
    glow: Color(0x55FFB46E),
    link: Color(0xFFB9D8FF),
    linkOnMine: Color(0xFF8A3E14),
    mark: Color(0x4DEFB77F),
    readTick: Color(0xFFB0562A),
    sendFill: Color(0xFFF3C690),
    sendInk: Color(0xFF2A2234),
    radius: 16,
    bookFont: 'InstrumentSans',
    bookWeight: 420,
    textSize: 16,
    penFont: 'InstrumentSans',
    penScale: 0.74,
    stampFont: 'PlexMono',
    stampWeight: 400,
    stampSpacing: 0.2,
    nameFont: 'InstrumentSans',
    nameWeight: 600,
    nameSize: 20,
    nameSpacing: 0,
    night: true,
  );

  static const parlour = DeskPalette(
    look: 5,
    board: Color(0xFFF2C3CB),
    strip: Color(0xFFFBF2E3),
    her: Color(0xFFFDF6EA),
    herInk: Color(0xFF4D1D33),
    mine: Color(0xFFC6DDB6),
    mineTo: Color(0xFFBCD6AA),
    mineInk: Color(0xFF23361F),
    rimHer: Color(0x73B8475F),
    rimMine: Color(0x733C6437),
    hairline: Color(0xFFD9A35A),
    edge: Color(0x22000000),
    mineEdge: Color(0xFF8FB07E),
    shadow: Color(0x40A03C5A),
    stampOnHer: Color(0xFFB06A84),
    stampOnMine: Color(0xFF4F7347),
    rust: Color(0xFFC24F6F),
    tape: Color(0x00000000),
    tapeOnDark: Color(0x00000000),
    dateTape: Color(0xFFC24F6F),
    dateInk: Color(0xFFFDF6EA),
    script: Color(0xFFA04A68),
    pencil: Color(0xFFB98A99),
    icon: Color(0xFF8A2F52),
    ink: Color(0xFF6A1F3C),
    glow: Color(0x66FFFFFF),
    link: Color(0xFF9B2350),
    linkOnMine: Color(0xFF2F5A28),
    mark: Color(0x66F7B3C8),
    readTick: Color(0xFF2F7A3A),
    sendFill: Color(0xFFC24F6F),
    sendInk: Color(0xFFFFF4EA),
    radius: 0,
    bookFont: 'JosefinSlab',
    bookWeight: 600,
    textSize: 16.5,
    penFont: 'JosefinSlab',
    penItalic: true,
    penScale: 0.8,
    stampFont: 'Jost',
    stampWeight: 500,
    stampSpacing: 1.6,
    nameFont: 'Jost',
    nameWeight: 500,
    nameSize: 19,
    nameSpacing: 2.2,
    night: false,
  );

  /// Neon Rain (2) and Golden Hour (3) were retired on 15 Dec; their numbers are not reused, and a device that had
  /// one chosen falls back to the paper desk.
  static const all = [
    Look(0, 'Paper Notes', 'The kraft desk, taped notes, a rubber stamp.', null),
    Look(1, 'Velvet Noir', 'One lamp in a dark corridor. Ivory and crimson.', velvet),
    Look(4, 'Blue Hour', 'A high window at dusk. Cool glass, warm light.', blue),
    Look(5, 'Sugar Parlour', 'A pastry shop in soft light. Pistachio and vanilla.', parlour),
  ];

  static DeskPalette? paletteFor(int id) => all.where((l) => l.id == id).firstOrNull?.palette;

  /// A look that still exists, else the paper desk.
  static int known(int id) => all.any((l) => l.id == id) ? id : 0;

  /// Below this width the notes fill the window; above it each look stages them inside its set.
  static const stageFrom = 900.0;

  /// Where the notes sit in a wide window, as insets from its edges: Velvet Noir looks through a doorway on the right,
  /// Blue Hour keeps a column by the window's right edge, Sugar Parlour centres a square stage.
  static EdgeInsets stage(int look, Size s) {
    if (s.width < stageFrom) return EdgeInsets.zero;
    return switch (look) {
      1 => EdgeInsets.only(left: (s.width * 0.46).roundToDouble() + 6, right: 26),
      4 => EdgeInsets.only(left: math.max(0, s.width - 40 - 560), right: 40),
      5 => () {
          final w = math.min(s.height, s.width - 160);
          final side = ((s.width - w) / 2).roundToDouble();
          return EdgeInsets.only(left: side, right: side);
        }(),
      _ => EdgeInsets.zero,
    };
  }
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

/// A ticket's outline: a rectangle whose corners are cut inwards by quarter circles (Sugar Parlour's notes).
Path ticketPath(Rect r, double cut) {
  final k = math.min(cut, math.min(r.width, r.height) / 2);
  return Path()
    ..moveTo(r.left + k, r.top)
    ..lineTo(r.right - k, r.top)
    ..arcToPoint(Offset(r.right, r.top + k), radius: Radius.circular(k), clockwise: false)
    ..lineTo(r.right, r.bottom - k)
    ..arcToPoint(Offset(r.right - k, r.bottom), radius: Radius.circular(k), clockwise: false)
    ..lineTo(r.left + k, r.bottom)
    ..arcToPoint(Offset(r.left, r.bottom - k), radius: Radius.circular(k), clockwise: false)
    ..lineTo(r.left, r.top + k)
    ..arcToPoint(Offset(r.left + k, r.top), radius: Radius.circular(k), clockwise: false)
    ..close();
}

/// The outline of a note in a look.
Path lookNotePath(Rect r, DeskPalette p, {required bool mine}) {
  if (p.look == 5) return ticketPath(r, 7);
  final rad = Radius.circular(math.min(p.radius, r.height / 2));
  if (p.look == 4) {
    // Glass and lamplight notes: soft corners, with the corner nearest the speaker drawn in.
    const tail = Radius.circular(5);
    return Path()..addRRect(RRect.fromRectAndCorners(r, topLeft: rad, topRight: rad, bottomLeft: mine ? rad : tail, bottomRight: mine ? tail : rad));
  }
  return Path()..addRRect(RRect.fromRectAndRadius(r, rad));
}

/// A note in a look. Each look has its own material: Velvet Noir's ivory paper and crimson silk with gold piping,
/// Blue Hour's cool glass and warm lamplight, Sugar Parlour's printed tickets with a double rule. Shadows come in two
/// layers, as real light makes them: a soft ambient one and a tight contact one.
void paintLook(Canvas canvas, Size size, DeskPalette p, {required Color face, required bool mine, bool ghost = false, double lift = 1, bool plain = false}) {
  final rect = Offset.zero & size;
  final path = lookNotePath(rect, p, mine: mine);
  if (ghost) {
    final pen = Paint()
      ..color = p.pencil.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 7) {
        canvas.drawPath(m.extractPath(d, math.min(d + 3.5, m.length)), pen);
      }
    }
    return;
  }
  final see = face.a < 0.5; // glass: a shadow under it would show through
  if (!see) {
    canvas.drawPath(path.shift(Offset(0, (p.look == 1 ? 9 : 6) * lift)), Paint()
      ..color = p.shadow.withValues(alpha: p.shadow.a * (p.look == 1 ? 0.6 : 0.45))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, (p.look == 1 ? 10 : 8) * lift));
    canvas.drawPath(path.shift(const Offset(0, 1.5)), Paint()
      ..color = p.shadow.withValues(alpha: p.shadow.a * 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
  }
  final glow = mine ? p.glowMine : p.glowHer;
  if (glow != null) {
    canvas.drawPath(path, Paint()
      ..color = glow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12 + 4 * lift));
  }
  final to = mine ? p.mineTo : p.herTo;
  final fill = Paint()..color = face;
  if (to != null && face != p.board && !plain) {
    fill.shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [face, to]);
  }
  canvas.drawPath(path, fill);
  if (plain) return;
  canvas.save();
  canvas.clipPath(path);
  switch (p.look) {
    case 1:
      if (mine) {
        // Silk: one soft sheen running across the weave, where the lamp catches it.
        canvas.drawRect(rect, Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(size.width, size.height * 0.6),
              const [Color(0x00FFBEB4), Color(0x00FFBEB4), Color(0x21FFBEB4), Color(0x00FFBEB4), Color(0x00FFBEB4)], const [0, 0.36, 0.46, 0.56, 1]));
      } else {
        // Paper: a faint warm light on the top edge.
        canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 1), Paint()..color = p.rimHer ?? const Color(0x40FFFFFF));
      }
    case 4:
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width, math.min(size.height, 22)), Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 22), [Color(mine ? 0x40FFFFFF : 0x14FFFFFF), const Color(0x00FFFFFF)]));
    default:
      break;
  }
  canvas.restore();
  final rim = mine ? p.rimMine : p.rimHer;
  if (rim == null) return;
  switch (p.look) {
    case 1:
      // Contrast piping, as on a silk dress: a fine gold line just inside the edge.
      if (mine) {
        canvas.drawPath(lookNotePath(rect.deflate(0.5), p, mine: mine), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = rim);
      }
    case 5:
      // The printed double rule of a pastry-box label.
      canvas.drawPath(ticketPath(rect.deflate(4), 7), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rim);
    default:
      canvas.drawPath(lookNotePath(rect.deflate(0.5), p, mine: mine), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = rim);
  }
}

/// The header in a look. Velvet Noir and Blue Hour let the scene show through a graded band; Sugar Parlour hangs a
/// striped awning with a scalloped edge.
void paintLookBar(Canvas canvas, Size s, DeskPalette p) {
  if (p.look == 5) {
    canvas.drawRect(Rect.fromLTWH(0, -40, s.width, s.height + 40), Paint()..color = p.strip.withValues(alpha: 0.92));
    const band = 14.0, w = 26.0;
    final rose = Paint()..color = const Color(0xFFE88AA0);
    final cream = Paint()..color = const Color(0xFFFBF2E3);
    canvas.drawRect(Rect.fromLTWH(0, -40, s.width, 40 + band), cream);
    final scallops = Path();
    for (var x = 0.0, i = 0; x < s.width; x += w, i++) {
      if (i.isOdd) canvas.drawRect(Rect.fromLTWH(x, -40, w, 40 + band), rose);
      scallops.addArc(Rect.fromLTWH(x, band - 7, w, 14), 0, math.pi);
    }
    canvas.drawPath(scallops.shift(const Offset(0, 2)), Paint()
      ..color = const Color(0x40963C50)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    for (var x = 0.0, i = 0; x < s.width; x += w, i++) {
      canvas.drawArc(Rect.fromLTWH(x, band - 7, w, 14), 0, math.pi, false, i.isOdd ? rose : cream);
    }
    canvas.drawRect(Rect.fromLTWH(0, s.height - 1, s.width, 1), Paint()..color = (p.hairline ?? p.edge).withValues(alpha: 0.6));
    return;
  }
  final rect = Rect.fromLTWH(0, -40, s.width, s.height + 40);
  final top = p.strip.withValues(alpha: p.look == 4 ? 0.5 : 1);
  canvas.drawRect(rect, Paint()
    ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter, [top, top, top.withValues(alpha: top.a * 0.75), top.withValues(alpha: 0)], const [0, 0.45, 0.8, 1]));
}

/// The writing field in a look: Velvet Noir writes on a ruled line, Blue Hour on frosted glass, Sugar Parlour in a
/// cream box with a thin rule.
void paintLookField(Canvas canvas, Size size, DeskPalette p) {
  final line = p.hairline ?? p.edge;
  switch (p.look) {
    case 1:
      canvas.drawRect(Rect.fromLTWH(4, size.height - 1, size.width - 8, 1), Paint()
        ..shader = ui.Gradient.linear(Offset(4, 0), Offset(size.width - 4, 0), [line, line, line.withValues(alpha: 0.2)], const [0, 0.7, 1]));
    case 5:
      final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4));
      canvas.drawRRect(r, Paint()..color = const Color(0xFFFFFAF2));
      canvas.drawRRect(r.deflate(0.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x59B8475F));
    default:
      final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(math.min(24, size.height / 2)));
      canvas.drawRRect(r, Paint()..color = const Color(0x1F96B4E6));
      canvas.drawRRect(r.deflate(0.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x29BED7FF));
  }
}

/// A small label (dates, markers). Velvet Noir and Blue Hour set it as an intertitle between two short rules; Sugar
/// Parlour prints it on a ribbon.
class LookChip extends StatelessWidget {
  const LookChip({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    if (p.look == 5) {
      return ClipPath(clipper: _Ribbon(), child: ColoredBox(color: p.dateTape, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: child)));
    }
    final line = p.hairline ?? p.edge;
    Widget rule(bool left) => Container(
          width: 38,
          height: 1,
          decoration: BoxDecoration(gradient: LinearGradient(colors: left ? [line.withValues(alpha: 0), line] : [line, line.withValues(alpha: 0)])),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [rule(true), child, rule(false)]);
  }
}

class _Ribbon extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width - 8, s.height / 2)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..lineTo(8, s.height / 2)
    ..close();
  @override
  bool shouldReclip(_Ribbon o) => false;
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
    if (p.look == 4) {
      // A lamp: it gives off a little warm light.
      canvas.drawCircle(c, r + 4, Paint()
        ..color = const Color(0x73FFAA64)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    }
    canvas.drawCircle(c, r, Paint()
      ..shader = ui.Gradient.radial(c - Offset(r * 0.3, r * 0.4), r * 1.5, [Color.lerp(fill, const Color(0xFFFFFFFF), 0.22)!, fill, Color.lerp(fill, const Color(0xFF000000), 0.3)!], [0, 0.55, 1]));
    final ring = switch (p.look) { 1 => const Color(0xB3D6AA5C), 5 => const Color(0xB3FFF0E6), _ => null };
    if (ring != null) {
      canvas.drawCircle(c, p.look == 5 ? r - 3.5 : r - 0.5, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = ring);
    }
    final tp = TextPainter(
      text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: r * 1.05, color: p.sendInk)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(LookSendPainter o) => o.down != down || o.icon != icon || o.p != p;
}

/// The header picture in a look: Velvet Noir's square crimson seal, Blue Hour's warm lamp-lit disc, Sugar Parlour's
/// raspberry button with a cream ring.
class LookMonogram extends StatelessWidget {
  const LookMonogram({super.key, required this.initial});
  final String initial;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final (BoxDecoration deco, Color ink, double size) = switch (p.look) {
      1 => (
          BoxDecoration(
            color: const Color(0xFF9C1426),
            borderRadius: BorderRadius.circular(3),
            boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 3))],
          ),
          const Color(0xFFF6E6CC),
          42.0
        ),
      4 => (
          const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF5DCBB), Color(0xFFD9A679)]),
            boxShadow: [BoxShadow(color: Color(0x40FFAA64), blurRadius: 14)],
          ),
          const Color(0xFF2A2230),
          42.0
        ),
      _ => (
          const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFFC24F6F),
            boxShadow: [BoxShadow(color: Color(0x4D962846), blurRadius: 8, offset: Offset(0, 3))],
          ),
          const Color(0xFFFFF4EA),
          42.0
        ),
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: deco,
      foregroundDecoration: p.look == 4
          ? null
          : BoxDecoration(
              shape: p.look == 1 ? BoxShape.rectangle : BoxShape.circle,
              border: Border.all(color: const Color(0x8CFFE6C8), width: 1),
            ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: p.look == 1 ? BoxShape.rectangle : BoxShape.circle,
            border: p.look == 4 ? null : Border.all(color: const Color(0x8CFFE6C8), width: 0.8),
          ),
          child: Text(initial,
              style: type.name.copyWith(fontSize: p.look == 5 ? 17 : 21, letterSpacing: 0, color: ink, fontStyle: p.look == 1 ? FontStyle.italic : FontStyle.normal)),
        ),
      ),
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

  /// Where Velvet Noir's lamp hangs: in the room beyond the doorway on a wide window, just off the top right otherwise.
  static Offset velvetLamp(Size s) => s.width >= Looks.stageFrom ? Offset(s.width * 0.24, s.height * 0.30) : Offset(s.width * 0.96, 130);

  // A lamplit corridor. One warm practical falls off hard (about 8:1) into a green-black room; the damask only shows
  // where the lamp reaches; cool street light comes through a blind low on the other side.
  void _velvet(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final wide = s.width >= Looks.stageFrom;
    final lamp = velvetLamp(s);
    final k = late ? 0.6 : 1.0;
    final reach = wide ? s.height * 0.95 : math.max(s.width, s.height) * 0.75;
    // A candle-warm bulb breathes slowly and only sometimes stutters.
    final flick = 0.94 + 0.03 * math.sin(t * 1.3) + 0.02 * math.sin(t * 3.7 + 1.3) + (_h((t * 2).floor(), 5) < 0.05 ? -0.04 : 0);
    c.drawRect(rect, Paint()..color = const Color(0xFF050806));
    c.drawRect(rect, Paint()
      ..shader = ui.Gradient.radial(lamp, reach, [
        Color.fromRGBO(58, 42, 20, k * flick),
        Color.fromRGBO(27, 26, 16, k),
        const Color(0xFF0B120E),
        const Color(0xFF050806),
      ], const [0, 0.3, 0.62, 1]));
    // Damask, seen only in the lamp's light.
    final leaf = Path()
      ..moveTo(0, -16)
      ..quadraticBezierTo(10, -4, 0, 16)
      ..quadraticBezierTo(-10, -4, 0, -16);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    const cw = 64.0, ch = 96.0;
    for (var y = -ch / 2; y < s.height + ch; y += ch / 2) {
      final row = ((y + ch / 2) / (ch / 2)).round();
      for (var x = (row.isOdd ? cw / 2 : 0.0); x < s.width + cw; x += cw) {
        final lit = (1 - (Offset(x, y) - lamp).distance / (reach * 0.62)).clamp(0.0, 1.0);
        if (lit <= 0) continue;
        pen.color = Color.fromRGBO(201, 163, 90, 0.22 * lit * lit * k);
        c.save();
        c.translate(x, y);
        c.drawPath(leaf, pen);
        c.restore();
      }
    }
    // Street light through a blind: soft cool stripes on the far side, drifting a little as the blind sways.
    final blindAt = wide ? Offset(s.width * 0.8, s.height * 0.82) : Offset(s.width * 0.08, s.height * 0.74);
    final sway = 4 * math.sin(t * 0.21);
    c.save();
    c.translate(blindAt.dx, blindAt.dy);
    c.rotate(-28 * math.pi / 180);
    final stripe = Paint()
      ..shader = ui.Gradient.radial(Offset.zero, s.width * 0.55, [const Color(0x1C78C8AA), const Color(0x0A78C8AA), const Color(0x0078C8AA)], const [0, 0.5, 1])
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4);
    for (var i = -12; i <= 12; i++) {
      c.drawRect(Rect.fromLTWH(-s.width, i * 40.0 + sway, s.width * 2, 18), stripe);
    }
    c.restore();
    // The lamp's light on the wall.
    _glow(c, rect, lamp, reach * 0.62, Color.fromRGBO(255, 176, 96, 0.30 * flick * k));
    _glow(c, rect, lamp, reach * 0.22, Color.fromRGBO(255, 200, 140, 0.16 * flick * k));
    if (wide) {
      _sconce(c, lamp, flick * k);
      // The doorway we look through: two dark jambs with a lit edge on the side facing the lamp.
      final left = Looks.stage(1, s).left;
      _jamb(c, Rect.fromLTWH(left - 22, 0, 22, s.height), litRight: false);
      _jamb(c, Rect.fromLTWH(s.width - 26, 0, 26, s.height), litRight: true);
    }
  }

  void _sconce(Canvas c, Offset at, double k) {
    const w = 92.0, h = 70.0;
    final top = at - const Offset(0, h / 2);
    // Light thrown up and down the wall by the open shade: soft scallops.
    for (final up in [true, false]) {
      final pth = Path();
      if (up) {
        pth
          ..moveTo(at.dx - 18, top.dy)
          ..lineTo(at.dx + 18, top.dy)
          ..lineTo(at.dx + 90, top.dy - 240)
          ..lineTo(at.dx - 90, top.dy - 240)
          ..close();
      } else {
        pth
          ..moveTo(at.dx - 46, top.dy + h)
          ..lineTo(at.dx + 46, top.dy + h)
          ..lineTo(at.dx + 140, top.dy + h + 300)
          ..lineTo(at.dx - 140, top.dy + h + 300)
          ..close();
      }
      final from = Offset(at.dx, up ? top.dy : top.dy + h);
      c.drawPath(pth, Paint()
        ..shader = ui.Gradient.radial(from, up ? 240 : 300, [Color.fromRGBO(255, 190, 110, 0.30 * k), Color.fromRGBO(255, 160, 80, 0.07 * k), const Color(0x00FF9F50)], const [0, 0.55, 1])
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
    }
    // Halation: film's red bloom around the brightest thing in frame.
    c.drawCircle(at, 110, Paint()
      ..shader = ui.Gradient.radial(at, 110, [Color.fromRGBO(255, 90, 40, 0.40 * k), Color.fromRGBO(200, 40, 20, 0.10 * k), const Color(0x00C82814)], const [0, 0.55, 1]));
    // The brass bracket, then the silk shade lit from inside.
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: at + const Offset(0, 17), width: 46, height: 5), const Radius.circular(2)), Paint()
      ..shader = ui.Gradient.linear(at + const Offset(0, 15), at + const Offset(0, 20), const [Color(0xFF8A6430), Color(0xFF2A1A0A)]));
    final shade = Path()
      ..moveTo(top.dx - w * 0.3, top.dy)
      ..lineTo(top.dx + w * 0.3, top.dy)
      ..lineTo(top.dx + w / 2, top.dy + h)
      ..lineTo(top.dx - w / 2, top.dy + h)
      ..close();
    c.drawPath(shade, Paint()
      ..shader = ui.Gradient.radial(Offset(at.dx, top.dy + h), h * 1.1, const [Color(0xFFFFF1D2), Color(0xFFFFC57E), Color(0xFFD97A34), Color(0xFF8C3A16)], const [0, 0.35, 0.75, 1]));
  }

  void _jamb(Canvas c, Rect r, {required bool litRight}) {
    final cols = const [Color(0xFF020303), Color(0xFF0B0907), Color(0xFF3A2812), Color(0xFF140E07), Color(0xFF0B0907), Color(0xFF5A3E1C)];
    c.drawRect(r, Paint()
      ..shader = ui.Gradient.linear(litRight ? r.centerRight : r.centerLeft, litRight ? r.centerLeft : r.centerRight, cols, const [0, 0.4, 0.7, 0.76, 0.88, 1]));
  }

  // A high window twenty minutes after sunset: deep cobalt overhead, a thin warm band at the horizon, the skyline with
  // its lights as oval anamorphic bokeh, the room's lamp reflected faintly in the glass, and the window's mullions.
  void _blue(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final wide = s.width >= Looks.stageFrom;
    final hz = wide ? 0.85 : 0.92; // the horizon, as a share of the height
    _vgrad(c, rect, const [
      Color(0xFF081631), Color(0xFF0F2A57), Color(0xFF21497E), Color(0xFF46699A), Color(0xFF8A86A6), Color(0xFFD9A08A), Color(0xFFE8B48C), Color(0xFF3B3C58), Color(0xFF0C1324),
    ], [0, hz * 0.37, hz * 0.67, hz * 0.85, hz * 0.945, hz * 0.99, hz + 0.003, hz + 0.012, hz + 0.035]);
    // The room's lamp, reflected in the glass.
    final refl = Offset(s.width * 0.18, s.height * 0.30);
    _glow(c, rect, refl, s.shortestSide * 0.42 * (1 + 0.03 * math.sin(t * 0.4)), const Color(0x33FFBE78));
    // The skyline.
    final base = s.height * hz;
    final city = Path()..moveTo(0, s.height);
    var x = 0.0;
    var i = 0;
    while (x < s.width) {
      final bw = 24 + _h(i, 40) * (wide ? 70 : 44);
      final bh = 6 + _h(i, 41) * (wide ? 70 : 40);
      city
        ..lineTo(x, base - bh)
        ..lineTo(x + bw, base - bh);
      x += bw;
      i++;
    }
    city
      ..lineTo(s.width, s.height)
      ..close();
    c.drawPath(city, Paint()..color = const Color(0xFF0A1020));
    // Lights: oval because the lens is anamorphic, warm sodium and white, out of focus; a few drift like traffic.
    const cols = [Color(0xFFFFB460), Color(0xFFFFD59A), Color(0xFFFFFFFF), Color(0xFFFF9D4A), Color(0xFFCFE4FF), Color(0xFFFFC879)];
    final n = wide ? 46 : 22;
    final scale = wide ? 1.8 : 1.0;
    for (var j = 0; j < n; j++) {
      final drift = j % 5 == 0 ? (t * (6 + _h(j, 51) * 10)) % (s.width + 60) - 30 : 0.0;
      final px = (_h(j, 50) * s.width + drift) % (s.width + 40) - 20;
      final py = base - 26 * scale + _h(j, 52) * 46 * scale;
      final w = (6 + _h(j, 53) * 16) * scale;
      final tw = 0.8 + 0.2 * math.sin(t * (0.5 + _h(j, 54)) + j);
      final col = cols[j % cols.length];
      final o = (0.25 + _h(j, 55) * 0.45) * tw;
      c.drawOval(Rect.fromCenter(center: Offset(px, py), width: w, height: w * 1.6), Paint()
        ..shader = ui.Gradient.radial(Offset(px, py), w * 0.8, [col.withValues(alpha: o), col.withValues(alpha: o * 0.8), col.withValues(alpha: 0)], const [0, 0.6, 1])
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.5 + _h(j, 56) * 2.5));
    }
    // An anamorphic streak through the brightest light.
    final fy = base - 22 * scale;
    c.drawRect(Rect.fromLTWH(-20, fy - 1, s.width + 40, 2), Paint()
      ..shader = ui.Gradient.linear(Offset(0, fy), Offset(s.width, fy), const [Color(0x006EAAFF), Color(0x386EAAFF), Color(0x59AAD2FF), Color(0x386EAAFF), Color(0x006EAAFF)], const [0, 0.3, 0.5, 0.7, 1])
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1));
    // A faint sheen across the glass, then the window frame.
    final sheen = Path()
      ..moveTo(s.width * 0.30, 0)
      ..lineTo(s.width * 0.42, 0)
      ..lineTo(s.width * 0.42 - s.height * 0.4, s.height)
      ..lineTo(s.width * 0.30 - s.height * 0.4, s.height)
      ..close();
    c.drawPath(sheen, Paint()..color = const Color(0x0BC8DCFF));
    final frame = Paint()..color = const Color(0xE6050A15);
    final mx = (s.width * 0.68).roundToDouble();
    c.drawRect(Rect.fromLTWH(mx - 4, 0, 8, s.height), frame);
    c.drawRect(Rect.fromLTWH(0, (s.height * 0.42).roundToDouble() - 3, s.width, 6), frame);
    if (wide) c.drawRect(Rect.fromLTWH((s.width * 0.3).roundToDouble() - 4, 0, 8, s.height), frame);
  }

  // A pastry shop shot square-on in high-key light: soft from above, pastel walls, an arched panel. On a wide window,
  // a centred stage between two sconces on striped side walls.
  void _parlour(Canvas c, Size s, double t) {
    final rect = Offset.zero & s;
    final wide = s.width >= Looks.stageFrom;
    final glowK = 0.95 + 0.05 * math.sin(t * 0.6);
    var room = rect;
    if (wide) {
      c.drawRect(rect, Paint()
        ..shader = ui.Gradient.linear(rect.centerLeft, rect.centerRight, const [Color(0xFFB86A80), Color(0xFFDC98A9), Color(0xFFDC98A9), Color(0xFFB86A80)], const [0, 0.3, 0.7, 1]));
      final pin = Paint()..color = const Color(0x2EFFF0F0);
      for (var x = 36.0; x < s.width; x += 38) {
        c.drawRect(Rect.fromLTWH(x, 0, 2, s.height), pin);
      }
      final ins = Looks.stage(5, s);
      room = Rect.fromLTRB(ins.left, 0, s.width - ins.right, s.height);
      for (final cx in [ins.left / 2, s.width - ins.right / 2]) {
        final at = Offset(cx, 322);
        _glow(c, rect, at, 120 * glowK, const Color(0x80FFECDC));
        c.drawRect(Rect.fromLTWH(cx - 1, at.dy + 22, 2, 40), Paint()..color = const Color(0xFFC99D56));
        final bulb = RRect.fromRectAndCorners(Rect.fromCenter(center: at, width: 26, height: 44),
            topLeft: const Radius.circular(13), topRight: const Radius.circular(13), bottomLeft: const Radius.circular(4), bottomRight: const Radius.circular(4));
        c.drawRRect(bulb.inflate(2), Paint()..color = const Color(0xFFE7C48A));
        c.drawRRect(bulb, Paint()..shader = ui.Gradient.radial(at + const Offset(0, 8), 22, const [Color(0xFFFFF8EA), Color(0xFFFFD9B8), Color(0xFFE9A58C)], const [0, 0.6, 1]));
      }
      // The stage's frame: cream, gold, cream.
      final f = Paint()..style = PaintingStyle.stroke;
      c.drawRect(room.inflate(20), Paint()
        ..color = const Color(0x59781E3C)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20));
      c.drawRect(room.inflate(3.5), f
        ..strokeWidth = 5
        ..color = const Color(0xFFE7C48A));
      c.drawRect(room.inflate(0.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFFBF2E3));
      c.drawRect(room.inflate(6.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFFFBF2E3));
    }
    c.save();
    c.clipRect(room);
    c.drawRect(room, Paint()
      ..shader = ui.Gradient.linear(room.topCenter, room.bottomCenter, const [Color(0xFFF7D3D8), Color(0xFFF2C3CB), Color(0xFFEAB3BE)], const [0, 0.55, 1]));
    // The arched panel moulding on the back wall.
    final panel = Rect.fromLTRB(room.left + room.width * 0.12, room.top + room.height * (wide ? 0.2 : 0.22), room.right - room.width * 0.12, room.bottom - room.height * 0.18);
    final arch = RRect.fromRectAndCorners(panel,
        topLeft: Radius.circular(panel.width / 2), topRight: Radius.circular(panel.width / 2), bottomLeft: const Radius.circular(6), bottomRight: const Radius.circular(6));
    c.drawRRect(arch, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = const Color(0xBFFFF8F0));
    c.drawRRect(arch.deflate(6), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x73FFF8F0));
    if (wide) {
      final wains = Rect.fromLTWH(room.left, room.bottom - room.height * 0.09, room.width, room.height * 0.09);
      c.drawRect(wains, Paint()..shader = ui.Gradient.linear(wains.topCenter, wains.bottomCenter, const [Color(0xFFBCD6B0), Color(0xFFA9C99D)]));
      c.drawRect(Rect.fromLTWH(wains.left, wains.top, wains.width, 4), Paint()..color = const Color(0xFFFBF2E3));
    }
    // The key: a large soft source overhead.
    c.drawRect(room, Paint()..shader = ui.Gradient.radial(Offset(room.center.dx, room.top), room.height * 0.62, [Color.fromRGBO(255, 250, 244, 0.55 * glowK), const Color(0x00FFFAF4)]));
    c.restore();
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
      4 => const Color(0x99020612),
      _ => const Color(0x38AA4664),
    };
    canvas.drawRect(rect, Paint()
      ..shader = ui.Gradient.radial(centre, big * 0.75, [edge.withValues(alpha: 0), edge.withValues(alpha: 0), edge], [0, 0.6, 1]));
    if (p.look == 1) {
      // The lamp lights the notes too: the further from it, the darker they sit.
      final lamp = SceneLookPainter.velvetLamp(size);
      final reach = size.width >= Looks.stageFrom ? size.height * 1.3 : big * 1.0;
      canvas.drawRect(rect, Paint()
        ..shader = ui.Gradient.radial(lamp, reach, [const Color(0x00000000), const Color(0x00000000), Color.fromRGBO(0, 0, 0, late ? 0.5 : 0.36)], const [0, 0.3, 1]));
    }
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
