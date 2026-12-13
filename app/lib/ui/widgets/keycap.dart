import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../theme.dart';
import 'book.dart';
import 'dots.dart';

/// Face colour families. `primary` is the #1F6FEB face (5.2); `secondary` is a card face; `duo` is the bubble gradient
/// with a grape 700 lip (the Room send button, 5.10). `ghost` has no face, lip or outline.
enum KeycapTone { primary, sky, mint, marigold, coral, grape, bubblegum, secondary, duo, ghost }

/// Forces a visual state; used only by the design sheet and snapshot tests (5.12 item 13).
enum KeycapVisual { rest, hover, pressed, hardPressed, release, disabled, loading, focus }

/// The keycap button (5.6): contact shadow, lip, face with sheen, top highlight, outline, label.
class Keycap extends StatefulWidget {
  const Keycap({
    super.key,
    this.label,
    this.icon,
    this.onPressed,
    this.onHold,
    this.holdDuration = const Duration(seconds: 1),
    this.onLongHold,
    this.longHoldDuration = const Duration(seconds: 2),
    this.size = Keycaps.m,
    this.tone = KeycapTone.primary,
    this.loading = false,
    this.expand = false,
    this.visual,
    this.semanticLabel,
  });

  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;

  /// Fired instead of [onPressed] when the keycap is held for [holdDuration] and then released.
  final VoidCallback? onHold;
  final Duration holdDuration;

  /// Fired instead of [onHold] when the keycap is held for [longHoldDuration] and then released.
  final VoidCallback? onLongHold;
  final Duration longHoldDuration;
  final KeycapSize size;
  final KeycapTone tone;
  final bool loading, expand;
  final KeycapVisual? visual;
  final String? semanticLabel;

  @override
  State<Keycap> createState() => KeycapState();
}

@visibleForTesting
class KeycapState extends State<Keycap> with SingleTickerProviderStateMixin {
  /// Face drop in points: 0 at rest, lip−1 pressed, lip on a hard press, negative while overshooting upward on release.
  late final AnimationController depth = AnimationController.unbounded(vsync: this);
  bool _hover = false, _focus = false, _down = false, _hard = false, _held = false, _longHeld = false;
  Timer? _hardTimer, _holdTimer, _longTimer;

  @visibleForTesting
  double get faceDepth => depth.value;
  @visibleForTesting
  bool get isHard => _hard;

  bool get _enabled => widget.onPressed != null && !widget.loading;
  double get _lip => widget.size.lip;

  @override
  void initState() {
    super.initState();
    _applyVisual();
  }

  @override
  void didUpdateWidget(Keycap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visual != widget.visual) _applyVisual();
  }

  void _applyVisual() {
    switch (widget.visual) {
      case KeycapVisual.pressed:
        depth.value = _lip - 1;
      case KeycapVisual.hardPressed:
        depth.value = _lip;
        _hard = true;
      case KeycapVisual.release:
        depth.value = -1.5; // the peak of the upward overshoot
      default:
        depth.value = 0;
    }
  }

  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = context.rw.access.reduceMotion;
  }

  void _pressDown() {
    if (!_enabled) return;
    _down = true;
    _hard = false;
    _held = false;
    _longHeld = false;
    _holdTimer?.cancel();
    _longTimer?.cancel();
    if (widget.onHold != null) _holdTimer = Timer(widget.holdDuration, () => _held = true);
    if (widget.onLongHold != null) _longTimer = Timer(widget.longHoldDuration, () => _longHeld = true);
    depth.animateTo(_lip - 1, duration: Duration(milliseconds: (Motion.press.duration * 1000).round()), curve: Curves.easeOut);
    _hardTimer?.cancel();
    _hardTimer = Timer(const Duration(milliseconds: 350), () {
      if (!_down || !mounted) return;
      setState(() => _hard = true);
      depth.animateTo(_lip, duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
    });
  }

  void _pressUp({required bool fire}) {
    if (!_down) return;
    _down = false;
    _hardTimer?.cancel();
    _holdTimer?.cancel();
    _longTimer?.cancel();
    final spring = _hard ? Motion.releaseHard : Motion.release;
    if (_reduceMotion) {
      depth.animateTo(0, duration: const Duration(milliseconds: 150), curve: Curves.easeOut);
    } else {
      depth.animateWith(SpringSimulation(springOf(spring), depth.value, 0, releaseVelocity(spring, depth.value)));
    }
    setState(() => _hard = false);
    if (fire) {
      HapticFeedback.selectionClick();
      if (_longHeld && widget.onLongHold != null) {
        widget.onLongHold!();
      } else if (_held && widget.onHold != null) {
        widget.onHold!();
      } else {
        widget.onPressed?.call();
      }
    }
  }

  /// Initial velocity chosen so the face overshoots 1.5 pt upward before settling (5.6 Release).
  @visibleForTesting
  static double releaseVelocity(Spring s, double from) {
    double peakFor(double v) {
      final sim = SpringSimulation(springOf(s), from, 0, v);
      var m = 0.0;
      for (var i = 1; i <= 120; i++) {
        m = math.min(m, sim.x(s.duration * 1.5 * i / 120));
      }
      return m;
    }
    double lo = -400, hi = 0;
    for (var i = 0; i < 30; i++) {
      final mid = (lo + hi) / 2;
      if (peakFor(mid) < -1.5) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  @override
  void dispose() {
    _hardTimer?.cancel();
    _holdTimer?.cancel();
    _longTimer?.cancel();
    depth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final v = widget.visual;
    final disabled = v == KeycapVisual.disabled || (widget.onPressed == null && v == null);
    final loading = widget.loading || v == KeycapVisual.loading;
    final hover = v == KeycapVisual.hover || (_hover && _enabled && v == null);
    final focus = v == KeycapVisual.focus || (_focus && v == null);
    final hard = v == KeycapVisual.hardPressed || _hard;
    final colors = _colors(rw, widget.tone, disabled);
    final labelColor = disabled ? rw.p.inkFaint : colors.label;
    final s = widget.size;

    Widget content;
    if (loading) {
      content = TypingDots(color: labelColor, dot: s.height >= 40 ? 6 : 5);
    } else {
      content = Row(mainAxisSize: MainAxisSize.min, children: [
        if (widget.icon != null)
          Icon(widget.icon, size: s.height >= 40 ? 17 : 15, color: labelColor),
        if (widget.icon != null && widget.label != null) const SizedBox(width: 8),
        if (widget.label != null)
          Flexible(
            child: Text(widget.label!, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: rw.type.keycap.copyWith(color: labelColor)),
          ),
      ]);
    }
    final padX = widget.label == null ? (s.height - 17) / 2 : s.padX;
    final face = Padding(
      padding: EdgeInsets.symmetric(horizontal: padX),
      // Optical centre nudged up 0.5 pt (5.6 item 6).
      child: Transform.translate(offset: const Offset(0, -0.5), child: Center(widthFactor: 1, child: content)),
    );

    final core = AnimatedBuilder(
      animation: depth,
      builder: (context, child) {
        final d = depth.value;
        double sx = 1, sy = 1;
        if (d >= 0) {
          final pressT = (_lip - 1) <= 0 ? 1.0 : (d / (_lip - 1)).clamp(0.0, 1.0);
          sx = sy = 1 - 0.02 * pressT;
          if (hard) {
            final ht = ((d - (_lip - 1)) / 1).clamp(0.0, 1.0);
            sx = 0.98 - 0.03 * ht;
            sy = 0.98 - 0.01 * ht;
          }
        } else {
          sx = sy = 1 + 0.03 * (-d / 1.5).clamp(0.0, 1.0);
        }
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(sx, sy, 1),
          child: CustomPaint(
            painter: _KeycapPainter(
              colors: colors,
              size: s,
              depth: d.clamp(-2.0, _lip),
              hover: hover,
              pressed: d > 0.5,
              disabled: disabled,
              ghost: widget.tone == KeycapTone.ghost,
              night: rw.night,
              outline: rw.outline,
              focus: focus,
              focusColor: rw.p.sky500.withValues(alpha: 0.5),
              shadow: rw.p.ink,
              weave: rw.access.increaseContrast ? null : BookTextures.weave,
              stitch: rw.p.foil,
            ),
            child: Padding(
              padding: EdgeInsets.only(bottom: _lip),
              child: Transform.translate(offset: Offset(0, d.clamp(-2.0, _lip)), child: SizedBox(height: s.height, child: child)),
            ),
          ),
        );
      },
      child: face,
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel ?? widget.label,
      child: FocusableActionDetector(
        enabled: _enabled,
        mouseCursor: _enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowHoverHighlight: (h) => setState(() => _hover = h),
        onShowFocusHighlight: (f) => setState(() => _focus = f),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            _pressDown();
            _pressUp(fire: true);
            return null;
          }),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _pressDown(),
          onTapUp: (_) => _pressUp(fire: true),
          onTapCancel: () => _pressUp(fire: false),
          child: widget.expand ? SizedBox(width: double.infinity, child: core) : IntrinsicWidth(child: core),
        ),
      ),
    );
  }
}

SpringDescription springOf(Spring s) =>
    SpringDescription.withDampingRatio(mass: 1, stiffness: s.stiffness, ratio: s.dampingRatio);

class KeycapColors {
  const KeycapColors({required this.face, required this.lip, required this.label, required this.outline, this.gradient, this.cloth = false});
  final Color face, lip, label, outline;

  /// Book-cloth face: woven texture and a stitched inset line, gold label.
  final bool cloth;
  final List<Color>? gradient;
}

KeycapColors _colors(RwTheme rw, KeycapTone tone, bool disabled) {
  final p = rw.p;
  if (disabled) return KeycapColors(face: p.paperSunken, lip: p.rule, label: p.inkFaint, outline: const Color(0x00000000));
  KeycapColors hue(Hue h) {
    final c = p.hue(h);
    return KeycapColors(face: c.c500, lip: c.c700, label: labelOn(c.c500, paletteLight), outline: p.graphite);
  }

  return switch (tone) {
    KeycapTone.primary => KeycapColors(face: p.cloth, lip: p.clothDeep, label: p.foilHi, outline: p.graphite, cloth: true),
    KeycapTone.sky => hue(Hue.sky),
    KeycapTone.mint => hue(Hue.mint),
    KeycapTone.marigold => hue(Hue.marigold),
    KeycapTone.coral => hue(Hue.coral),
    KeycapTone.grape => hue(Hue.grape),
    KeycapTone.bubblegum => hue(Hue.bubblegum),
    KeycapTone.secondary => KeycapColors(face: p.card, lip: rw.night ? p.paperSunken : p.rule, label: p.ink, outline: p.graphite),
    KeycapTone.duo => KeycapColors(
        face: p.bubbleOutFrom, lip: p.grape700, label: const Color(0xFFFFFFFF), outline: p.graphite,
        gradient: [p.bubbleOutFrom, p.bubbleOutTo]),
    KeycapTone.ghost => KeycapColors(face: const Color(0x00000000), lip: const Color(0x00000000), label: p.ink, outline: const Color(0x00000000)),
  };
}

Color _lighten(Color c, double amount) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
}

class _KeycapPainter extends CustomPainter {
  _KeycapPainter({
    required this.colors,
    required this.size,
    required this.depth,
    required this.hover,
    required this.pressed,
    required this.disabled,
    required this.ghost,
    required this.night,
    required this.outline,
    required this.focus,
    required this.focusColor,
    required this.shadow,
    this.weave,
    required this.stitch,
  });
  final ui.Image? weave;
  final Color stitch;

  final KeycapColors colors;
  final KeycapSize size;
  final double depth, outline;
  final bool hover, pressed, disabled, ghost, night, focus;
  final Color focusColor, shadow;

  @override
  void paint(Canvas canvas, Size box) {
    final w = box.width;
    final h = size.height;
    final r = Radius.circular(size.radius);
    final lipH = disabled ? 2.0 : size.lip;
    final faceRect = Rect.fromLTWH(0, depth, w, h);
    final lipRect = Rect.fromLTWH(0, lipH, w, h);
    final union = Rect.fromLTRB(0, math.min(depth, lipH), w, lipH + h);

    if (focus) {
      final ring = union.inflate(2 + 3 / 2 + (ghost ? 0 : outline / 2));
      canvas.drawRSuperellipse(RSuperellipse.fromRectAndRadius(ring, Radius.circular(size.radius + 3.5)),
          Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = focusColor);
    }
    if (ghost) {
      if (hover || pressed) {
        canvas.drawRSuperellipse(RSuperellipse.fromRectAndRadius(faceRect, r), Paint()..color = focusColor.withValues(alpha: pressed ? 0.22 : 0.12));
      }
      return;
    }
    // 1. Contact shadow (Day only): 0/6/12 ink at 10%.
    if (!night && !disabled) {
      canvas.drawRSuperellipse(RSuperellipse.fromRectAndRadius(lipRect.shift(const Offset(0, 6)), r),
          Paint()..color = shadow.withValues(alpha: 0.10)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }
    // 2. Lip.
    canvas.drawRSuperellipse(RSuperellipse.fromRectAndRadius(lipRect, r), Paint()..color = colors.lip);
    // 3. Face with sheen; hover +4% lightness, pressed −3%.
    final faceShape = RSuperellipse.fromRectAndRadius(faceRect, r);
    final adjust = pressed ? -0.03 : (hover ? 0.04 : 0.0);
    final facePaint = Paint();
    if (colors.gradient != null) {
      facePaint.shader = LinearGradient(colors: [for (final c in colors.gradient!) _lighten(c, adjust)])
          .createShader(faceRect);
    } else {
      facePaint.color = _lighten(colors.face, adjust);
    }
    canvas.drawRSuperellipse(faceShape, facePaint);
    if (!disabled) {
      canvas.save();
      canvas.clipRSuperellipse(faceShape);
      canvas.drawRect(faceRect, Paint()
        ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: const [Color(0x14FFFFFF), Color(0x00FFFFFF)], stops: const [0, 0.6]).createShader(faceRect));
      if (colors.cloth) {
        if (weave != null) canvas.drawRect(faceRect, BookTextures.tile(weave!, blend: BlendMode.overlay, opacity: 0.5));
        // Stitching 4 pt inside the edge: short dashes in faded gold thread.
        final inset = faceRect.deflate(4);
        final thread = Paint()
          ..color = stitch.withValues(alpha: 0.4)
          ..strokeWidth = 1;
        void dashes(Offset a, Offset b) {
          final len = (b - a).distance;
          final dir = (b - a) / len;
          for (double d = 0; d < len; d += 6) {
            canvas.drawLine(a + dir * d, a + dir * math.min(d + 3, len), thread);
          }
        }
        dashes(inset.topLeft, inset.topRight);
        dashes(inset.bottomLeft, inset.bottomRight);
        dashes(inset.topLeft, inset.bottomLeft);
        dashes(inset.topRight, inset.bottomRight);
      }
      // 4. Top highlight: 1 pt inner line, white 35% (Day) or 18% (Night).
      canvas.drawLine(Offset(size.radius * 0.8, depth + 1.5), Offset(w - size.radius * 0.8, depth + 1.5),
          Paint()..color = Color.fromRGBO(255, 255, 255, night ? 0.18 : 0.35)..strokeWidth = 1);
      canvas.restore();
      // 5. Outline around the union of face and lip.
      canvas.drawRSuperellipse(RSuperellipse.fromRectAndRadius(union.deflate(outline / 2), r),
          Paint()..style = PaintingStyle.stroke..strokeWidth = outline..color = colors.outline);
    }
  }

  @override
  bool shouldRepaint(_KeycapPainter o) => o.depth != depth || o.hover != hover || o.pressed != pressed ||
      o.disabled != disabled || o.focus != focus || o.night != night || o.colors.face != colors.face || o.outline != outline;
}

