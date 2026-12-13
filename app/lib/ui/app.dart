import 'package:material_ui/material_ui.dart';

import '../practice/content.dart';
import '../practice/progress.dart';
import 'shell.dart';
import 'theme.dart';

/// Root widget. Material is used only for app plumbing (overlays, text selection, localisation);
/// every visible surface is Notebook Pop. Material You is off (6.10).
class RankwiseApp extends StatefulWidget {
  const RankwiseApp({super.key, required this.content, this.appearance = Appearance.system, this.now,
      this.initial = Section.today, this.progress = ProgressSnapshot.fresh, this.access = const RwAccess()});
  final Content content;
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
        builder: (context) => PracticeShell(
          content: widget.content,
          appearance: appearance,
          onAppearance: (a) => setState(() => appearance = a),
          now: widget.now,
          initial: widget.initial,
          progress: widget.progress,
        ),
      ),
    );
  }
}
