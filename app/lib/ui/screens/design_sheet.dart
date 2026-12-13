import 'dart:async';

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../theme.dart';
import '../widgets/bubble.dart';
import '../widgets/card.dart';
import '../widgets/dots.dart';
import '../widgets/illustrations.dart';
import '../widgets/keycap.dart';
import '../widgets/marks.dart';
import '../widgets/sticker.dart';

/// The design sheet (5.12 item 13): every token, keycap in every state, bubble in every state, and the motion tokens.
/// Debug builds only; reached from Settings > About by tapping the version 7 times.
class DesignSheet extends StatelessWidget {
  const DesignSheet({super.key, this.animate = true, this.scrollable = true});

  /// Off in snapshot tests so every frame is identical.
  final bool animate;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final p = rw.p;
    Widget section(String title, Widget child) => Padding(
          padding: const EdgeInsets.only(bottom: 32),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Highlight(active: true, instant: true, child: Text(title, style: t.title2)),
            const SizedBox(height: 12),
            child,
          ]),
        );

    final content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Design sheet · ${rw.night ? 'Night' : 'Day'} notebook', style: t.title1),
      const SizedBox(height: 4),
      Text('Every token and component state. Debug builds only.', style: t.callout),
      const SizedBox(height: 24),
      section('Colour', _Swatches()),
      section('Type', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (name, style) in [
          ('display 34 heavy', t.display), ('title1 24 bold', t.title1), ('title2 18 semibold', t.title2),
          ('body 14.5', t.body), ('bodyEmph 14.5 semibold', t.bodyEmph), ('keycap 15 bold', t.keycap),
          ('callout 13', t.callout), ('caption 11.5 medium', t.caption), ('note 17 Kalam', t.note),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              SizedBox(width: 180, child: Text(name, style: t.caption)),
              Text(name.startsWith('display') ? '1,284 · 97.5%' : 'Rotational Motion · 3 of 12 done', style: style),
            ]),
          ),
      ])),
      section('Keycaps: states', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (sizeName, size) in [('L', Keycaps.l), ('M', Keycaps.m), ('S', Keycaps.s)])
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Wrap(spacing: 16, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
              SizedBox(width: 24, child: Text(sizeName, style: t.caption)),
              for (final v in KeycapVisual.values)
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Keycap(label: _stateLabel(v), size: size, visual: v, onPressed: v == KeycapVisual.disabled ? null : () {}),
                  const SizedBox(height: 6),
                  Text(v.name, style: t.caption),
                ]),
            ]),
          ),
      ])),
      section('Keycaps: tones', Wrap(spacing: 12, runSpacing: 12, children: [
        for (final tone in KeycapTone.values)
          Keycap(label: tone.name[0].toUpperCase() + tone.name.substring(1), tone: tone, onPressed: () {}),
        Keycap(icon: Icons.arrow_upward_rounded, tone: KeycapTone.room, semanticLabel: 'Send', onPressed: () {}),
        Keycap(icon: Icons.bookmark_rounded, tone: KeycapTone.secondary, size: Keycaps.s, semanticLabel: 'Bookmark', onPressed: () {}),
        if (animate) _LoopingPress(),
      ])),
      section('Paper, cards, stickers', Wrap(spacing: 24, runSpacing: 24, crossAxisAlignment: WrapCrossAlignment.start, children: [
        SizedBox(width: 300, child: Stack(clipBehavior: Clip.none, children: [
          RwCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Card', style: t.title2),
            Text('Radius 16, 1 pt rule border, paper edge and lift shadows.', style: t.callout),
          ])),
          const Positioned(top: -10, right: 24, child: Tape(width: 80, angle: 0.05)),
        ])),
        SizedBox(width: 300, height: 120, child: RwCard(ruled: true, padding: const EdgeInsets.fromLTRB(60, 14, 16, 14),
            child: Text('Ruled page with the margin line 44 pt from the left.', style: t.body))),
        Wrap(spacing: 16, runSpacing: 16, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Sticker(id: 'sheet-1', fill: p.sky100, child: Text('Exam-ready', style: t.caption.copyWith(color: const Color(0xFF1B2240)))),
          Sticker(id: 'sheet-2', fill: p.mint100, child: Text('Strong', style: t.caption.copyWith(color: const Color(0xFF1B2240)))),
          Sticker(id: 'sheet-3', circle: true, padding: const EdgeInsets.all(10), fill: p.marigold50, child: const FlameArt(size: 28)),
          Sticker(id: 'sheet-4', fill: p.coral100, child: Text('!  Couldn\'t sync', style: t.caption.copyWith(color: const Color(0xFF1B2240)))),
        ]),
      ])),
      section('Bubbles', SizedBox(
        width: 560,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(alignment: Alignment.centerLeft, child: Bubble(text: 'did you finish the rotational motion set?', outgoing: false, time: '10:41')),
          const SizedBox(height: 6),
          for (final (text, tick) in [
            ('almost, 3 left', TickState.pending), ('the rolling one was tricky', TickState.sent),
            ('KE fraction is 2/7', TickState.delivered), ('see you at 7', TickState.read),
          ]) ...[
            Align(alignment: Alignment.centerRight, child: Bubble(text: text, outgoing: true, time: '10:42', ticks: tick)),
            const SizedBox(height: 4),
          ],
          Align(alignment: Alignment.centerRight, child: Bubble(text: 'edited message', outgoing: true, time: '10:43', ticks: TickState.read, edited: true)),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: DecoratedBox(
              decoration: ShapeDecoration(color: p.bubbleIn, shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.rule))),
              child: SizedBox(width: 44, height: 28, child: Center(child: TypingDots(color: p.inkSoft, animate: animate))),
            ),
          ),
        ]),
      )),
      section('Numbers, rings, art', Wrap(spacing: 32, runSpacing: 16, crossAxisAlignment: WrapCrossAlignment.center, children: [
        RollingNumber('1,284', style: t.display),
        GoalRing(done: 13, goal: 20, size: 72, child: Text('13', style: t.title2)),
        const CometArt(size: 96),
        const PaperPlanesArt(size: 120),
      ])),
      section('Motion tokens', Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (name, s) in [
          ('press', Motion.press), ('release', Motion.release), ('releaseHard', Motion.releaseHard), ('send', Motion.send),
          ('sendQuick', Motion.sendQuick), ('receive', Motion.receive), ('reactionPop', Motion.reactionPop),
          ('menuOpen', Motion.menuOpen), ('menuClose', Motion.menuClose), ('sheet', Motion.sheet),
          ('swipeReturn', Motion.swipeReturn), ('layout', Motion.layout), ('scrollToTarget', Motion.scrollToTarget),
          ('jumpButton', Motion.jumpButton),
        ])
          SizedBox(width: 200, child: Text('$name  ${s.duration}s · ${s.bounce}', style: t.mono.copyWith(fontSize: 11.5))),
      ])),
      section('Margin note', Text('one note per screen, at most', style: t.note.copyWith(color: p.coralText))),
    ]);

    final padded = Padding(padding: const EdgeInsets.fromLTRB(40, 32, 40, 16), child: content);
    return scrollable ? SingleChildScrollView(child: padded) : padded;
  }
}

String _stateLabel(KeycapVisual v) => 'Start';

class _Swatches extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final p = rw.p;
    final t = rw.type;
    final base = [
      ('paper', p.paper), ('paperSunken', p.paperSunken), ('card', p.card), ('rule', p.rule), ('ink', p.ink),
      ('inkSoft', p.inkSoft), ('inkFaint', p.inkFaint), ('graphite', p.graphite), ('primary', p.primary), ('roomBg', p.roomBg),
    ];
    Widget chip(String name, Color c) => SizedBox(
          width: 84,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(height: 36, decoration: ShapeDecoration(color: c,
                shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: p.rule)))),
            const SizedBox(height: 4),
            Text(name, style: t.caption.copyWith(color: p.ink), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text('#${c.toARGB32().toRadixString(16).substring(2).toUpperCase()}', style: t.caption),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [for (final (n, c) in base) chip(n, c)]),
      const SizedBox(height: 12),
      for (final h in Hue.values)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(spacing: 8, children: [
            for (final (step, c) in [('50', p.hue(h).c50), ('100', p.hue(h).c100), ('500', p.hue(h).c500), ('700', p.hue(h).c700), ('text', p.hue(h).text)])
              chip('${h.name} $step', c),
          ]),
        ),
    ]);
  }
}

/// Loops a press and release every 1.6 s so the motion can be watched on the sheet.
class _LoopingPress extends StatefulWidget {
  @override
  State<_LoopingPress> createState() => _LoopingPressState();
}

class _LoopingPressState extends State<_LoopingPress> {
  KeycapVisual? v;
  Timer? _timer;
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    // 1.2 s at rest, 0.4 s pressed, repeating.
    _timer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      _tick = (_tick + 1) % 4;
      setState(() => v = _tick == 3 ? KeycapVisual.pressed : null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Keycap(label: 'Watch me', tone: KeycapTone.mint, visual: v, onPressed: () {});
}
