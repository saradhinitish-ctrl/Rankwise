import 'dart:async';

import 'package:material_ui/material_ui.dart' show Icons, TextField, InputDecoration, InputBorder, TextInputType, Material, MaterialType;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../design/tokens.g.dart';
import '../../vault/door.dart';
import '../../vault/entry_gate.dart';
import '../../vault/pin_set.dart';
import '../theme.dart';
import '../widgets/card.dart';
import '../widgets/illustrations.dart';
import '../widgets/keycap.dart';
import '../widgets/paper.dart';

/// Auto-lock after this long without input (7.3; setting 1, 2 or 5 minutes).
const idleLock = Duration(minutes: 2);

/// The private area shown over Practice. Locks (drops keys and closes) on quick hide, idle, or leaving the app (7.3, 7.4).
class MarginArea extends StatefulWidget {
  const MarginArea({super.key, required this.door, required this.outcome, required this.close, this.idle = idleLock, this.body});
  final Door door;
  final EntryOutcome outcome;
  final VoidCallback close;
  final Duration idle;

  /// The unlocked content; built in later phases. Given the database key and a lock callback.
  final Widget Function(BuildContext context, Uint8List key, VoidCallback lock)? body;

  @override
  State<MarginArea> createState() => MarginAreaState();
}

@visibleForTesting
class MarginAreaState extends State<MarginArea> with WidgetsBindingObserver {
  Uint8List? key;
  String? newPin;
  Timer? _idle;
  DateTime? _lastEsc;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    key = widget.outcome.databaseKey;
    newPin = widget.outcome.newPin;
    _life = AppLifecycleListener(onHide: lock, onPause: lock, onInactive: _maybeLockOnBlur);
    HardwareKeyboard.instance.addHandler(_onKey);
    _touch();
  }

  void _maybeLockOnBlur() {
    // "Hide when I switch apps" (default on, 7.4).
    lock();
  }

  void _touch() {
    _idle?.cancel();
    _idle = Timer(widget.idle, lock);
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
        lock();
        return true;
      }
      _lastEsc = now;
      return false;
    }
    if (e.logicalKey == LogicalKeyboardKey.period && HardwareKeyboard.instance.isMetaPressed) {
      lock();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    _idle?.cancel();
    _life.dispose();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    Widget child;
    if (newPin != null && key == null) {
      child = FirstPage(
        pin: newPin!,
        onSave: (decoy) async {
          final k = await widget.door.setPins(room: newPin!, decoy: decoy);
          setState(() {
            key = k;
            newPin = null;
          });
        },
        onCancel: lock,
      );
    } else if (key != null && widget.body != null) {
      child = widget.body!(context, key!, lock);
    } else {
      child = _Unlocked(previousWrong: widget.outcome.previousWrongAttempts, onLock: lock);
    }
    return Listener(
      onPointerDown: (_) => _touch(),
      onPointerSignal: (_) => _touch(),
      child: Paper(color: rw.p.roomBg, child: SafeArea(child: child)),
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
              Text('Type the same PIN again to keep it. You open this page with it from any numerical answer.', style: t.body),
              const SizedBox(height: 20),
              field('PIN again', confirm, const ValueKey('confirm-pin')),
              const SizedBox(height: 16),
              field('Decoy PIN (optional): opens nothing and just marks the answer correct', decoy, const ValueKey('decoy-pin')),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: t.callout.copyWith(color: rw.p.coralText)),
              ],
              const SizedBox(height: 24),
              Row(children: [
                Keycap(key: const ValueKey('save-pin'), label: 'Keep this PIN', size: Keycaps.l, loading: saving, onPressed: _save),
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
