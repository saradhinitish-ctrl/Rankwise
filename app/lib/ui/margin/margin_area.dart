import 'dart:async';

import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, TextInputType, Material, MaterialType;
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../vault/door.dart';
import '../../vault/entry_gate.dart';
import '../../vault/pin_set.dart';
import '../panel_mode.dart';
import '../drop_watch.dart';
import '../theme.dart';
import '../widgets/card.dart';
import '../widgets/illustrations.dart';
import '../widgets/keycap.dart';
import '../widgets/paper.dart';

/// Auto-lock after this long without input (7.3; setting 1, 2 or 5 minutes).
const idleLock = Duration(minutes: 2);

/// The private area shown over Practice. Locks (drops keys and closes) on quick hide, idle, or leaving the app (7.3, 7.4).
class MarginArea extends StatefulWidget {
  const MarginArea({super.key, required this.door, required this.outcome, required this.close, this.idle = idleLock, this.body, this.checkPhrase,
      this.decoyBody, this.dropWatch});
  final Door door;
  final EntryOutcome outcome;
  final VoidCallback close;
  final Duration idle;

  /// The unlocked content; built in later phases. Given the database key and a lock callback.
  /// [restore] carries the 12 words after a forgotten-PIN reset, so the restore starts with them (17A.3).
  final Widget Function(BuildContext context, Uint8List key, VoidCallback lock, {List<String>? restore})? body;

  /// True when the words are this device's person root (17A.3). Null when nothing can be checked.
  final Future<bool> Function(List<String> words)? checkPhrase;

  /// What the decoy PIN opens (Kira, 15 Dec): a believable study notebook, with no key and no connection.
  final Widget Function(BuildContext context, VoidCallback lock)? decoyBody;

  /// Replaceable in tests: the shake, volume and shared-screen watch.
  final DropWatch Function(VoidCallback onDrop)? dropWatch;

  @override
  State<MarginArea> createState() => MarginAreaState();
}

@visibleForTesting
class MarginAreaState extends State<MarginArea> with WidgetsBindingObserver {
  Uint8List? key;
  String? newPin;
  bool resetting = false;
  List<String>? restoreWords;
  Timer? _idle;
  DateTime? _lastEsc;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    key = widget.outcome.databaseKey;
    newPin = widget.outcome.newPin;
    resetting = widget.outcome.reset;
    _life = AppLifecycleListener(onHide: lock, onPause: lock, onInactive: _maybeLockOnBlur);
    HardwareKeyboard.instance.addHandler(_onKey);
    _drop = (widget.dropWatch ?? (f) => DropWatch(onDrop: f))(drop)..start();
    _touch();
  }

  bool get _panel => mounted && PanelMode.of(context);
  late final DropWatch _drop;

  /// The panic switch (Kira, 15 Dec): the notes go at once, like quick hide, and Shift+Z needs the PIN again.
  void drop() {
    lock();
    unawaited(widget.door.forgetQuickKey().catchError((_) {}));
  }

  void _maybeLockOnBlur() {
    // "Hide when I switch apps" (default on, 7.4), except for the quarter panel, which stays put while you click
    // into another app and closes only on Shift+Z (Kira's choice).
    if (_panel) return;
    lock();
  }

  void _touch() {
    _idle?.cancel();
    _idle = Timer(widget.idle, () {
      if (_panel) return; // the panel doesn't time out either; the next key or switch back re-arms the timer
      lock();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Back from the panel to full screen: the idle lock applies again from now.
    if (!PanelMode.of(context)) _touch();
  }

  /// Quick hide and auto-lock: zero the key, remove everything, show Practice exactly as it was.
  void lock() {
    final k = key;
    if (k != null) k.fillRange(0, k.length, 0);
    key = null;
    _idle?.cancel();
    widget.close();
  }

  bool _onKey(KeyEvent e) {
    _touch();
    if (e is! KeyDownEvent) return false;
    // Esc twice within 0.4 s, or ⌘. (7.4).
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      final now = DateTime.now();
      if (_lastEsc != null && now.difference(_lastEsc!) <= const Duration(milliseconds: 400)) {
        drop();
        return true;
      }
      _lastEsc = now;
      return false;
    }
    if (e.logicalKey == LogicalKeyboardKey.period && HardwareKeyboard.instance.isMetaPressed) {
      drop();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _idle?.cancel();
    _drop.stop();
    _life.dispose();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    Widget child;
    if (widget.outcome.decoy) {
      child = widget.decoyBody?.call(context, lock) ?? _Unlocked(previousWrong: 0, onLock: lock);
    } else if (resetting && newPin != null && key == null) {
      child = ResetPage(
        pin: newPin!,
        check: widget.checkPhrase ?? (_) async => false,
        onReset: (words) async {
          final k = await widget.door.completeReset(newPin!);
          setState(() {
            key = k;
            newPin = null;
            resetting = false;
            restoreWords = words;
          });
        },
        onCancel: lock,
      );
    } else if (newPin != null && key == null) {
      child = FirstPage(
        pin: newPin!,
        onSave: (decoy) async {
          final k = await widget.door.setPins(room: newPin!, decoy: decoy);
          if (!mounted) {
            k.fillRange(0, k.length, 0);
            return;
          }
          setState(() {
            key = k;
            newPin = null;
          });
        },
        onCancel: lock,
      );
    } else if (key != null && widget.body != null) {
      child = widget.body!(context, key!, lock, restore: restoreWords);
    } else {
      child = _Unlocked(previousWrong: widget.outcome.previousWrongAttempts, onLock: lock);
    }
    return Listener(
      onPointerDown: (_) => _touch(),
      onPointerSignal: (_) => _touch(),
      child: Paper(
        color: rw.p.roomBg,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.only(bottom: newPin == null ? 0 : MediaQuery.viewInsetsOf(context).bottom),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// First run on this device (10.1 step 1): confirm the PIN typed at the door, optionally add a decoy PIN.
class FirstPage extends StatefulWidget {
  const FirstPage({super.key, required this.pin, required this.onSave, required this.onCancel});
  final String pin;
  final Future<void> Function(String? decoy) onSave;
  final VoidCallback onCancel;
  @override
  State<FirstPage> createState() => _FirstPageState();
}

class _FirstPageState extends State<FirstPage> {
  final confirm = TextEditingController(), decoy = TextEditingController();
  String? error;
  bool saving = false;
  // The decoy box stays folded away unless asked for: with it open by default, people took it for a second
  // confirmation and their real PIN ended up as the decoy (Kira, 14 December).
  bool showDecoy = false;

  @override
  void dispose() {
    confirm.dispose();
    decoy.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (confirm.text != widget.pin) {
      setState(() => error = 'That doesn\'t match the PIN you typed at the door. Try again.');
      return;
    }
    final d = decoy.text.trim().isEmpty ? null : decoy.text.trim();
    try {
      PinPolicy.validate(room: widget.pin, decoy: d);
    } on PinPolicyException catch (e) {
      setState(() => error = e.message);
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    await widget.onSave(d);
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    Widget field(String label, TextEditingController c, Key k) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: t.callout),
          const SizedBox(height: 6),
          Material(
            type: MaterialType.transparency,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                  color: rw.p.card,
                  shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(Radii.sm), side: BorderSide(color: rw.p.rule, width: 1.5))),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: TextField(
                  key: k,
                  controller: c,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  enableIMEPersonalizedLearning: false,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                  style: t.title2,
                  decoration: const InputDecoration(border: InputBorder.none),
                ),
              ),
            ),
          ),
        ]);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: RwCard(
            padding: const EdgeInsets.all(28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              const Center(child: PaperPlanesArt(size: 120)),
              const SizedBox(height: 12),
              Text('A page for the two of you', style: t.title1),
              const SizedBox(height: 6),
              Text('Type the same PIN again to keep it.', style: t.body),
              const SizedBox(height: 6),
              Text(
                  defaultTargetPlatform == TargetPlatform.android
                      ? 'To come back, hold Today for 3 seconds and enter this PIN.'
                      : 'To come back: any numerical answer, type this PIN, then press ⌥ Option + Return.',
                  style: t.callout),
              const SizedBox(height: 20),
              field('Your PIN again', confirm, const ValueKey('confirm-pin')),
              const SizedBox(height: 16),
              if (!showDecoy)
                GestureDetector(
                  key: const ValueKey('add-decoy'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => showDecoy = true),
                  child: Text('Add a decoy PIN (optional)', style: t.callout.copyWith(decoration: TextDecoration.underline)),
                )
              else
                field('Decoy PIN: a different number that opens a plain study notebook instead of these notes. Leave empty if unsure.',
                    decoy, const ValueKey('decoy-pin')),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: t.callout.copyWith(color: rw.p.coralText)),
              ],
              const SizedBox(height: 24),
              Wrap(spacing: 12, runSpacing: 8, children: [
                Keycap(key: const ValueKey('save-pin'), label: 'Keep this PIN', size: Keycaps.l, loading: saving, onPressed: _save),
                Keycap(label: 'Not now', tone: KeycapTone.ghost, onPressed: widget.onCancel),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Forgotten PIN (17A.3): allowed from another device, then the 12 words. This device's copy is erased and comes
/// back from the linked devices.
class ResetPage extends StatefulWidget {
  const ResetPage({super.key, required this.pin, required this.check, required this.onReset, required this.onCancel});
  final String pin;
  final Future<bool> Function(List<String> words) check;
  final Future<void> Function(List<String> words) onReset;
  final VoidCallback onCancel;
  @override
  State<ResetPage> createState() => _ResetPageState();
}

class _ResetPageState extends State<ResetPage> {
  final confirm = TextEditingController(), words = TextEditingController();
  String? error;
  bool busy = false;

  List<String> get _words => words.text.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.isNotEmpty).toList();

  Future<void> _go() async {
    if (confirm.text != widget.pin) return setState(() => error = 'That doesn\'t match the PIN you typed at the door.');
    try {
      PinPolicy.validate(room: widget.pin);
    } on PinPolicyException catch (e) {
      return setState(() => error = e.message);
    }
    if (_words.length != 12) return setState(() => error = 'Type all 12 words.');
    setState(() {
      busy = true;
      error = null;
    });
    if (!await widget.check(_words)) {
      return setState(() {
        busy = false;
        error = 'Those words don\'t belong to this device.';
      });
    }
    await widget.onReset(_words);
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    Widget box(Widget child) => Material(
          type: MaterialType.transparency,
          child: DecoratedBox(
            decoration: ShapeDecoration(
                color: rw.p.card,
                shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(Radii.sm), side: BorderSide(color: rw.p.rule, width: 1.5))),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: child),
          ),
        );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: RwCard(
            padding: const EdgeInsets.all(28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('New PIN', style: t.title1),
              const SizedBox(height: 6),
              Text('Type the new PIN again, then your 12 words. This device\'s copy is erased and comes back from your other devices or theirs.', style: t.body),
              const SizedBox(height: 20),
              Text('PIN again', style: t.callout),
              const SizedBox(height: 6),
              box(TextField(
                key: const ValueKey('reset-confirm'),
                controller: confirm,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                style: t.title2,
                decoration: const InputDecoration(border: InputBorder.none),
              )),
              const SizedBox(height: 16),
              Text('Your 12 words', style: t.callout),
              const SizedBox(height: 6),
              box(TextField(
                key: const ValueKey('reset-words'),
                controller: words,
                minLines: 3,
                maxLines: 4,
                enableSuggestions: false,
                autocorrect: false,
                enableIMEPersonalizedLearning: false,
                style: t.body,
                decoration: const InputDecoration(border: InputBorder.none),
              )),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: t.callout.copyWith(color: rw.p.coralText)),
              ],
              const SizedBox(height: 24),
              Row(children: [
                Keycap(key: const ValueKey('reset-go'), label: 'Reset', size: Keycaps.l, loading: busy, onPressed: _go),
                const SizedBox(width: 12),
                Keycap(label: 'Not now', tone: KeycapTone.ghost, onPressed: widget.onCancel),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Unlocked extends StatelessWidget {
  const _Unlocked({required this.previousWrong, required this.onLock});
  final int previousWrong;
  final VoidCallback onLock;
  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          const Spacer(),
          Keycap(key: const ValueKey('quick-hide'), icon: Icons.timer_outlined, size: Keycaps.s, tone: KeycapTone.ghost, semanticLabel: 'Back to practice', onPressed: onLock),
        ]),
      ),
      if (previousWrong > 0)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text('$previousWrong wrong PIN ${previousWrong == 1 ? 'attempt' : 'attempts'} on this device since your last unlock',
              style: t.note.copyWith(color: rw.p.coralText)),
        ),
      Expanded(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const PaperPlanesArt(size: 140),
            const SizedBox(height: 16),
            Text('This page is just for the two of you.', style: t.title2),
          ]),
        ),
      ),
    ]);
  }
}
