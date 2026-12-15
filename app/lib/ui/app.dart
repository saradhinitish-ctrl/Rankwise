import 'panel_mode.dart';
import 'dart:async';
import 'dart:math' as math;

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
import 'margin/looks.dart' show LookHost;

/// Root widget. Material is used only for app plumbing (overlays, text selection, localisation);
/// every visible surface is Notebook Pop. Material You is off (6.10).
class RankwiseApp extends StatefulWidget {
  const RankwiseApp({super.key, required this.content, this.appearance = Appearance.system, this.now,
      this.initial = Section.today, this.progress = ProgressSnapshot.fresh, this.access = const RwAccess(),
      this.repo, this.onEntry, this.privateBuilder, this.routes, this.closePrivate, this.updater, this.moveToApplications, this.initiallyOpened, this.quickOpen, this.onCheckUpdates});
  final Content content;

  /// Android self-updates (19.4); null on the Mac, where Sparkle shows its own window.
  final Updater? updater;

  /// Settings > Check for updates: Android asks the signed feed now; the Mac asks Sparkle, which shows its own window.
  final Future<String> Function()? onCheckUpdates;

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

  /// Shift+Z from Practice: the area without a PIN, or null when none has opened it on this device yet.
  final Future<EntryOutcome?> Function()? quickOpen;
  final Appearance appearance;
  final DateTime? now;
  final Section initial;
  final ProgressSnapshot progress;
  final RwAccess access;

  static const _appearanceKey = 'appearance';

  static Future<Appearance> savedAppearance(PracticeRepo repo) async {
    final value = await repo.db.setting(_appearanceKey);
    return Appearance.values.where((a) => a.name == value).firstOrNull ?? Appearance.system;
  }

  @override
  State<RankwiseApp> createState() => _RankwiseAppState();
}

class _RankwiseAppState extends State<RankwiseApp> {
  late Appearance appearance = widget.appearance;
  late EntryOutcome? opened = widget.initiallyOpened;

  void _setAppearance(Appearance value) {
    setState(() => appearance = value);
    unawaited(widget.repo?.db.setSetting(RankwiseApp._appearanceKey, value.name));
  }

  /// Two ways in on a desk (Kira's request). The PIN opens the area full screen, as always. Shift+Z opens the same
  /// area as a panel a quarter of the window wide on the left, with Practice usable beside it, without a PIN once a
  /// PIN has opened it on this device ([RankwiseApp.quickOpen]); Shift+Z again closes it (a normal lock). Shift+Z on
  /// an area opened full screen moves it into the panel. Shift+A (Kira, 15 Dec) is the same for full screen: it opens
  /// the area full screen the same way, moves the panel to full screen, and Shift+A again closes it. Shift has to be
  /// held for [shiftHold] before Z or A, so typing a capital Z or A never counts. It only acts while the area is open,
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

  DateTime? _shiftAt;

  static final _shifts = {PhysicalKeyboardKey.shiftLeft, PhysicalKeyboardKey.shiftRight};

  bool _onKey(KeyEvent e) {
    if (_shifts.contains(e.physicalKey)) {
      if (e is KeyDownEvent) _shiftAt ??= RankwiseAppSide.clock();
      if (e is KeyUpEvent && !HardwareKeyboard.instance.physicalKeysPressed.any(_shifts.contains)) _shiftAt = null;
      return false;
    }
    if (e is! KeyDownEvent || !_desk || widget.privateBuilder == null) return false;
    final k = HardwareKeyboard.instance;
    final at = _shiftAt;
    final z = e.physicalKey == PhysicalKeyboardKey.keyZ, a = e.physicalKey == PhysicalKeyboardKey.keyA;
    if ((z || a) && at != null && k.isShiftPressed &&
        RankwiseAppSide.clock().difference(at) >= RankwiseAppSide.shiftHold && !k.isMetaPressed && !k.isControlPressed && !k.isAltPressed) {
      final wantSide = z; // Shift+Z: quarter panel. Shift+A: full screen.
      if (opened == null) {
        unawaited(_quick(side: wantSide));
      } else if (side != wantSide) {
        setState(() => side = wantSide); // full ⇄ panel
      } else {
        _close(); // the same keys again → closed and locked
      }
      return true; // the letter is not typed
    }
    return false;
  }

  bool _opening = false;

  Future<void> _quick({required bool side}) async {
    final q = widget.quickOpen;
    if (q == null || _opening) return;
    _opening = true;
    try {
      final o = await q();
      if (o != null && mounted && opened == null) {
        FocusManager.instance.primaryFocus?.unfocus(); // a half-typed answer in Practice keeps its text, not the keys
        setState(() {
          opened = o;
          this.side = side;
        });
      }
    } finally {
      _opening = false;
    }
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
        return RwScope(night: night, access: access, child: LookHost(child: child!));
      },
      home: Builder(
        builder: (context) => Stack(fit: StackFit.expand, children: [
          // Practice never unmounts, so hiding the private area lands back mid-question with the timer running.
          // With the quarter panel open, Practice is laid out in the space beside it (not hidden under it), so its own
          // sidebar and content are whole at any window size. The shell stays the same widget, so nothing remounts.
          LayoutBuilder(builder: (context, box) {
            final beside = opened != null && side ? sideWidth(box.maxWidth) : 0.0;
            return Stack(children: [
              AnimatedPositioned(
                key: const ValueKey('practice-frame'),
                duration: MediaQuery.of(context).disableAnimations ? Duration.zero : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: beside,
                right: 0,
                top: 0,
                bottom: 0,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(size: Size(box.maxWidth - beside, box.maxHeight)),
                  child: ExcludeSemantics(
                    excluding: opened != null && !side,
                    child: TickerMode(
                      enabled: true,
                      child: PracticeShell(
                        content: widget.content,
                        appearance: appearance,
                        onAppearance: _setAppearance,
                        now: widget.now,
                        initial: widget.initial,
                        progress: widget.progress,
                        repo: widget.repo,
                        onEntry: widget.onEntry,
                        routes: widget.routes,
                        onCheckUpdates: widget.onCheckUpdates,
                        onOpen: widget.privateBuilder == null ? null : (o) => setState(() => opened = o),
                      ),
                    ),
                  ),
                ),
              ),
            ]);
          }),
          if (widget.updater != null && opened == null) UpdateBanner(updater: widget.updater!),
          if (widget.updater != null && opened == null) UpdatePrompt(updater: widget.updater!),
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
                      child: ClipRect(child: PanelMode(side: side, child: area)),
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

/// The Shift+Z panel's width: a quarter of the window, but never narrower than a usable column.
abstract final class RankwiseAppSide {
  /// How long Space must already be down when M is pressed.
  static const shiftHold = Duration(milliseconds: 180);
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// A quarter of the window, at least 340, and never more than half, so Practice beside it always keeps room.
  static double width(double window) => math.min(math.max(window * 0.25, 340.0), window * 0.5);
}
