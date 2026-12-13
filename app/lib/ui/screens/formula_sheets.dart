import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter_math_fork/flutter_math.dart';

import '../../practice/content.dart';
import '../theme.dart';
import '../widgets/book.dart';
import '../widgets/card.dart';
import '../widgets/marks.dart';

/// Formula Sheets (6.2): one per unit, LaTeX rendered, on ruled paper.
class FormulaSheetsScreen extends StatefulWidget {
  const FormulaSheetsScreen({super.key, required this.content, this.initialUnit});
  final Content content;
  final String? initialUnit;
  @override
  State<FormulaSheetsScreen> createState() => _FormulaSheetsScreenState();
}

class _FormulaSheetsScreenState extends State<FormulaSheetsScreen> {
  bool _phoneSheet = false;
  late String unitId = widget.initialUnit ?? widget.content.units.first.id;

  @override
  Widget build(BuildContext context) {
    final rw = context.rw;
    final t = rw.type;
    final unit = widget.content.unitById[unitId]!;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    // Phones: the list fills the screen; a chapter opens its sheet full width, with a way back.
    if (narrow && !_phoneSheet) {
      return ListView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 32), children: [
        const PageHead('Formula sheets', standfirst: 'Every chapter on one page.'),
        for (final s in widget.content.subjects) ...[
          Padding(padding: const EdgeInsets.fromLTRB(0, 14, 0, 4), child: Text(s.name.toLowerCase(), style: t.label)),
          for (final u in s.units)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() { unitId = u.id; _phoneSheet = true; }),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: rw.p.rule.withValues(alpha: 0.6)))),
                child: Row(children: [
                  Expanded(child: Text(u.name, style: t.body)),
                  Text('${u.formulas.length}', style: t.aside),
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_right_rounded, size: 18, color: rw.p.inkFaint),
                ]),
              ),
            ),
        ],
      ]);
    }
    if (narrow) {
      return ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 32), children: [
        Align(
          alignment: Alignment.centerLeft,
          child: GestureDetector(
            key: const ValueKey('sheets-back'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _phoneSheet = false),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.arrow_back_rounded, size: 18, color: rw.p.ink),
                const SizedBox(width: 6),
                Text('All chapters', style: t.body),
              ]),
            ),
          ),
        ),
        _sheet(context, unit, narrow: true),
      ]);
    }
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        width: 260,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 32, 8, 32), children: [
          for (final s in widget.content.subjects) ...[
            Padding(padding: const EdgeInsets.fromLTRB(8, 14, 8, 6), child: Text(s.name.toLowerCase(), style: t.label)),
            for (final u in s.units)
              GestureDetector(
                onTap: () => setState(() => unitId = u.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Highlight(
                      active: u.id == unitId,
                      hue: subjectHue(s.id),
                      child: Text(u.name, style: u.id == unitId ? t.bodyEmph : t.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ),
              ),
          ],
        ]),
      ),
      Container(width: 1, color: rw.p.rule),
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 32, 32, 40),
          child: _sheet(context, unit, narrow: false),
        ),
      ),
    ]);
  }

  Widget _sheet(BuildContext context, Unit unit, {required bool narrow}) {
    final rw = context.rw;
    final t = rw.type;
    return RwCard(
      ruled: !narrow,
      padding: narrow ? const EdgeInsets.fromLTRB(16, 18, 16, 24) : const EdgeInsets.fromLTRB(64, 24, 32, 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(unit.name, style: t.figure(narrow ? 28 : 34)),
        const SizedBox(height: 4),
        Text(unit.topics.take(3).join(' · '), style: t.callout, maxLines: 2, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 20),
        for (final f in unit.formulas)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Math.tex(f, textStyle: t.body.copyWith(fontSize: 17 * rw.textScale),
                  onErrorFallback: (e) => Text(f, style: t.mono)),
            ),
          ),
      ]),
    );
  }
}
