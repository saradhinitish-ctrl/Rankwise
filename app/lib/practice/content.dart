import 'dart:convert';

import 'package:flutter/services.dart';

class Unit {
  const Unit({required this.id, required this.name, required this.subjectId, required this.topics, required this.formulas});
  final String id, name, subjectId;
  final List<String> topics, formulas;
}

class Subject {
  const Subject({required this.id, required this.name, required this.units});
  final String id, name;
  final List<Unit> units;
}

class McqOptions {
  const McqOptions(this.choices, this.correct);
  final List<String> choices;
  final int correct;
}

class Question {
  const Question({required this.id, required this.unit, required this.kind, required this.difficulty, required this.stem,
      required this.steps, required this.source, this.answer, this.unitLabel = '', this.options});
  final String id, unit, kind, stem, source, unitLabel;
  final int difficulty;
  final List<String> steps;
  final double? answer;
  final McqOptions? options;

  bool get isNumerical => kind == 'num';

  factory Question.fromJson(Map<String, dynamic> j) => Question(
        id: j['id'] as String,
        unit: j['unit'] as String,
        kind: j['kind'] as String,
        difficulty: j['difficulty'] as int,
        stem: j['stem'] as String,
        steps: (j['steps'] as List).cast<String>(),
        source: j['source'] as String,
        answer: (j['answer'] as num?)?.toDouble(),
        unitLabel: (j['unit_label'] as String?) ?? '',
        options: j['options'] == null
            ? null
            : McqOptions((j['options']['choices'] as List).cast<String>(), j['options']['correct'] as int),
      );
}

/// The bundled syllabus and question bank (6.3, 6.4).
class Content {
  Content(this.subjects, this.questions) {
    for (final s in subjects) {
      for (final u in s.units) {
        unitById[u.id] = u;
      }
    }
  }
  final List<Subject> subjects;
  final List<Question> questions;
  final Map<String, Unit> unitById = {};

  Iterable<Unit> get units => subjects.expand((s) => s.units);
  List<Question> forUnit(String unitId) => questions.where((q) => q.unit == unitId).toList();

  static Content parse(String syllabusJson, String questionsJson) {
    final s = jsonDecode(syllabusJson) as Map<String, dynamic>;
    final subjects = [
      for (final sj in (s['subjects'] as List).cast<Map<String, dynamic>>())
        Subject(
          id: sj['id'] as String,
          name: sj['name'] as String,
          units: [
            for (final uj in (sj['units'] as List).cast<Map<String, dynamic>>())
              Unit(
                id: uj['id'] as String,
                name: uj['name'] as String,
                subjectId: sj['id'] as String,
                topics: (uj['topics'] as List).cast<String>(),
                formulas: (uj['formulas'] as List).cast<String>(),
              ),
          ],
        ),
    ];
    final qs = [for (final q in (jsonDecode(questionsJson) as List).cast<Map<String, dynamic>>()) Question.fromJson(q)];
    return Content(subjects, qs);
  }

  static Future<Content> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    return parse(await b.loadString('assets/content/syllabus.json'), await b.loadString('assets/content/questions.json'));
  }

  /// The daily practice set (6.2): 8 mixed questions, the same for everyone on a given date, rotating through the bank.
  List<Question> dailySet(DateTime day, {int count = 8}) {
    if (questions.isEmpty) return const [];
    final dayIndex = DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/ 86400000;
    final bySubject = <String, List<Question>>{};
    for (final q in questions) {
      bySubject.putIfAbsent(unitById[q.unit]?.subjectId ?? '', () => []).add(q);
    }
    final keys = bySubject.keys.toList()..sort();
    final out = <Question>[];
    var i = 0;
    while (out.length < count && i < count * 4) {
      final list = bySubject[keys[i % keys.length]]!;
      final q = list[(dayIndex * 7 + (i ~/ keys.length) * 13) % list.length];
      if (!out.contains(q)) out.add(q);
      i++;
    }
    return out;
  }

  /// The 15-question diagnostic (6.5): 5 per subject, spread across units and difficulties.
  List<Question> diagnostic() {
    final out = <Question>[];
    for (final s in subjects) {
      final pool = questions.where((q) => unitById[q.unit]?.subjectId == s.id).toList();
      final step = pool.isEmpty ? 1 : (pool.length / 5).floor().clamp(1, pool.length);
      for (var k = 0; k < 5 && k * step < pool.length; k++) {
        out.add(pool[k * step]);
      }
    }
    return out;
  }
}
