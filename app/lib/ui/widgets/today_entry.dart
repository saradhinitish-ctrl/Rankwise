import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../vault/entry_gate.dart';
import '../../vault/pin_set.dart';
import '../theme.dart';

class TodayHold extends StatelessWidget {
  const TodayHold({super.key, required this.child, this.onHold});

  final Widget child;
  final VoidCallback? onHold;

  @override
  Widget build(BuildContext context) {
    if (onHold == null) return child;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(duration: const Duration(seconds: 3)),
          (recognizer) => recognizer.onLongPress = onHold,
        ),
      },
      child: child,
    );
  }
}

class TodayEntryPrompt extends StatefulWidget {
  const TodayEntryPrompt({super.key, required this.verify});

  final Future<EntryOutcome> Function(String) verify;

  @override
  State<TodayEntryPrompt> createState() => _TodayEntryPromptState();
}

class _TodayEntryPromptState extends State<TodayEntryPrompt> {
  final _pin = TextEditingController();
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool startInvite}) async {
    if (_checking) return;
    final pin = _pin.text;
    try {
      PinPolicy.checkFormat(pin);
    } on PinPolicyException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    String error;
    try {
      final outcome = await widget.verify(pin);
      if (!mounted) return;
      if (outcome.opensRoom) {
        Navigator.of(context).pop(startInvite ? EntryOutcome.withInvite(outcome) : outcome);
        return;
      }
      error = 'Couldn’t open with that PIN.';
    } catch (_) {
      if (!mounted) return;
      error = 'Couldn’t check the PIN. Try again.';
    }
    _pin.clear();
    setState(() {
      _checking = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final colors = ColorScheme.fromSeed(
      seedColor: rw.p.coralText,
      brightness: rw.night ? Brightness.dark : Brightness.light,
    );
    return PopScope(
      canPop: !_checking,
      child: Theme(
        data: Theme.of(context).copyWith(colorScheme: colors),
        child: AlertDialog(
          backgroundColor: rw.p.card,
          title: Text('Enter PIN', style: rw.type.title1),
          scrollable: true,
          content: TextField(
            key: const ValueKey('today-pin'),
            autofocus: true,
            controller: _pin,
            readOnly: _checking,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            enableIMEPersonalizedLearning: false,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
            style: rw.type.title2,
            decoration: InputDecoration(labelText: 'PIN', errorText: _error),
            onSubmitted: (_) => _submit(startInvite: true),
          ),
          actions: [
            TextButton(onPressed: _checking ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
            TextButton(onPressed: _checking ? null : () => _submit(startInvite: false), child: const Text('I have a code')),
            FilledButton(
              onPressed: _checking ? null : () => _submit(startInvite: true),
              child: Text(_checking ? 'Checking…' : 'Continue'),
            ),
          ],
        ),
      ),
    );
  }
}
