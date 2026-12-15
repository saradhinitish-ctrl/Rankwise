import 'package:flutter/widgets.dart';

/// Tells the private area it is open as the quarter panel beside Practice (Shift+Z on a Mac). The panel stays open
/// when you switch to another app or leave it untouched; only Shift+Z again, Esc Esc, ⌘. or hiding the app closes it.
class PanelMode extends InheritedWidget {
  const PanelMode({super.key, required this.side, required super.child});
  final bool side;
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PanelMode>()?.side ?? false;
  @override
  bool updateShouldNotify(PanelMode old) => old.side != side;
}
