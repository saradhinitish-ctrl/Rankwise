import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, Material, MaterialType, TextInputType;

import '../../margin/desk_session.dart';
import '../../margin/shield.dart';
import '../../margin/thread.dart';
import '../../margin/link_preview.dart';
import '../../margin/words.g.dart';
import '../../health/export.dart';
import '../../health/health.dart';
import '../../health/report.dart';
import '../../sync/pairing.dart';
import 'media_view.dart';
import 'call_view.dart';
import '../widgets/page_turn.dart' show SettleIn;
import 'desk_art.dart';
import 'shared_desk_view.dart';
import 'beacon_strip.dart';
import 'looks.dart' show LookChoice;
import 'thread_view.dart';
import 'together_view.dart';
import 'keepsakes_view.dart';

/// What the private area shows once unlocked: pairing until both people are set up, then the conversation (10).
class DeskHost extends StatefulWidget {
  const DeskHost({super.key, required this.session, required this.onLock, this.name = '', this.restoreWords, this.openingStatus});

  /// The header title of the notes: a study notebook, not a person.
  static const title = 'Doubt notes';
  final DeskSession session;
  final VoidCallback onLock;

  /// Prefilled after a forgotten-PIN reset (17A.3): the phrase was just typed, so the restore starts with it.
  final List<String>? restoreWords;

  /// The other person's name as shown in the header.
  final String name;
  final String? openingStatus;

  @override
  State<DeskHost> createState() => _DeskHostState();
}

class _DeskHostState extends State<DeskHost> {
  DeskSession get s => widget.session;

  StreamSubscription<String>? _attempts;

  @override
  void initState() {
    super.initState();
    s.addListener(_changed);
    // Screenshot shield for as long as the private area is on screen; attempts are told to the other side.
    unawaited(Shield.set(true));
    if (Platform.isAndroid) _attempts = Shield.attempts.listen((k) => s.together?.captured(k));
    WidgetsBinding.instance.addObserver(_life);
    // The look is kept per device, beside the notes.
    LookChoice.load(s.dir);
    WidgetsBinding.instance.addPostFrameCallback((_) => _stepShown = true);
  }

  @override
  void dispose() {
    s.removeListener(_changed);
    unawaited(_attempts?.cancel());
    unawaited(Shield.set(false));
    WidgetsBinding.instance.removeObserver(_life);
    _box.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// The keepsakes box over the notes.
  final _box = ValueNotifier(false);

  /// The lamp on their side: in the notes (window active) or open in the background.
  late final _life = _Life((on) => s.foreground(on));

  @override
  Widget build(BuildContext context) {
    if (s.step == DeskStep.ready && s.thread != null) {
      final ks = s.keepsakes;
      final view = ThreadView(
        thread: s.thread!,
        headerExtras: ks == null ? null : KeepsakeCues(keepsakes: ks, presence: s.presence?.theirs, onOpen: () => _box.value = true),
        lineActions: ks == null ? null : (l) => keepsakeActions(ks, l),
        // Never a person's name (Kira): the notes are titled like a study notebook.
        name: widget.name.isNotEmpty ? widget.name : DeskHost.title,
        onLock: widget.onLock,
        onDevices: () => showDevices(context, s),
        onDesk: s.desk == null ? null : () => showSharedDesk(context, s.desk!, kit: s.media),
        safetySeed: s.state?.pid ?? 'rankwise',
        onCall: s.call == null ? null : (video) => s.call!.start(video: video),
        linkPreviews: fetchPreview,
      );
      final kit = s.media;
      final Widget boxed = ks == null ? view : KeepsakesLayer(keepsakes: ks, thread: s.thread!, open: _box, changeDecoy: s.changeDecoy, child: view);
      final Widget withKit = kit == null ? boxed : MediaScope(kit: kit, child: DropIn(kit: kit, child: boxed));
      final g = s.together;
      final Widget withDesk = g == null ? withKit : TogetherLayer(together: g, kit: kit, locate: s.locate, child: withKit);
      final Widget withCall = s.call == null ? withDesk : CallLayer(call: s.call!, name: view.name, onExit: widget.onLock, child: withDesk);
      final inbox = s.beacons;
      final Widget withMedia = inbox == null
          ? withCall
          : Stack(children: [
              Positioned.fill(child: withCall),
              Positioned(top: 56, left: 0, right: 0, child: SafeArea(bottom: false, child: BeaconStrip(inbox: inbox))),
            ]);
      if (s.requests.isEmpty) return withMedia;
      final r = s.requests.first;
      return Stack(children: [
        Positioned.fill(child: withMedia),
        Positioned(
          top: 64,
          left: 0,
          right: 0,
          child: Center(
            child: GestureDetector(
              key: const ValueKey('restore-banner'),
              onTap: () => showDevices(context, s),
              child: Tape(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Text('Restore request from ${r.rootId == s.myRootId ? 'your' : 'their'} new ${r.cert.platform == 'android' ? 'phone' : 'Mac'}',
                    style: context.deskType.small),
              )),
            ),
          ),
        ),
      ]);
    }
    return Stack(children: [
      const Positioned.fill(child: DeskBoard()),
      Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            // Each step of linking settles onto the board in place of the last one, rather than cutting over.
            child: SettleIn(
              key: ValueKey(widget.openingStatus == null ? s.step : 'opening'),
              play: _stepShown,
              child: widget.openingStatus == null ? _step(context) : _Note(seed: 5, children: [_Pen(widget.openingStatus!)]),
            ),
          ),
        ),
      ),
      Positioned(top: 8, right: 8, child: _Tap(icon: Icons.lock_outline_rounded, label: 'Lock', onTap: widget.onLock)),
    ]);
  }

  /// True after the first frame, so the step shown when the room opens just shows and later steps settle in.
  bool _stepShown = false;

  Widget _step(BuildContext context) => switch (s.step) {
        DeskStep.notConfigured => _Note(seed: 1, children: [
            const _Title('Not set up yet'),
            const _Body('This build has no sync settings. Add the settings file and build again (see SETUP in the repository).'),
          ]),
        DeskStep.welcome => _Welcome(session: s, restoreWords: widget.restoreWords),
        DeskStep.waiting => s.lonely ? _Welcome(session: s, lonely: true) : _Waiting(session: s),
        DeskStep.safety => _Safety(session: s),
        DeskStep.consent => _Consent(session: s),
        DeskStep.phrase => _Phrase(session: s),
        DeskStep.removed => _Note(seed: 4, children: [const _Title('Unlinked'), _Body(W.removedNote)]),
        DeskStep.ready => const _Note(seed: 5, children: [_Pen('opening…')]),
        DeskStep.restoring => const _Note(seed: 6, children: [
            _Title('Waiting for a yes'),
            _Body('Open the area on another of your devices, or ask them to open it on theirs, and approve "Restore request". Everything comes back once one device says yes.'),
            SizedBox(height: 12),
            _Pen('waiting…'),
          ]),
      };
}

// ---------------------------------------------------------------- steps

class _Welcome extends StatefulWidget {
  const _Welcome({required this.session, this.restoreWords, this.lonely = false});
  final DeskSession session;

  /// Shown on a device alone in a pair it never chose to start: typing a code leaves that pair.
  final bool lonely;
  final List<String>? restoreWords;
  @override
  State<_Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<_Welcome> {
  final code = TextEditingController();
  bool busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } finally {
      // Never leave Continue greyed out with nothing said.
      if (mounted) setState(() => busy = false);
    }
  }

  /// Shown only after a long press on the title: start a pair, or restore with the 12 words. The other person only
  /// ever sees the space for the code (Kira, 16 Dec).
  late bool more = widget.restoreWords != null;

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    return _Note(seed: 2, children: [
      GestureDetector(
        key: const ValueKey('pair-more'),
        onLongPress: () => setState(() => more = !more),
        child: const _Title('Enter code'),
      ),
      _CodeField(controller: code, onSubmit: (_) => _go(), onChanged: (_) => setState(() {})),
      const SizedBox(height: 14),
      _Button(key: const ValueKey('pair-join'), label: 'Continue', onTap: busy || Pairing.normalise(code.text) == null ? null : _go),
      if (s.error != null) _Error(s.error!),
      if (more) ...[
        const SizedBox(height: 26),
        _Button(key: const ValueKey('pair-start'), label: 'Start, and show a code', dark: false,
            onTap: busy ? null : () => _run(widget.lonely ? s.keepStart : s.invite)),
        const SizedBox(height: 18),
        const _Pen('or restore with your 12 words'),
        const SizedBox(height: 6),
        _PhraseField(controller: words, onChanged: (_) => setState(() {})),
        const SizedBox(height: 10),
        _Button(key: const ValueKey('restore-go'), label: 'Ask to restore', dark: false,
            onTap: busy || _words().length != 12 ? null : () => _run(() => s.restore(_words()))),
      ],
    ]);
  }

  late final words = TextEditingController(text: widget.restoreWords?.join(' ') ?? '');
  List<String> _words() => words.text.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.isNotEmpty).toList();

  void _go() => _run(() => widget.session.enter(code.text));
}

class _Waiting extends StatefulWidget {
  const _Waiting({required this.session});
  final DeskSession session;
  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting> {
  String? mine; // a code for one more of my own devices, made here while the other person has not joined yet
  bool more = false;
  String? confirm;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final c = session.code;
    return _Note(seed: 3, children: [
      // Long press: this device joined as the wrong person; one tap switches it, no code (hidden, Kira 16 Dec).
      GestureDetector(key: const ValueKey('waiting-more'), onLongPress: () => setState(() => more = !more), child: const _Title('Waiting')),
      if (more) ...[
        // Which device is the other person's: this one, or one of the others listed (only the person holding them knows).
        _Button(key: const ValueKey('waiting-switch'), label: 'This device is theirs', dark: false, onTap: session.switchSides),
        for (final m in session.otherOwn) ...[
          const SizedBox(height: 10),
          _Body('${m.platform == 'android' ? 'A phone' : 'A Mac'}, added ${_ago(m.cert.created)}, ${_seen(m)}.'),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _Button(
              key: ValueKey('waiting-remove-${m.uid}'),
              label: confirm == m.uid ? 'Tap again: remove it for good' : 'Remove this device',
              dark: false,
              onTap: () {
                if (confirm != m.uid) {
                  setState(() => confirm = m.uid);
                } else {
                  setState(() => confirm = null);
                  session.removeOwn(m);
                }
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _Button(
              key: ValueKey('waiting-mark-${m.uid}'),
              label: session.marked.contains(m.uid) ? 'Sent. It switches when their phone opens the notes.' : 'It is the other person\'s phone',
              dark: false,
              onTap: session.marked.contains(m.uid) ? null : () => session.markTheirs(m),
            ),
          ),
        ],
        const SizedBox(height: 14),
      ],
      if (c != null) ...[
        const _Body('Waiting for the other person to enter this code. It works once, for 3 weeks. The notes open here as soon as they do.'),
        const SizedBox(height: 16),
        Center(child: _BigCode(c)),
      ] else ...[
        _Body(switch (session.starter) {
          true => 'Waiting for the other person to enter your code.',
          false => 'Code accepted. Opening the conversation…',
          null => 'Checking…',
        }),
      ],
      const SizedBox(height: 16),
      const _Pen('checking every few seconds'),
      // After "is theirs": quiet status. The mark stays in their phone's box until it is read; nothing to repeat.
      if (session.marked.isNotEmpty) ...[
        const SizedBox(height: 8),
        const _Pen('sent: their phone switches next time it opens the notes'),
      ],
      const SizedBox(height: 22),
      // Your own phone or laptop can join now, without waiting for the other person.
      if (mine != null) ...[
        const _Body('This code is only for your own phone or Mac. Never give it to the other person. On your device: open this page, tick "This is my device" and type:'),
        const SizedBox(height: 10),
        Center(child: _BigCode(mine!)),
      ] else
        _Button(key: const ValueKey('link-mine'), label: 'Link another of my devices', dark: false, onTap: () async {
          final code = await session.linkCode();
          if (mounted) setState(() => mine = code);
        }),
      if (session.error != null) _Error(session.error!),
    ]);
  }
}

/// "last seen 3 h ago", or that nothing newer than the join is known (a device on an older build does not report).
String _seen(Member m) {
  final at = m.lastActive;
  if (at == null) return 'no activity known';
  final joined = DateTime.fromMillisecondsSinceEpoch(m.cert.created);
  if (at.difference(joined) < const Duration(minutes: 5)) return 'no activity seen since it joined';
  final d = DateTime.now().difference(at);
  if (d.inMinutes < 2) return 'seen just now';
  if (d.inHours < 1) return 'last seen ${d.inMinutes} min ago';
  if (d.inDays < 1) return 'last seen ${d.inHours} h ago';
  return 'last seen ${d.inDays} d ago';
}

String _ago(int createdMs) {
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(createdMs));
  if (d.inHours < 1) return 'just now';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

class _Safety extends StatelessWidget {
  const _Safety({required this.session});
  final DeskSession session;
  @override
  Widget build(BuildContext context) {
    final sc = session.safety;
    final t = context.deskType;
    return _Note(seed: 6, children: [
      const _Title('Compare'),
      const _Body('Both screens should show the same four pictures and twelve digits. Check them side by side or on a call.'),
      const SizedBox(height: 16),
      if (sc != null) ...[
        Row(
          key: const ValueKey('safety-emojis'),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [for (final e in sc.emojis) Padding(padding: const EdgeInsets.symmetric(horizontal: 9), child: Text(e, style: t.emoji.copyWith(fontSize: 34)))],
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            [for (var i = 0; i < sc.digits.length; i += 4) sc.digits.substring(i, math.min(i + 4, sc.digits.length))].join(' '),
            style: t.stampT.copyWith(fontSize: 20, color: context.desk.ink, letterSpacing: 2),
          ),
        ),
      ],
      const SizedBox(height: 18),
      _Button(key: const ValueKey('safety-match'), label: 'They match', onTap: session.confirmSafety),
      const SizedBox(height: 8),
      const _Body("If they don't match, don't continue: close this and start again."),
    ]);
  }
}

class _Consent extends StatelessWidget {
  const _Consent({required this.session});
  final DeskSession session;
  @override
  Widget build(BuildContext context) {
    final agreed = session.state?.consented ?? false;
    return _Note(seed: 7, children: [
      const _Title('Before you finish'),
      const _Body('You both have to agree to this:'),
      const SizedBox(height: 10),
      for (final line in [W.consentErase, W.consentWipe, W.consentSee])
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const _Pen('–  '), Expanded(child: _Body(line))]),
        ),
      const SizedBox(height: 8),
      if (!agreed)
        _Button(key: const ValueKey('consent-agree'), label: 'I agree', onTap: session.agree)
      else
        const _Pen('agreed · waiting for the other device'),
      if (session.error != null) _Error(session.error!),
    ]);
  }
}

/// The 12-word recovery phrase, shown once, then confirmed by picking 3 words (10.1 step 5).
class _Phrase extends StatefulWidget {
  const _Phrase({required this.session});
  final DeskSession session;
  @override
  State<_Phrase> createState() => _PhraseState();
}

class _PhraseState extends State<_Phrase> {
  List<String>? words;
  late final List<int> ask = (List.generate(12, (i) => i)..shuffle(math.Random.secure())).take(3).toList()..sort();
  bool checking = false;
  final picked = <int, String>{};

  @override
  void initState() {
    super.initState();
    widget.session.phrase().then((w) => mounted ? setState(() => words = w) : null);
  }

  @override
  Widget build(BuildContext context) {
    final w = words;
    final t = context.deskType;
    if (w == null) return const _Note(seed: 8, children: [_Pen('…')]);
    if (!checking) {
      return _Note(seed: 8, children: [
        const _Title('Your recovery words'),
        const _Body('Write these 12 words on paper and keep them somewhere safe. They bring your history back if every device of yours is lost. They are shown only once.'),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 8, children: [
          for (final (i, x) in w.indexed)
            SizedBox(width: 120, child: Text('${i + 1}. $x', style: t.stampT.copyWith(fontSize: 15, color: context.desk.ink, letterSpacing: 0.3))),
        ]),
        const SizedBox(height: 18),
        _Button(key: const ValueKey('phrase-written'), label: "I've written them down", onTap: () => setState(() => checking = true)),
      ]);
    }
    final rng = math.Random(w.join().hashCode);
    return _Note(seed: 9, children: [
      const _Title('Check'),
      const _Body('Pick the right word for each number.'),
      const SizedBox(height: 12),
      for (final i in ask) ...[
        _Pen('word ${i + 1}'),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final opt in ({w[i], w[(i + 3) % 12], w[(i + 7) % 12]}.toList()..shuffle(rng)))
            _Chip(key: ValueKey('pick-$i-$opt'), label: opt, on: picked[i] == opt, onTap: () => setState(() => picked[i] = opt)),
        ]),
        const SizedBox(height: 10),
      ],
      _Button(
        key: const ValueKey('phrase-done'),
        label: 'Finish',
        onTap: ask.every((i) => picked[i] == w[i]) ? widget.session.phraseWritten : null,
      ),
      if (picked.length == 3 && !ask.every((i) => picked[i] == w[i]))
        TextButtonLink(label: 'Show the words again', onTap: () => setState(() {
              checking = false;
              picked.clear();
            })),
    ]);
  }
}

/// Devices (10.2, 10.3, 27.9): every linked device of both people; link one more of mine; unlink any.
Future<void> showDevices(BuildContext context, DeskSession s) => Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0x66000000),
      pageBuilder: (c, a, b) => FadeTransition(opacity: a, child: _Devices(session: s)),
    ));

class _Devices extends StatefulWidget {
  const _Devices({required this.session});
  final DeskSession session;
  @override
  State<_Devices> createState() => _DevicesState();
}

class _DevicesState extends State<_Devices> {
  String? code;
  final Set<String> granted = {};
  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final mine = s.myRootId;
    final t = context.deskType;
    Widget action(String key, String label, Color color, Future<void> Function() onTap) => GestureDetector(
          key: ValueKey(key),
          onTap: () async {
            await onTap();
            if (mounted) setState(() {});
          },
          child: Text(label, style: t.script.copyWith(fontSize: t.penAt(18), color: color)),
        );
    Widget row(Member m) {
      final other = m.uid != s.state?.uid;
      final myOther = other && m.rootId == mine;
      final isHeld = s.held.contains(m.uid);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(m.platform == 'android' ? Icons.phone_android_rounded : Icons.laptop_mac_rounded, size: 20, color: context.desk.icon),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m.name ?? m.platform ?? 'Device'}${m.uid == s.state?.uid ? '  (this one)' : ''}${isHeld ? '  (on hold)' : ''}', style: t.small),
              if (m.lastActive != null) Text(_ago(m.lastActive!), style: t.script.copyWith(fontSize: t.penAt(17))),
              if (other)
                Wrap(spacing: 14, runSpacing: 2, children: [
                  action('reset-${m.uid}', granted.contains(m.uid) ? 'PIN reset allowed' : 'Reset PIN', context.desk.icon, () async {
                    await s.resetPin(m);
                    granted.add(m.uid);
                  }),
                  // Lost device (kill switch): hold keeps this device's notes shut even to the right PIN until released.
                  if (myOther)
                    action('hold-${m.uid}', isHeld ? 'Release hold' : 'Lost? Hold it', context.desk.icon, () => s.hold(m, !isHeld)),
                  action('unlink-${m.uid}', myOther ? 'Lost? Remove and erase' : 'Remove and erase', context.desk.rust, () => s.unlink(m.uid)),
                ]),
            ]),
          ),
        ]),
      );
    }
    final own = s.members.where((m) => m.rootId == mine).toList();
    final theirs = s.members.where((m) => m.rootId != mine).toList();
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: GestureDetector(
          onTap: () {},
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(child: _Note(seed: 11, children: [
              const _Title('Devices'),
              for (final r in s.requests) ...[
                _Body('Restore request from a new ${r.cert.platform == 'android' ? 'phone' : 'Mac'} (${r.rootId == mine ? 'yours' : 'theirs'}).'),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: _Button(key: ValueKey('approve-${r.uid}'), label: 'Approve', onTap: () async {
                    await s.approve(r);
                    if (mounted) setState(() {});
                  })),
                  const SizedBox(width: 10),
                  Expanded(child: _Button(key: ValueKey('decline-${r.uid}'), label: 'Decline', dark: false, onTap: () async {
                    await s.decline(r.uid);
                    if (mounted) setState(() {});
                  })),
                ]),
                const SizedBox(height: 12),
              ],
              const _Pen('yours'),
              for (final m in own) row(m),
              const SizedBox(height: 10),
              const _Pen('theirs'),
              for (final m in theirs) row(m),
              const SizedBox(height: 14),
              if (code != null) ...[
                const _Body('On the new device: open this page, tick "This is my device" and type:'),
                const SizedBox(height: 10),
                Center(child: _BigCode(code!)),
              ] else if (own.length < maxDevicesPerPerson)
                _Button(key: const ValueKey('link-device'), label: 'Link a device', onTap: () async {
                  final c = await s.linkCode();
                  if (mounted) setState(() => code = c);
                })
              else
                const _Body('You have 3 devices linked, the most allowed. Remove one to add another.'),
              if (s.error != null) _Error(s.error!),
              if (s.thread != null) ...[
                const SizedBox(height: 18),
                const _Pen('disappearing'),
                const SizedBox(height: 4),
                const _Body('New lines disappear this long after they are sent, or after they are read on the other side. Applies to both of you.'),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final d in Thread.disappearChoices)
                    _Chip(
                      key: ValueKey('disappear-${d.inHours}'),
                      label: switch (d.inHours) { 0 => 'Off', 24 => '24 hours', 168 => '7 days', _ => '90 days' },
                      on: s.thread!.disappearAfter == d,
                      onTap: () => setState(() => s.thread!.setDisappearing(d)),
                    ),
                ]),
              ],
              if (s.watch != null && s.cueChoices.isNotEmpty) ...[
                const SizedBox(height: 18),
                const _Pen('pings'),
                const SizedBox(height: 4),
                _Check(
                  key: const ValueKey('ping-here'),
                  value: s.watch!.pingHere,
                  label: 'Ping on this device',
                  onChanged: (v) async {
                    await s.setPingSettings(pingHere: v);
                    if (mounted) setState(() {});
                  },
                ),
                if (s.platform == 'android') ...[
                  const SizedBox(height: 6),
                  _Check(
                    key: const ValueKey('stay-connected'),
                    value: s.watch!.stay,
                    label: 'Stay connected in the background',
                    onChanged: (v) async {
                      await s.setPingSettings(stay: v);
                      if (mounted) setState(() {});
                    },
                  ),
                  const _Body('Off: nothing shows but a ping, and pings can be late when Rankwise has been closed for a while. On: pings come at once, and Android always shows a small study notice.'),
                ],
                const SizedBox(height: 8),
                const _Body('Pings look like study reminders. Pick a cue: a ping always mentions it, and real reminders never do. Keep it to yourself.'),
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final c in s.cueChoices)
                    _Chip(
                      key: ValueKey('cue-$c'),
                      label: c,
                      on: s.watch!.cue == c,
                      onTap: () async {
                        await s.setPingSettings(cue: c);
                        if (mounted) setState(() {});
                      },
                    ),
                ]),
                if (s.watch!.cue == null) const _Body('No pings until you pick one.'),
              ],
              if (s.health != null) ...[
                const SizedBox(height: 18),
                GestureDetector(key: const ValueKey('open-health'), onTap: () => showHealth(context, s), child: Text('Health →', style: t.script.copyWith(color: context.desk.icon))),
              ],
              if (s.onEraseEverything != null) ...[
                const SizedBox(height: 22),
                const _Pen('erase'),
                const SizedBox(height: 4),
                const _Body('Erases every line, every key and every device of both of you, and the server copy. It cannot be undone, and the other person is not asked.'),
                const SizedBox(height: 10),
                HoldToErase(onErase: s.onEraseEverything!),
              ],
            ])),
          ),
        ),
      ),
    );
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 2) return 'active now';
    if (d.inHours < 1) return 'active ${d.inMinutes} min ago';
    if (d.inDays < 1) return 'active ${d.inHours} h ago';
    return 'active ${d.inDays} d ago';
  }
}

// ---------------------------------------------------------------- paper pieces

class _Note extends StatelessWidget {
  const _Note({required this.children, required this.seed});
  final List<Widget> children;
  final int seed;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return Transform.rotate(
      angle: ((seed % 5) - 2) * 0.25 * math.pi / 180,
      child: CustomPaint(
        painter: NotePainter(face: p.night ? p.strip : p.her, seed: seed * 977, p: p, amp: 2.2, lift: 1.3),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(26, 24, 26, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(text, style: context.deskType.name.copyWith(fontSize: 28)));
}

class _Body extends StatelessWidget {
  const _Body(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: context.deskType.small.copyWith(fontSize: 16, height: 1.4));
}

class _Pen extends StatelessWidget {
  const _Pen(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: context.deskType.script);
}

class _Error extends StatelessWidget {
  const _Error(this.code);
  final String code;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(
          switch (code) {
            'bad-code' => "That code doesn't work. Check the digits.",
            'expired' => 'That code has run out. Make a new one.',
            'full' => 'Already 3 devices. Remove one first.',
            'taken' => 'That code belongs to a pair that is already complete.',
            'own-device-code' => 'That code is for adding your own device: tick "This is my device".',
            'not-own-device-code' => 'That code is for the other person, not for adding your own device.',
            'offline' => "Can't reach the server. Check the connection and try again.",
            'bad-phrase' => "Those 12 words don't match any pair. Check each word.",
            'pending' => 'A request from this device is already waiting for a yes.',
            'failed' => "That didn't go through. Try again in a moment.",
            _ => 'Something went wrong ($code).',
          },
          style: context.deskType.script.copyWith(fontSize: context.deskType.penAt(19), color: context.desk.rust),
        ),
      );
}

class _BigCode extends StatelessWidget {
  const _BigCode(this.code);
  final String code;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => Clipboard.setData(ClipboardData(text: code)),
        child: StampText(Pairing.show(code), key: const ValueKey('pair-code'), color: context.desk.rust, seed: 7, size: 26),
      );
}

class _CodeField extends StatelessWidget {
  const _CodeField({required this.controller, required this.onSubmit, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onSubmit, onChanged;
  @override
  Widget build(BuildContext context) => PaperSlip(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Material(
            type: MaterialType.transparency,
            child: TextField(
              key: const ValueKey('pair-code-field'),
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')), LengthLimitingTextInputFormatter(19)],
              style: context.deskType.stampT.copyWith(fontSize: 20, color: context.desk.ink, letterSpacing: 2),
              decoration: InputDecoration(border: InputBorder.none, hintText: '0000 0000 0000 0000', hintStyle: context.deskType.stampT.copyWith(fontSize: 20, color: context.desk.pencil.withValues(alpha: 0.5), letterSpacing: 2)),
              onChanged: onChanged,
              onSubmitted: onSubmit,
            ),
          ),
        ),
      );
}

class _PhraseField extends StatelessWidget {
  const _PhraseField({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => PaperSlip(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Material(
            type: MaterialType.transparency,
            child: TextField(
              key: const ValueKey('restore-words'),
              controller: controller,
              minLines: 3,
              maxLines: 4,
              autocorrect: false,
              enableSuggestions: false,
              style: context.deskType.small.copyWith(color: context.desk.ink),
              decoration: InputDecoration(border: InputBorder.none, hintText: 'the 12 words, in order',
                  hintStyle: context.deskType.small.copyWith(color: context.desk.pencil.withValues(alpha: 0.5))),
              onChanged: onChanged,
            ),
          ),
        ),
      );
}

class _Button extends StatelessWidget {
  const _Button({super.key, required this.label, required this.onTap, this.dark = true});
  final String label;
  final VoidCallback? onTap;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    final on = onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: on ? 1 : 0.45,
          child: CustomPaint(
            painter: NotePainter(face: dark ? p.mine : p.strip, seed: label.hashCode & 0xffff, p: p, dark: dark, lift: 1.1),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: Center(child: Text(label, style: context.deskType.small.copyWith(fontSize: 17, color: dark ? p.mineInk : p.ink))),
            ),
          ),
        ),
      ),
    );
  }
}

class TextButtonLink extends StatelessWidget {
  const TextButtonLink({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: GestureDetector(onTap: onTap, child: Text(label, style: context.deskType.script.copyWith(decoration: TextDecoration.underline))),
      );
}

class _Check extends StatelessWidget {
  const _Check({super.key, required this.value, required this.label, required this.onChanged});
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => onChanged(!value),
        behavior: HitTestBehavior.opaque,
        child: Row(children: [
          Icon(value ? Icons.check_box_outlined : Icons.check_box_outline_blank_rounded, size: 22, color: context.desk.icon),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: context.deskType.small)),
        ]),
      );
}

class _Chip extends StatelessWidget {
  const _Chip({super.key, required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: on ? p.rust : p.pencil.withValues(alpha: 0.3), width: on ? 2 : 1))),
        child: Text(label, style: context.deskType.stampT.copyWith(fontSize: 15, color: p.ink)),
      ),
    );
  }
}

class _Tap extends StatelessWidget {
  const _Tap({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(onTap: onTap, child: Padding(padding: const EdgeInsets.all(10), child: Icon(icon, size: 22, color: context.desk.icon))),
      );
}

/// Owns one [DeskSession] while the private area is unlocked; locking disposes it (keys are zeroed by the caller).
class DeskLoader extends StatefulWidget {
  const DeskLoader({super.key, required this.create, required this.onLock, this.onClosed, this.restoreWords, this.startInvite = false});
  final DeskSession Function() create;
  final List<String>? restoreWords;
  final bool startInvite;

  /// Called when the private area closes on this device (pings may show again, 14.3).
  final VoidCallback? onClosed;
  final VoidCallback onLock;
  @override
  State<DeskLoader> createState() => _DeskLoaderState();
}

class _DeskLoaderState extends State<DeskLoader> {
  late final DeskSession s = widget.create();
  late final Future<void> _opening;

  @override
  void initState() {
    super.initState();
    _opening = _open();
  }

  Future<void> _open() async {
    await s.open();
    if (mounted && widget.startInvite && s.step == DeskStep.welcome) await s.invite();
  }

  @override
  void dispose() {
    s.dispose();
    widget.onClosed?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _opening,
    builder: (context, snapshot) => DeskHost(
      session: s,
      onLock: widget.onLock,
      restoreWords: widget.restoreWords,
      openingStatus: snapshot.hasError
          ? 'Couldn’t open. Lock this page and try again.'
          : snapshot.connectionState == ConnectionState.done ? null : 'Opening…',
    ),
  );
}

/// Erase everything (17.1): hold for 3 seconds while a ring fills; a tick each second, release early to cancel.
class HoldToErase extends StatefulWidget {
  const HoldToErase({super.key, required this.onErase, this.hold = const Duration(seconds: 3)});
  final Future<void> Function() onErase;
  final Duration hold;
  @override
  State<HoldToErase> createState() => HoldToEraseState();
}

class HoldToEraseState extends State<HoldToErase> with SingleTickerProviderStateMixin {
  late final AnimationController ring = AnimationController(vsync: this, duration: widget.hold)
    ..addListener(_tick)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && !_fired) {
        _fired = true;
        HapticFeedback.heavyImpact();
        widget.onErase();
      }
    });
  bool _fired = false;
  int _lastSecond = 0;

  void _tick() {
    final sec = (ring.value * widget.hold.inMilliseconds) ~/ 1000;
    if (sec > _lastSecond && sec < widget.hold.inSeconds) {
      _lastSecond = sec;
      HapticFeedback.mediumImpact();
    }
    setState(() {});
  }

  void _down() {
    if (_fired) return;
    _lastSecond = 0;
    HapticFeedback.mediumImpact();
    ring.forward(from: 0);
  }

  void _up() {
    if (_fired) return;
    ring.stop();
    ring.animateBack(0, duration: const Duration(milliseconds: 200));
  }

  @override
  void dispose() {
    ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk;
    return Semantics(
      button: true,
      label: 'Erase everything, hold for 3 seconds',
      child: GestureDetector(
        key: const ValueKey('erase-hold'),
        onTapDown: (_) => _down(),
        onTapUp: (_) => _up(),
        onTapCancel: _up,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 54,
            height: 54,
            child: CustomPaint(
              painter: _RingPainter(ring.value, p.rust, p.pencil.withValues(alpha: 0.25)),
              child: Center(child: Icon(Icons.delete_forever_rounded, color: p.rust, size: 26)),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(child: Text(_fired ? 'Erasing…' : 'Hold to erase everything, for both of you', style: context.deskType.small.copyWith(color: p.rust))),
        ]),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.t, this.on, this.off);
  final double t;
  final Color on, off;
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(3, 3, s.width - 6, s.height - 6);
    c.drawArc(r, 0, math.pi * 2, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = off);
    c.drawArc(r, -math.pi / 2, math.pi * 2 * t, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..color = on);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.t != t;
}


// ---------------------------------------------------------------- health (24)

Future<void> showHealth(BuildContext context, DeskSession s, {Future<String> Function(Map<String, Object?>, String)? write, Future<void> Function(String)? copy}) =>
    Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: true,
      barrierColor: const Color(0x66000000),
      pageBuilder: (c, a, b) => FadeTransition(opacity: a, child: HealthPage(session: s, write: write, copy: copy)),
    ));

/// Inks for the dots: pressed into the paper rather than traffic-light bright, and never the only signal (each
/// cell also says its state to screen readers, and the detail names it in words).
Color levelInk(Level l, DeskPalette p) => switch (l) {
      Level.green => const Color(0xFF4F7A45),
      Level.amber => const Color(0xFFC08A1E),
      Level.red => p.rust,
      Level.none => p.pencil.withValues(alpha: 0.35),
    };

String levelWord(Level l) => switch (l) { Level.green => 'fine', Level.amber => 'needs a look', Level.red => 'not working', Level.none => 'no report yet' };

class HealthPage extends StatefulWidget {
  const HealthPage({super.key, required this.session, this.write, this.copy, this.now, this.devices});
  final DeskSession session;
  final Future<String> Function(Map<String, Object?> json, String md)? write;
  final Future<void> Function(String md)? copy;
  final DateTime Function()? now;

  /// Snapshot tests set the columns directly; the app reads them from the session.
  final List<Labelled> Function()? devices;
  @override
  State<HealthPage> createState() => HealthPageState();
}

class HealthPageState extends State<HealthPage> {
  ({int col, Part part})? picked;
  String? note;

  Health get h => widget.session.health!;

  @override
  void initState() {
    super.initState();
    h.addListener(_changed);
  }

  @override
  void dispose() {
    h.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  Future<({Map<String, Object?> json, String md})> build0() async {
    final j = reportJson(me: h, devices: (widget.devices ?? widget.session.healthDevices)(), pairHash: await widget.session.pairHash(), now: (widget.now ?? DateTime.now)());
    return (json: j, md: reportMd(j));
  }

  static String _clock(DateTime t) {
    final hh = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$hh:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.desk, t = context.deskType;
    final ds = (widget.devices ?? widget.session.healthDevices)();
    final all = overall(ds);
    final pick = picked;
    Widget dot(Level l, {double size = 14}) => CustomPaint(size: Size.square(size), painter: _InkDot(levelInk(l, p), filled: l != Level.none));
    final cell = pick == null || pick.col >= ds.length ? null : (d: ds[pick.col], s: ds[pick.col].d.parts[pick.part]);
    final code = cell?.s?.lastCode == null ? null : HCode.byId(cell!.s!.lastCode!);
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: GestureDetector(
          onTap: () {},
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(child: _Note(seed: 17, children: [
              const _Title('Health'),
              Row(children: [
                Semantics(label: 'Overall: ${levelWord(all)}', child: dot(all, size: 22)),
                const SizedBox(width: 10),
                Expanded(child: Text(verdict(ds), key: const ValueKey('health-verdict'), style: t.small.copyWith(fontSize: 17))),
              ]),
              const SizedBox(height: 16),
              // The grid: one row per part, one column per device of both people.
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Table(
                  defaultColumnWidth: const IntrinsicColumnWidth(),
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [
                    TableRow(children: [
                      const SizedBox(),
                      for (final x in ds)
                        Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 6), child: Text(x.label, style: t.script.copyWith(fontSize: t.penAt(16)))),
                    ]),
                    for (final part in Part.values)
                      TableRow(children: [
                        Padding(padding: const EdgeInsets.only(right: 10, top: 3, bottom: 3), child: Text(part.label, style: t.small.copyWith(fontSize: 13.5))),
                        for (var i = 0; i < ds.length; i++)
                          Semantics(
                            button: true,
                            label: '${part.label} on ${ds[i].label}: ${levelWord(ds[i].d.parts[part]?.level ?? Level.none)}',
                            child: GestureDetector(
                              key: ValueKey('cell-${part.name}-$i'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => picked = (col: i, part: part)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                child: Center(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: pick?.col == i && pick?.part == part ? Border.all(color: p.ink, width: 1.2) : null,
                                    ),
                                    child: Padding(padding: const EdgeInsets.all(3), child: dot(ds[i].d.parts[part]?.level ?? Level.none)),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ]),
                  ],
                ),
              ),
              if (pick != null && cell != null) ...[
                const SizedBox(height: 14),
                PaperSlip(
                  key: const ValueKey('health-detail'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${pick.part.label} · ${cell.d.label}', style: t.script.copyWith(fontSize: t.penAt(19))),
                      const SizedBox(height: 4),
                      Text(
                        cell.s == null
                            ? 'No report yet from this device.'
                            : '${_upper(levelWord(cell.s!.level))} since ${_clock(cell.s!.since)}. ${cell.s!.count24h} in the last 24 h.',
                        key: const ValueKey('health-status'),
                        style: t.small,
                      ),
                      if (code != null) ...[
                        const SizedBox(height: 6),
                        Text('${code.id}: ${code.explain}', key: const ValueKey('health-code'), style: t.small),
                        if (code.todo.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text('What to do: ${code.todo}', style: t.small.copyWith(fontStyle: FontStyle.italic)),
                        ],
                      ],
                    ]),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(children: [
                if (!Platform.isAndroid || widget.write != null) ...[
                  Expanded(child: _Button(key: const ValueKey('health-export'), label: 'Export report', onTap: () async {
                    final r = await build0();
                    final path = await (widget.write ?? HealthExport.write)(r.json, r.md);
                    if (mounted) setState(() => note = 'Saved $path and the .md beside it.');
                  })),
                  const SizedBox(width: 10),
                ],
                Expanded(child: _Button(key: const ValueKey('health-copy'), label: 'Copy summary', dark: false, onTap: () async {
                  final r = await build0();
                  await (widget.copy ?? HealthExport.copy)(r.md);
                  if (mounted) setState(() => note = 'Copied. It clears from the clipboard in a minute.');
                })),
              ]),
              if (note != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(note!, style: t.script.copyWith(fontSize: t.penAt(17)))),
            ])),
          ),
        ),
      ),
    );
  }

  static String _upper(String s) => s[0].toUpperCase() + s.substring(1);
}

/// A dot pressed with a pen: slightly uneven edge, ink pooled to one side.
class _InkDot extends CustomPainter {
  _InkDot(this.color, {required this.filled});
  final Color color;
  final bool filled;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2;
    final path = Path();
    for (var i = 0; i <= 24; i++) {
      final a = i / 24 * 2 * math.pi;
      final rr = r * (0.92 + 0.06 * math.sin(a * 3 + 1.3) + 0.03 * math.cos(a * 5));
      final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    if (filled) {
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawCircle(c + Offset(-r * 0.3, -r * 0.3), r * 0.28, Paint()..color = const Color(0x30FFFFFF));
    } else {
      canvas.drawPath(path, Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2);
    }
  }

  @override
  bool shouldRepaint(_InkDot old) => old.color != color || old.filled != filled;
}

class _Life with WidgetsBindingObserver {
  _Life(this.onForeground);
  final void Function(bool) onForeground;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => onForeground(state == AppLifecycleState.resumed);
}
