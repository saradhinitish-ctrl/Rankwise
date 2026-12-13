import 'package:flutter/foundation.dart';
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
      this.repo, this.onEntry, this.privateBuilder, this.routes, this.closePrivate, this.updater, this.moveToApplications});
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
  EntryOutcome? opened;
  late bool showMove = widget.moveToApplications != null;

  @override
  void initState() {
    super.initState();
    widget.closePrivate?.addListener(_close);
  }

  @override
  void dispose() {
    widget.closePrivate?.removeListener(_close);
    super.dispose();
  }

  void _close() {
    if (mounted && opened != null) setState(() => opened = null);
  }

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
            excluding: opened != null,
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
            widget.privateBuilder!(context, opened!, () => setState(() => opened = null)),
        ]),
      ),
    );
  }
}
