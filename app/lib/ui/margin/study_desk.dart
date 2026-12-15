import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../margin/thread.dart';
import 'desk_host.dart' show DeskHost;
import 'thread_view.dart';

/// Keeps the study notebook's own lines in a plain file: there is nothing to protect in it.
class FileThreadStore implements ThreadStore {
  FileThreadStore(this.file);
  final File file;
  @override
  Future<String?> load() async => await file.exists() ? file.readAsString() : null;
  @override
  Future<void> save(String json) async {
    if (!await file.parent.exists()) return;
    await file.writeAsString(json, flush: true);
  }
}

/// Nowhere to go: lines typed here stay in this notebook.
class _Shelf implements Link {
  @override
  Future<void> push(List<Map<String, Object?>> ops) async {}
  @override
  set onOps(void Function(List<Map<String, Object?>> ops) handler) {}
}

/// What the decoy PIN opens (Kira, 15 Dec): the same notes screen, titled the same, holding a believable log of
/// study doubts and their answers. Nothing here is connected; it never touches the real notes or their keys.
class StudyDesk extends StatefulWidget {
  const StudyDesk({super.key, required this.onLock, this.store, this.clock});
  final VoidCallback onLock;
  final ThreadStore? store;
  final DateTime Function()? clock;

  /// Doubts (mine) and the answers written under them, oldest first. Hours before now.
  static const seed = <(int, bool, String)>[
    (118, true, 'Why is the work done by friction negative when the block moves forward?'),
    (117, false, 'Friction points against the motion, so the angle between force and displacement is 180°. W = F·s·cos 180° = −F·s.'),
    (96, true, 'In SHM, is the acceleration maximum at the mean position or at the extremes?'),
    (95, false, 'At the extremes. a = −ω²x, so it is largest where |x| = A, and zero at the mean position.'),
    (71, true, 'Ka of acetic acid is 1.8 × 10⁻⁵. pH of a 0.1 M solution?'),
    (70, false, '[H⁺] = √(Ka·C) = √(1.8 × 10⁻⁶) ≈ 1.34 × 10⁻³, so pH ≈ 2.87.'),
    (49, true, 'Integration by parts: which function do I pick as u?'),
    (49, false, 'ILATE: Inverse trig, Log, Algebraic, Trig, Exponential. The one that comes first is u.'),
    (26, true, 'Why does SN1 go with racemisation?'),
    (25, false, 'The carbocation is planar, so the nucleophile can come in from either face: both products form.'),
    (5, true, 'Revise rotational dynamics before Sunday\'s mock. Torque, moment of inertia table, rolling without slipping.'),
  ];

  @override
  State<StudyDesk> createState() => _StudyDeskState();
}

class _StudyDeskState extends State<StudyDesk> {
  late final Thread thread;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    thread = Thread(link: _Shelf(), store: widget.store, clock: widget.clock, deviceId: 'n');
    _open();
  }

  Future<void> _open() async {
    await thread.restore();
    if (thread.lines.isEmpty) {
      final now = (widget.clock ?? DateTime.now)();
      final lines = <Map<String, Object?>>[];
      for (final (i, x) in StudyDesk.seed.indexed) {
        final at = now.subtract(Duration(hours: x.$1, minutes: 40 - i * 3));
        final l = Line(id: 'n-seed-$i', mine: x.$2, at: at, text: x.$3, state: LineState.read)..sentAt = at;
        lines.add(l.toJson());
      }
      thread.mergeSnapshot(jsonEncode({'l': lines, 'seen': <String>[], 'ru': 'n-seed-${StudyDesk.seed.length - 2}'}));
    }
    if (mounted) setState(() => ready = true);
  }

  @override
  void dispose() {
    thread.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ready) return const SizedBox.expand();
    return ThreadView(thread: thread, name: DeskHost.title, onLock: widget.onLock, clock: widget.clock);
  }
}
