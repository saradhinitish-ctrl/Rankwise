import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../design/tokens.g.dart';

/// Appearance setting from 5.2: Match system (default), Day, Night.
enum Appearance { system, day, night }

/// Accessibility switches from 5.12 item 10.
@immutable
class RwAccess {
  const RwAccess({this.reduceMotion = false, this.increaseContrast = false, this.reduceTransparency = false});
  final bool reduceMotion, increaseContrast, reduceTransparency;
}

/// The Notebook Pop theme: palette, type and accessibility flags, available to every widget.
class RwTheme extends InheritedWidget {
  const RwTheme({super.key, required this.night, this.access = const RwAccess(), this.textScale = 1.0, required super.child});

  final bool night;
  final RwAccess access;

  /// Room text size steps 13 / 14.5 / 16 / 18 scale the whole table (5.4); Practice uses 1.0 by default.
  final double textScale;

  PaletteTokens get p => night ? paletteDark : paletteLight;
  RwType get type => RwType(p, textScale);

  /// Outline width: 1.5 pt, or 2 pt with Increase Contrast (5.12 item 10).
  double get outline => access.increaseContrast ? 2.0 : 1.5;

  static RwTheme of(BuildContext context) {
    final t = context.dependOnInheritedWidgetOfExactType<RwTheme>();
    assert(t != null, 'No RwTheme above this widget');
    return t!;
  }

  @override
  bool updateShouldNotify(RwTheme old) => old.night != night || old.textScale != textScale ||
      old.access.reduceMotion != access.reduceMotion || old.access.increaseContrast != access.increaseContrast ||
      old.access.reduceTransparency != access.reduceTransparency;
}

extension RwContext on BuildContext {
  RwTheme get rw => RwTheme.of(this);
  PaletteTokens get pal => RwTheme.of(this).p;
  RwType get type => RwTheme.of(this).type;
}

/// Font families bundled in assets/fonts (OFL). The clothbound practice book: IM Fell English for headings (letterpress
/// cut, single weight), Libre Caslon Text for reading, IM Fell small caps for labels, Reenie Beanie for pencil notes.
class RwFonts {
  static const display = 'IMFell';
  static const body = 'Caslon';
  static const label = 'IMFellSC';
  static const note = 'Reenie';
  static const mono = 'JetBrainsMono';
  static const stamp = 'CourierPrime';
}

/// Text styles from the type scale in tokens.json (5.4). All numbers use tabular figures so nothing shifts (5.12 item 3).
class RwType {
  const RwType(this.p, this.scale);
  final PaletteTokens p;
  final double scale;

  TextStyle _s(TypeToken t, String family, {Color? color}) => TextStyle(
        fontFamily: family,
        // Fell lacks a few symbols (−, →, ←); Caslon has them. Then mono for the rest (✓), then the system emoji font.
        fontFamilyFallback: const [RwFonts.body, RwFonts.mono, 'Apple Color Emoji', 'Noto Color Emoji'],
        fontSize: t.size * scale,
        height: t.lineHeight / t.size,
        letterSpacing: t.tracking,
        fontWeight: FontWeight.values[(t.weight ~/ 100) - 1],
        fontVariations: [FontVariation('wght', t.weight.toDouble())],
        fontFeatures: const [FontFeature.tabularFigures()],
        color: color ?? p.ink,
        leadingDistribution: TextLeadingDistribution.even,
      );

  TextStyle get display => _s(TypeScale.display, RwFonts.display);
  TextStyle get title1 => _s(TypeScale.title1, RwFonts.display);
  TextStyle get title2 => _s(TypeScale.title2, RwFonts.display);
  TextStyle get body => _s(TypeScale.body, RwFonts.body);
  TextStyle get bodyEmph => _s(TypeScale.bodyEmph, RwFonts.body);
  TextStyle get keycap => _s(TypeScale.keycap, RwFonts.display);
  TextStyle get callout => _s(TypeScale.callout, RwFonts.body, color: p.inkSoft);
  TextStyle get caption => _s(TypeScale.caption, RwFonts.body, color: p.inkSoft);
  TextStyle get note => _s(TypeScale.note, RwFonts.note, color: p.inkSoft);

  /// Small-caps label in the accent ink: section heads, subject tags, column heads.
  TextStyle get label => _s(TypeScale.label, RwFonts.label, color: p.coralText);

  /// Italic Caslon for asides, dates and roman numerals.
  TextStyle get aside => _s(TypeScale.callout, RwFonts.body, color: p.inkSoft).copyWith(fontStyle: FontStyle.italic);

  /// Large figures in Fell, for goals and counts.
  TextStyle figure(double size) => _s(TypeToken(size, size * 0.95, -size / 40, 400), RwFonts.display);
  TextStyle get mono => _s(TypeScale.callout, RwFonts.mono);
}

/// Book-cloth and foil colours for the cover (sidebar), cloth buttons and the ribbon marker.
extension Cloth on PaletteTokens {
  /// Gold foil: a raking-light gradient, low → high → low.
  List<Color> get foilRamp => [foilLo, foil, foilHi, foil, foilLo];
}

extension Pencil on RwTheme {
  /// Printed rules and pencil marks: graphite on day paper, the ink colour on night paper.
  Color get pencil => night ? p.ink : p.graphite;
}

/// The six highlighter families (5.2). `text` is the variant for words on paper.
enum Hue { sky, mint, marigold, coral, grape, bubblegum }

@immutable
class HueSet {
  const HueSet(this.c50, this.c100, this.c500, this.c700, this.text);
  final Color c50, c100, c500, c700, text;
}

extension HueOf on PaletteTokens {
  HueSet hue(Hue h) => switch (h) {
        Hue.sky => HueSet(sky50, sky100, sky500, sky700, skyText),
        Hue.mint => HueSet(mint50, mint100, mint500, mint700, mintText),
        Hue.marigold => HueSet(marigold50, marigold100, marigold500, marigold700, marigoldText),
        Hue.coral => HueSet(coral50, coral100, coral500, coral700, coralText),
        Hue.grape => HueSet(grape50, grape100, grape500, grape700, grapeText),
        Hue.bubblegum => HueSet(bubblegum50, bubblegum100, bubblegum500, bubblegum700, bubblegumText),
      };
}

/// Subject colours (5.2): Physics sky, Chemistry mint, Maths marigold.
Hue subjectHue(String subjectId) => switch (subjectId) {
      'physics' => Hue.sky,
      'chemistry' => Hue.mint,
      _ => Hue.marigold,
    };

/// WCAG relative luminance and contrast, used by the label colour rule (5.2).
double luminance(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : _pow((v + 0.055) / 1.055, 2.4);
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final la = luminance(a), lb = luminance(b);
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

double _pow(double x, double y) => x <= 0 ? 0 : math.pow(x, y).toDouble();

/// Label colour rule (5.2): white when white passes 4.5:1 on the face, otherwise ink (Day ink, always dark).
Color labelOn(Color face, PaletteTokens day) => contrast(const Color(0xFFFFFFFF), face) >= 4.5 ? const Color(0xFFFFFFFF) : day.ink;


/// Theme plus the default text style (body in ink) for everything below it. Use this, not [RwTheme] alone,
/// at the root of any tree, so no text ever falls back to the debug style.
class RwScope extends StatelessWidget {
  const RwScope({super.key, required this.night, this.access = const RwAccess(), this.textScale = 1.0, required this.child});
  final bool night;
  final RwAccess access;
  final double textScale;
  final Widget child;
  @override
  Widget build(BuildContext context) => RwTheme(
        night: night,
        access: access,
        textScale: textScale,
        child: Builder(builder: (context) => DefaultTextStyle(style: context.type.body, child: child)),
      );
}
