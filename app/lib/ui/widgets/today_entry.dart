import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../vault/entry_gate.dart';
import '../../vault/pin_set.dart';
import '../../design/tokens.g.dart';
import '../theme.dart';
import 'book.dart';
import 'card.dart';
import 'keycap.dart';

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
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(
                duration: const Duration(seconds: 3),
              ),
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
        Navigator.of(context)
            .pop(startInvite ? EntryOutcome.withInvite(outcome) : outcome);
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
    return PopScope(
      canPop: !_checking,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: SingleChildScrollView(
            child: RwCard(
              color: rw.p.card,
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Enter PIN', style: rw.type.title1),
                  const SizedBox(height: 10),
                  const DoubleRule(),
                  const SizedBox(height: 16),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: rw.p.paperSunken,
                      border: Border.all(color: rw.p.rule),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: TextField(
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
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      style: rw.type.title2.copyWith(letterSpacing: 5),
                      cursorColor: rw.p.ink,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        labelText: 'PIN',
                        floatingLabelBehavior: FloatingLabelBehavior.never,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ).copyWith(labelStyle: rw.type.caption),
                      onSubmitted: (_) => _submit(startInvite: true),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        style: rw.type.caption.copyWith(color: rw.p.coralText),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Keycap(
                    label: _checking ? 'Checking…' : 'Continue',
                    loading: _checking,
                    expand: true,
                    onPressed: () => _submit(startInvite: true),
                  ),
                  const SizedBox(height: 7),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Keycap(
                        label: 'Cancel',
                        size: Keycaps.s,
                        tone: KeycapTone.ghost,
                        onPressed: _checking
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                      Keycap(
                        label: 'I have a code',
                        size: Keycaps.s,
                        tone: KeycapTone.ghost,
                        onPressed: _checking
                            ? null
                            : () => _submit(startInvite: false),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
