import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, showDialog, Dialog, TextButton, CircularProgressIndicator;
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../design/tokens.g.dart';
import '../../margin/call.dart';
import '../../margin/call_rtc.dart';
import 'desk_art.dart';

/// Live sessions (15), disguised: nothing here ever looks or sounds like a call. An incoming one is only a
/// "live doubt session" slip pinned over the notes, with a countdown. A plain tap anywhere on the slip drops back
/// to Practice ([onExit]); "Not now" turns it down. Only the secret answers it: long-press the countdown, then tap
/// it twice within [SessionKnock.window]. Once it starts, the session fills the window: the board while it
/// connects, and their camera or screen when it comes through, with my own view taped in a corner.
class CallLayer extends StatelessWidget {
  const CallLayer({super.key, required this.call, required this.name, required this.child, this.onExit});
  final CallSession call;
  final String name;
  final Widget child;
  final VoidCallback? onExit;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: call,
        builder: (context, _) {
          final incoming = call.phase == CallPhase.incoming;
          // An incoming one that ends unanswered just disappears: no "missed" screen for anyone to see.
          final quietEnd = call.phase == CallPhase.ended && !call.mine && call.liveAt == null;
          final full = call.phase != CallPhase.idle && !incoming && !quietEnd;
          final fade = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260);
          return Stack(children: [
            Positioned.fill(child: child),
            Positioned(
              top: 88,
              left: 0,
              right: 0,
              child: AnimatedSwitcher(
                duration: fade,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (c, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(position: Tween(begin: const Offset(0, -0.25), end: Offset.zero).animate(a), child: c),
                ),
                child: incoming
                    ? Center(child: SessionCard(key: ValueKey('session-card-${call.callId}'), call: call, onExit: onExit))
                    : const SizedBox.shrink(),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !full,
                child: AnimatedSwitcher(
                  duration: fade,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (c, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(scale: Tween(begin: 0.97, end: 1.0).animate(a), child: c),
                  ),
                  child: full ? CallView(key: const ValueKey('call-view'), call: call, name: name) : const SizedBox.shrink(),
                ),
              ),
            ),
          ]);
        },
      );
}

/// The secret that answers a session: a long press on the countdown arms it, then two taps on it within [window].
/// Anything else (a plain tap, a third tap, waiting too long) is just a tap.
class SessionKnock {
  SessionKnock({DateTime Function()? clock}) : _now = clock ?? DateTime.now;
  static const window = Duration(milliseconds: 2500);
  final DateTime Function() _now;
  DateTime? _armedAt;
  int _taps = 0;

  bool get armed => _armedAt != null && _now().difference(_armedAt!) <= window;

  void longPress() {
    _armedAt = _now();
    _taps = 0;
  }

  void reset() {
    _armedAt = null;
    _taps = 0;
  }

  /// A tap on the countdown. Returns true when it completes the secret.
  bool tap() {
    if (!armed) {
      _armedAt = null;
      _taps = 0;
      return false;
    }
    _taps++;
    if (_taps >= 2) {
      _armedAt = null;
      _taps = 0;
      return true;
    }
    return false;
  }
}

/// Real chapter names, so the slip reads like any study app's live class.
const _sessionTopics = [
  'Electrostatics', 'Rotational Motion', 'Chemical Kinetics', 'Definite Integration', 'Thermodynamics', 'Wave Optics',
  'Coordination Compounds', 'Probability', 'Current Electricity', 'Organic Reaction Mechanisms', 'Conic Sections', 'Magnetism',
];

class SessionCard extends StatefulWidget {
  const SessionCard({super.key, required this.call, this.onExit});
  final CallSession call;
  final VoidCallback? onExit;
  @override
  State<SessionCard> createState() => _SessionCardState();
}

class _SessionCardState extends State<SessionCard> {
  final SessionKnock _knock = SessionKnock();
  late final DateTime _shown = widget.call.startedAt ?? DateTime.now();
  Timer? _tick, _disarm;

  CallSession get c => widget.call;

  void _arm() {
    _knock.longPress();
    _disarm?.cancel();
    _disarm = Timer(SessionKnock.window, _knock.reset);
  }

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _disarm?.cancel();
    super.dispose();
  }

  String get _topic => _sessionTopics[(c.callId ?? '').codeUnits.fold<int>(0, (a, b) => a + b) % _sessionTopics.length];

  String get _left {
    final left = c.ringFor - DateTime.now().difference(_shown);
    final s = left.isNegative ? 0 : left.inSeconds;
    return '0:${s.toString().padLeft(2, '0')}';
  }

  void _plain() => widget.onExit?.call();

  void _timerTap() {
    if (_knock.tap()) {
      c.answer(withVideo: c.video);
    } else if (!_knock.armed) {
      _plain();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Transform.rotate(
          angle: -0.012,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
            GestureDetector(
              key: const ValueKey('session-card'),
              behavior: HitTestBehavior.opaque,
              onTap: _plain,
              child: PaperSlip(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 12, 12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        StampText('LIVE DOUBT SESSION', color: p.rust, size: 12),
                        const SizedBox(height: 6),
                        Text(_topic, key: const ValueKey('session-topic'), style: type.name.copyWith(fontSize: 22), maxLines: 1, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Row(children: [
                          Expanded(child: Text('Starting now · join from Practice', style: type.small.copyWith(fontSize: 13.5))),
                          GestureDetector(
                            key: const ValueKey('decline'),
                            behavior: HitTestBehavior.opaque,
                            onTap: c.decline,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                              child: Text('Not now', style: type.small.copyWith(fontSize: 13.5, decoration: TextDecoration.underline)),
                            ),
                          ),
                        ]),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      key: const ValueKey('session-timer'),
                      behavior: HitTestBehavior.opaque,
                      onLongPress: _arm,
                      onTap: _timerTap,
                      child: Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.ink.withValues(alpha: 0.35), width: 1.4)),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.timer_outlined, size: 16, color: p.ink),
                          Text(_left, style: type.small.copyWith(fontSize: 14, fontFeatures: const [FontFeature.tabularFigures()])),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            const Positioned(top: -7, child: Tape(width: 54, height: 14, angle: 0.05, seed: 7)),
          ]),
        ),
      ),
    );
  }
}

class CallView extends StatefulWidget {
  const CallView({super.key, required this.call, required this.name});
  final CallSession call;
  final String name;
  @override
  State<CallView> createState() => _CallViewState();
}

class _CallViewState extends State<CallView> with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  Timer? _tick;
  Alignment _corner = Alignment.bottomRight;
  Offset? _drag;
  bool _controls = true;
  Timer? _hide;

  CallSession get c => widget.call;

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
  }

  bool _first = true;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_first) {
      _first = false;
      _changed();
    }
  }

  void _changed() {
    final ringing = c.phase == CallPhase.incoming || c.phase == CallPhase.outgoing;
    if (ringing && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
    }
    if (c.phase == CallPhase.live) {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
    } else {
      _tick?.cancel();
      _tick = null;
    }
    if (mounted && !_first) setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    _pulse.dispose();
    _tick?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  String get _status {
    switch (c.phase) {
      case CallPhase.outgoing:
        return 'Waiting for them to join…';
      case CallPhase.incoming:
        return c.video ? 'Video session' : 'Voice session';
      case CallPhase.connecting:
        return 'Connecting…';
      case CallPhase.live:
        final e = c.elapsed;
        final h = e.inHours, m = e.inMinutes % 60, s = e.inSeconds % 60;
        String two(int v) => v.toString().padLeft(2, '0');
        return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
      case CallPhase.ended:
        return switch (c.ended) {
          CallEnd.theyDeclined => 'Busy right now',
          CallEnd.missed => c.mine ? 'No answer' : 'Missed',
          CallEnd.failed => "Couldn't connect on this network. Try another Wi-Fi or mobile data.",
          CallEnd.noMedia => 'Microphone or camera unavailable',
          CallEnd.answeredElsewhere => 'Opened on another device',
          _ => 'Session ended',
        };
      case CallPhase.idle:
        return '';
    }
  }

  RtcCallMedia? get _rtc => c.currentMedia is RtcCallMedia ? c.currentMedia as RtcCallMedia : null;

  bool get _theirVideo => c.phase == CallPhase.live && (c.theirCamera || c.theirSharing) && _rtc != null;

  void _poke() {
    if (!_theirVideo) return;
    setState(() => _controls = true);
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && _theirVideo) setState(() => _controls = false);
    });
  }

  Future<void> _share() async {
    if (c.sharing) {
      await c.stopScreen();
      return;
    }
    if (Platform.isAndroid) {
      await c.startScreen();
      return;
    }
    final picked = await showDialog<DesktopCapturerSource>(context: context, builder: (_) => const _ScreenPicker());
    if (picked != null) await c.startScreen(picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final rtc = _rtc;
    final theirVideo = _theirVideo;
    final initial = widget.name.trim().isEmpty ? '·' : widget.name.trim().characters.first.toUpperCase();

    final Widget backdrop = theirVideo
        ? ValueListenableBuilder<int>(
            valueListenable: rtc!.frames,
            builder: (_, _, _) => ColoredBox(
              color: const Color(0xFF15110D),
              child: RTCVideoView(
                rtc.remote,
                key: const ValueKey('their-video'),
                objectFit: c.theirSharing ? RTCVideoViewObjectFit.RTCVideoViewObjectFitContain : RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
            ),
          )
        : const DeskBoard();

    final face = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 220,
          height: 220,
          child: Stack(alignment: Alignment.center, children: [
            AnimatedBuilder(
              animation: _pulse,
              builder: (_, _) => CustomPaint(size: const Size(220, 220), painter: _Rings(_pulse.value, p.rust, on: _pulse.isAnimating)),
            ),
            Transform.scale(scale: 2.2, child: Polaroid(initial: initial)),
          ]),
        ),
        const SizedBox(height: 18),
        Text(widget.name, style: type.name.copyWith(fontSize: 30), textAlign: TextAlign.center),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: c.phase == CallPhase.live
              ? StampText(_status, key: const ValueKey('timer'), color: p.rust, size: 15)
              : ConstrainedBox(
                  key: ValueKey(_status),
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: Text(_status, key: const ValueKey('call-status'), textAlign: TextAlign.center, style: type.script.copyWith(fontSize: type.penAt(24))),
                ),
        ),
        if (c.phase == CallPhase.live && c.theirMuted) ...[
          const SizedBox(height: 10),
          _Chip(icon: Icons.mic_off_rounded, text: 'Muted'),
        ],
      ],
    );

    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.keyM && c.phase == CallPhase.live) {
          c.toggleMute();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: MouseRegion(
        onHover: (_) => _poke(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _poke,
          child: LayoutBuilder(builder: (context, box) {
            final pipW = math.min(220.0, box.maxWidth * 0.3), pipH = pipW * 4 / 3;
            final showPip = rtc != null && rtc.hasLocalVideo && (c.phase == CallPhase.live || c.phase == CallPhase.connecting);
            return Stack(children: [
              Positioned.fill(child: backdrop),
              if (!theirVideo) Positioned.fill(child: Center(child: face)),
              if (theirVideo && c.theirMuted)
                const Positioned(top: 20, left: 0, right: 0, child: Center(child: _Chip(icon: Icons.mic_off_rounded, text: 'Muted'))),
              if (theirVideo)
                Positioned(
                  top: 18,
                  left: 20,
                  child: AnimatedOpacity(
                    opacity: _controls ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: _Chip(icon: c.theirSharing ? Icons.screen_share_outlined : Icons.circle, text: '${widget.name} · $_status'),
                  ),
                ),
              if (c.sharing)
                Positioned(
                  top: theirVideo ? 60 : 24,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _Chip(icon: Icons.screen_share_rounded, text: 'Sharing your screen', action: 'Stop', onAction: c.stopScreen, hot: true),
                  ),
                ),
              if (showPip) _pip(box.biggest, pipW, pipH, rtc),
              Positioned(
                left: 0,
                right: 0,
                bottom: 28,
                child: AnimatedSlide(
                  offset: _controls || !theirVideo ? Offset.zero : const Offset(0, 0.4),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: AnimatedOpacity(
                    opacity: _controls || !theirVideo ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Center(child: _controlsRow()),
                  ),
                ),
              ),
            ]);
          }),
        ),
      ),
    );
  }

  Widget _pip(Size area, double w, double h, RtcCallMedia rtc) {
    const pad = 16.0;
    Offset cornerPos(Alignment a) => Offset(
          a.x < 0 ? pad : area.width - w - pad,
          a.y < 0 ? pad + 40 : area.height - h - 120,
        );
    final pos = _drag ?? cornerPos(_corner);
    final dragging = _drag != null;
    return AnimatedPositioned(
      key: const ValueKey('self-view'),
      duration: dragging ? Duration.zero : const Duration(milliseconds: 420),
      curve: SpringCurve(Motion.sheet),
      left: pos.dx,
      top: pos.dy,
      width: w,
      height: h,
      child: GestureDetector(
        onPanUpdate: (d) => setState(() => _drag = (_drag ?? pos) + d.delta),
        onPanEnd: (_) {
          final at = _drag ?? pos;
          final cx = at.dx + w / 2, cy = at.dy + h / 2;
          setState(() {
            _corner = Alignment(cx < area.width / 2 ? -1 : 1, cy < area.height / 2 ? -1 : 1);
            _drag = null;
          });
          HapticFeedback.selectionClick();
        },
        child: Transform.rotate(
          angle: (_corner.x < 0 ? -1.5 : 1.5) * math.pi / 180,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
            Container(
              padding: const EdgeInsets.fromLTRB(5, 5, 5, 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFDFBF6),
                boxShadow: [BoxShadow(color: context.desk.shadow, blurRadius: 14, offset: const Offset(0, 6))],
              ),
              child: ClipRect(
                child: ValueListenableBuilder<int>(
                  valueListenable: rtc.frames,
                  builder: (_, _, _) => RTCVideoView(rtc.local,
                      mirror: rtc.mirrorLocal,
                      objectFit: c.sharing ? RTCVideoViewObjectFit.RTCVideoViewObjectFitContain : RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                ),
              ),
            ),
            const Positioned(top: -7, child: Tape(width: 44, height: 13, angle: -0.06, seed: 4)),
          ]),
        ),
      ),
    );
  }

  Widget _controlsRow() {
    final p = context.desk;
    final red = p.rust;
    if (c.phase == CallPhase.ended) return const SizedBox(height: 74);
    final live = c.phase == CallPhase.live || c.phase == CallPhase.connecting;
    return PaperSlip(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _Round(key: const ValueKey('mute'), icon: c.muted ? Icons.mic_off_rounded : Icons.mic_none_rounded, label: c.muted ? 'Unmute' : 'Mute',
              on: c.muted, onTap: c.toggleMute),
          const SizedBox(width: 14),
          _Round(key: const ValueKey('camera'), icon: c.cameraOn ? Icons.videocam_rounded : Icons.videocam_off_outlined,
              label: c.cameraOn ? 'Camera off' : 'Camera on', on: c.cameraOn, onTap: live ? c.toggleCamera : null),
          const SizedBox(width: 14),
          _Round(key: const ValueKey('share'), icon: c.sharing ? Icons.stop_screen_share_outlined : Icons.screen_share_outlined,
              label: c.sharing ? 'Stop sharing' : 'Share screen', on: c.sharing, onTap: c.phase == CallPhase.live ? _share : null),
          if (Platform.isAndroid) ...[
            const SizedBox(width: 14),
            _Round(key: const ValueKey('speaker'), icon: c.speaker ? Icons.volume_up_rounded : Icons.hearing_rounded,
                label: c.speaker ? 'Earpiece' : 'Speaker', on: c.speaker, onTap: c.toggleSpeaker),
            if (c.cameraOn && !c.sharing) ...[
              const SizedBox(width: 14),
              _Round(key: const ValueKey('flip'), icon: Icons.cameraswitch_outlined, label: 'Flip camera', onTap: c.switchCamera),
            ],
          ],
          const SizedBox(width: 22),
          _Round(key: const ValueKey('hang-up'), icon: Icons.stop_rounded, label: 'End', color: red, onTap: c.hangUp),
        ]),
      ),
    );
  }
}

/// A round inked button. Filled ones (answer, end) are coloured; toggles fill in ink when on.
class _Round extends StatefulWidget {
  const _Round({super.key, required this.icon, required this.label, this.onTap, this.color, this.on = false});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final bool on;
  @override
  State<_Round> createState() => _RoundState();
}

class _RoundState extends State<_Round> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    const size = 52.0;
    final enabled = widget.onTap != null;
    final fill = widget.color ?? (widget.on ? p.ink : (p.night ? const Color(0xFF3A302A) : const Color(0xFFF6EFE2)));
    final ink = widget.color != null || widget.on ? const Color(0xFFFFF8EC) : p.ink;
    return Semantics(
      button: true,
      label: widget.label,
      enabled: enabled,
      child: GestureDetector(
          onTapDown: enabled ? (_) => setState(() => _down = true) : null,
          onTapCancel: () => setState(() => _down = false),
          onTapUp: enabled
              ? (_) {
                  setState(() => _down = false);
                  HapticFeedback.lightImpact();
                  widget.onTap!();
                }
              : null,
          child: AnimatedScale(
            scale: _down ? 0.9 : 1,
            duration: Duration(milliseconds: _down ? 70 : 260),
            curve: _down ? Curves.easeOut : SpringCurve(Motion.release),
            child: AnimatedOpacity(
              opacity: enabled ? 1 : 0.4,
              duration: const Duration(milliseconds: 160),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.ink.withValues(alpha: 0.18), width: 1),
                  boxShadow: [BoxShadow(color: p.shadow, blurRadius: _down ? 2 : 8, offset: Offset(0, _down ? 1 : 3))],
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                  child: Icon(widget.icon, key: ValueKey(widget.icon), color: ink, size: 24),
                ),
              ),
            ),
          ),
      ),
    );
  }
}

/// Ink rings that spread from the polaroid while it rings.
class _Rings extends CustomPainter {
  _Rings(this.t, this.color, {required this.on});
  final double t;
  final Color color;
  final bool on;
  @override
  void paint(Canvas canvas, Size s) {
    if (!on) return;
    final c = s.center(Offset.zero);
    for (var k = 0; k < 3; k++) {
      final v = (t + k / 3) % 1;
      final r = 56 + v * 54;
      canvas.drawCircle(c, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1 - v) + 0.4
        ..color = color.withValues(alpha: 0.45 * (1 - v)));
    }
  }

  @override
  bool shouldRepaint(_Rings o) => o.t != t || o.on != on;
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text, this.action, this.onAction, this.hot = false});
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final bool hot;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      decoration: BoxDecoration(
        color: hot ? p.rust : const Color(0xE6FDFBF6),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: hot ? const Color(0xFFFFF8EC) : const Color(0xFF3B302A)),
        const SizedBox(width: 7),
        Text(text, style: type.small.copyWith(fontSize: 14, color: hot ? const Color(0xFFFFF8EC) : const Color(0xFF3B302A))),
        if (action != null) ...[
          const SizedBox(width: 10),
          GestureDetector(
            onTap: onAction,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(12)),
              child: Text(action!, style: type.small.copyWith(fontSize: 13.5, fontWeight: FontWeight.w600, color: const Color(0xFFFFF8EC))),
            ),
          ),
        ] else
          const SizedBox(width: 4),
      ]),
    );
  }
}

/// Mac: pick a screen or a window to share, from live thumbnails.
class _ScreenPicker extends StatefulWidget {
  const _ScreenPicker();
  @override
  State<_ScreenPicker> createState() => _ScreenPickerState();
}

class _ScreenPickerState extends State<_ScreenPicker> {
  List<DesktopCapturerSource>? _all;
  String? _error;

  @override
  void initState() {
    super.initState();
    RtcCallMedia.sources().then((v) {
      if (mounted) setState(() => _all = v);
    }, onError: (_) {
      if (mounted) setState(() => _error = 'Allow screen recording for Rankwise in System Settings › Privacy & Security, then try again.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final all = _all;
    final screens = [for (final s in all ?? const <DesktopCapturerSource>[]) if (s.type == SourceType.Screen) s];
    final windows = [for (final s in all ?? const <DesktopCapturerSource>[]) if (s.type == SourceType.Window && s.name.trim().isNotEmpty) s];
    Widget tile(DesktopCapturerSource s) => _SourceTile(source: s, onTap: () => Navigator.pop(context, s));
    return Dialog(
      backgroundColor: p.night ? const Color(0xFF2B231E) : const Color(0xFFFBF6EC),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Share your screen', style: type.name),
            const SizedBox(height: 14),
            if (_error != null) Text(_error!, style: type.small),
            if (all == null && _error == null) const Expanded(child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
            if (all != null)
              Expanded(
                child: ListView(children: [
                  if (screens.isNotEmpty) ...[
                    StampText('SCREENS', color: p.rust),
                    const SizedBox(height: 8),
                    Wrap(spacing: 14, runSpacing: 14, children: [for (final s in screens) tile(s)]),
                    const SizedBox(height: 18),
                  ],
                  if (windows.isNotEmpty) ...[
                    StampText('WINDOWS', color: p.rust),
                    const SizedBox(height: 8),
                    Wrap(spacing: 14, runSpacing: 14, children: [for (final s in windows) tile(s)]),
                  ],
                ]),
              ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: type.small)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SourceTile extends StatefulWidget {
  const _SourceTile({required this.source, required this.onTap});
  final DesktopCapturerSource source;
  final VoidCallback onTap;
  @override
  State<_SourceTile> createState() => _SourceTileState();
}

class _SourceTileState extends State<_SourceTile> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final type = context.deskType;
    final thumb = widget.source.thumbnail;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _hover ? 1.03 : 1,
          duration: const Duration(milliseconds: 160),
          child: Container(
            width: 200,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFFDFBF6),
              border: Border.all(color: _hover ? p.rust : const Color(0x22000000), width: _hover ? 2 : 1),
              boxShadow: [BoxShadow(color: p.shadow, blurRadius: _hover ? 10 : 4, offset: const Offset(0, 2))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AspectRatio(
                aspectRatio: 16 / 10,
                child: thumb == null || thumb.isEmpty
                    ? const ColoredBox(color: Color(0xFFE9E1D2))
                    : Image.memory(thumb, fit: BoxFit.cover, gaplessPlayback: true),
              ),
              const SizedBox(height: 6),
              Text(widget.source.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: type.small.copyWith(fontSize: 13, color: const Color(0xFF3B302A))),
            ]),
          ),
        ),
      ),
    );
  }
}
