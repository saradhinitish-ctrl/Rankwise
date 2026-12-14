import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../practice/content.dart';
import '../practice/progress.dart';
import '../practice/repo.dart';
import '../practice/updates.dart';
import '../vault/entry_gate.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets/move_sheet.dart';
import 'widgets/update_banner.dart';

/// Root widget. Material is used only for app plumbing (overlays, text selection, localisation);
/// every visible surface is Notebook Pop. Material You is off (6.10).
class RankwiseApp extends StatefulWidget {
  const RankwiseApp({super.key, required this.content, this.appearance = Appearance.system, this.now,
      this.initial = Section.today, this.progress = ProgressSnapshot.fresh, this.access = const RwAccess(),
      this.repo, this.onEntry, this.privateBuilder, this.routes, this.closePrivate, this.updater, this.moveToApplications, this.initiallyOpened});
  final Content content;

  /// Android self-updates (19.4); null on the Mac, where Sparkle shows its own window.
  final Updater? updater;

  /// Set when the Mac copy runs translocated (19.2): shows the move sheet once.
  final Future<bool> Function()? moveToApplications;

  /// Routes from tapped study reminders (14.1): Practice opens the screen each one names.
  final ValueListenable<String?>? routes;

  /// Fires when the private area must close at once (a wipe, 17.2 and 17.5).
  final Listenable? closePrivate;
  final PracticeRepo? repo;
  final Future<EntryOutcome> Function(String typed, {bool reset})? onEntry;

  /// Builds the private area over Practice after a successful entry; [close] returns to the exact Practice screen
  /// underneath, which stays mounted the whole time (quick hide, 7.4).
  final Widget Function(BuildContext context, EntryOutcome outcome, VoidCallback close)? privateBuilder;

  /// Tests only: start with the private area open, as after a successful entry.
  @visibleForTesting
  final EntryOutcome? initiallyOpened;
  final Appearance appearance;
  final DateTime? now;
  final Section initial;
  final ProgressSnapshot progress;
  final RwAccess access;
  @override
  State<RankwiseApp> createState() => _RankwiseAppState();
}

class _RankwiseAppState extends State<RankwiseApp> {
  late Appearance appearance = widget.appearance;
  late EntryOutcome? opened = widget.initiallyOpened;

  /// ⌥X (desk only, Kira's request): the open private area shrinks to a panel a quarter of the window wide on the
  /// left, with Practice usable beside it; ⌥X again brings it back full size. It only acts while the area is open,
  /// so it is never a way in: closing, quick hide and auto-lock work exactly as before, and the next opening is
  /// full size again.
  bool side = false;
  late bool showMove = widget.moveToApplications != null;

  @override
  void initState() {
    super.initState();
    widget.closePrivate?.addListener(_close);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    widget.closePrivate?.removeListener(_close);
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  void _close() {
    if (mounted && opened != null) {
      setState(() {
        opened = null;
        side = false;
      });
    }
  }

  static bool get _desk => switch (defaultTargetPlatform) {
        TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
        _ => false,
      };

  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || opened == null || !_desk) return false;
    final k = HardwareKeyboard.instance;
    // Physical X: on a Mac ⌥X types "≈", so the logical key is not reliable.
    if (e.physicalKey == PhysicalKeyboardKey.keyX && k.isAltPressed && !k.isMetaPressed && !k.isControlPressed) {
      setState(() => side = !side);
      return true;
    }
    return false;
  }

  static double sideWidth(double window) => RankwiseAppSide.width(window);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rankwise',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, fontFamily: RwFonts.body, splashFactory: NoSplash.splashFactory),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        final night = switch (appearance) {
          Appearance.day => false,
          Appearance.night => true,
          Appearance.system => media.platformBrightness == Brightness.dark,
        };
        final access = RwAccess(
          reduceMotion: widget.access.reduceMotion || media.disableAnimations,
          increaseContrast: widget.access.increaseContrast || media.highContrast,
          reduceTransparency: widget.access.reduceTransparency,
        );
        return RwScope(night: night, access: access, child: child!);
      },
      home: Builder(
        builder: (context) => Stack(fit: StackFit.expand, children: [
          // Practice never unmounts, so hiding the private area lands back mid-question with the timer running.
          ExcludeSemantics(
            excluding: opened != null && !side,
            child: TickerMode(
              enabled: true,
              child: PracticeShell(
                content: widget.content,
                appearance: appearance,
                onAppearance: (a) => setState(() => appearance = a),
                now: widget.now,
                initial: widget.initial,
                progress: widget.progress,
                repo: widget.repo,
                onEntry: widget.onEntry,
                routes: widget.routes,
                onOpen: widget.privateBuilder == null ? null : (o) => setState(() => opened = o),
              ),
            ),
          ),
          if (widget.updater != null && opened == null) UpdateBanner(updater: widget.updater!),
          if (showMove && opened == null) MoveSheet(move: widget.moveToApplications!, dismiss: () => setState(() => showMove = false)),
          if (opened != null && widget.privateBuilder != null)
            LayoutBuilder(builder: (context, box) {
              final w = side ? sideWidth(box.maxWidth) : box.maxWidth;
              final area = widget.privateBuilder!(context, opened!, _close);
              return Stack(children: [
                AnimatedPositioned(
                  key: const ValueKey('private-frame'),
                  duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                        border: side ? Border(right: BorderSide(color: Colors.black.withValues(alpha: 0.35), width: 1)) : null),
                    // Layouts inside read the panel's width, not the window's, so the narrow layouts apply.
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(size: Size(w, box.maxHeight)),
                      child: ClipRect(child: area),
                    ),
                  ),
                ),
              ]);
            }),
        ]),
      ),
    );
  }
}

/// The ⌥X panel's width: a quarter of the window, but never narrower than a usable column.
abstract final class RankwiseAppSide {
  static double width(double window) => (window * 0.25).clamp(340.0, window);
}
