import 'dart:convert';

import 'check.dart';
import 'content.dart';

/// A stored mock answer: the option index for MCQs, the typed value for numericals.
bool answerIsCorrect(Question q, String a) =>
    q.isNumerical ? isCorrect(q, typed: a) : isCorrect(q, choice: int.tryParse(a));

/// Exam pattern of a full mock (6.4).
enum Pattern { jeeMain, bitsat }

class MockSection {
  const MockSection(this.name, this.questions);
  final String name;
  final List<Question> questions;
}

/// One assembled mock paper.
class MockPaper {
  const MockPaper({required this.id, required this.title, required this.pattern, required this.sections, this.minutes = 180});
  final String id, title;
  final Pattern pattern;
  final List<MockSection> sections;
  final int minutes;

  List<Question> get questions => [for (final s in sections) ...s.questions];
  int get maxScore => questions.length * (pattern == Pattern.jeeMain ? 4 : 3);

  /// Marks for one question: JEE Main +4/−1 on MCQs and +4/0 on numericals; BITSAT +3/−1.
  int marks(Question q, String? answer) {
    if (answer == null || answer.trim().isEmpty) return 0;
    final ok = answerIsCorrect(q, answer);
    if (pattern == Pattern.bitsat) return ok ? 3 : -1;
    if (ok) return 4;
    return q.isNumerical ? 0 : -1;
  }
}

/// NTA palette status of a question in the CBT layout (6.2).
enum QStatus { notVisited, notAnswered, answered, marked, answeredMarked }

/// The candidate's live state for one mock.
class MockAttempt {
  MockAttempt(this.paper) : answers = List.filled(paper.questions.length, null), marked = List.filled(paper.questions.length, false),
        visited = List.filled(paper.questions.length, false), timeMs = List.filled(paper.questions.length, 0);
  final MockPaper paper;
  final List<String?> answers;
  final List<bool> marked, visited;
  final List<int> timeMs;

  QStatus status(int i) {
    final has = answers[i] != null && answers[i]!.trim().isNotEmpty;
    if (marked[i]) return has ? QStatus.answeredMarked : QStatus.marked;
    if (has) return QStatus.answered;
    return visited[i] ? QStatus.notAnswered : QStatus.notVisited;
  }

  MockResult score() => MockResult.of(paper, answers, timeMs);
}

class SubjectScore {
  const SubjectScore(this.name, this.score, this.max, this.correct, this.wrong, this.left);
  final String name;
  final int score, max, correct, wrong, left;
  double get accuracy => correct + wrong == 0 ? 0 : correct / (correct + wrong);
}

class MockResult {
  const MockResult({required this.score, required this.maxScore, required this.correct, required this.wrong, required this.left,
      required this.subjects, required this.perQuestion});
  final int score, maxScore, correct, wrong, left;
  final List<SubjectScore> subjects;
  final List<({String id, String? answer, int marks, int timeMs})> perQuestion;

  int get attempted => correct + wrong;
  double get accuracy => attempted == 0 ? 0 : correct / attempted;

  static MockResult of(MockPaper paper, List<String?> answers, List<int> timeMs) {
    var i = 0, total = 0, c = 0, w = 0, l = 0;
    final subs = <SubjectScore>[];
    final per = <({String id, String? answer, int marks, int timeMs})>[];
    for (final s in paper.sections) {
      var ss = 0, sc = 0, sw = 0, sl = 0;
      for (final q in s.questions) {
        final a = answers[i];
        final m = paper.marks(q, a);
        if (a == null || a.trim().isEmpty) {
          sl++;
        } else if (answerIsCorrect(q, a)) {
          sc++;
        } else {
          sw++;
        }
        ss += m;
        per.add((id: q.id, answer: a, marks: m, timeMs: timeMs[i]));
        i++;
      }
      subs.add(SubjectScore(s.name, ss, s.questions.length * (paper.pattern == Pattern.jeeMain ? 4 : 3), sc, sw, sl));
      total += ss;
      c += sc;
      w += sw;
      l += sl;
    }
    return MockResult(score: total, maxScore: paper.maxScore, correct: c, wrong: w, left: l, subjects: subs, perQuestion: per);
  }

  /// Rebuilds a stored result by re-marking its saved answers against the paper.
  static MockResult fromDetail(MockPaper paper, String detail) {
    final j = jsonDecode(detail) as Map<String, dynamic>;
    final qs = (j['q'] as List).cast<Map<String, dynamic>>();
    final byId = {for (final x in qs) x['id'] as String: x};
    final answers = [for (final q in paper.questions) byId[q.id]?['a'] as String?];
    final times = [for (final q in paper.questions) (byId[q.id]?['t'] as int?) ?? 0];
    return of(paper, answers, times);
  }

  String toJson() => jsonEncode({
        'subjects': [for (final s in subjects) {'n': s.name, 's': s.score, 'm': s.max, 'c': s.correct, 'w': s.wrong, 'l': s.left}],
        'q': [for (final p in perQuestion) {'id': p.id, 'a': p.answer, 'm': p.marks, 't': p.timeMs}],
      });
}

/// Percentile estimate for a JEE Main score out of 300.
///
/// NTA publishes each candidate's percentile, not a score table; these points follow the widely reported 2025 session
/// score-to-percentile analyses and are shown as an estimate (logged in REPORT.md).
const _jeePercentile = <(int, double)>[
  (0, 0), (20, 15), (30, 30), (40, 47), (50, 62), (60, 73), (70, 80), (80, 85.5), (90, 89), (100, 91.5), (110, 93.6),
  (120, 95), (130, 96), (140, 96.9), (150, 97.5), (160, 98), (170, 98.5), (180, 98.8), (190, 99.1), (200, 99.3),
  (210, 99.5), (220, 99.6), (230, 99.7), (240, 99.8), (250, 99.9), (262, 99.95), (270, 99.98), (280, 99.99), (300, 100),
];

double percentileEstimate(int score) {
  final s = score.clamp(0, 300);
  for (var k = 1; k < _jeePercentile.length; k++) {
    final (x1, y1) = _jeePercentile[k];
    if (s <= x1) {
      final (x0, y0) = _jeePercentile[k - 1];
      return y0 + (y1 - y0) * (s - x0) / (x1 - x0);
    }
  }
  return 100;
}

/// Rank estimate from a percentile, for about 14 lakh candidates (2025 session 1 registrations, rounded).
int rankEstimate(double percentile) => ((100 - percentile) / 100 * 1400000).round() + 1;

/// Assembles the four full mocks from the bank with balanced chapter weightage (6.4).
///
/// Deterministic: the same bank always gives the same papers. Each section walks the units round-robin so every chapter is
/// represented; mock k starts at a different unit and a different depth, so the three JEE papers overlap only where the bank
/// is too small for three disjoint sets.
class MockLibrary {
  MockLibrary(this.content) {
    for (var k = 0; k < 3; k++) {
      papers.add(MockPaper(
        id: 'jee-${k + 1}',
        title: 'JEE Main Mock ${k + 1}',
        pattern: Pattern.jeeMain,
        sections: [
          for (final s in content.subjects)
            MockSection(s.name, [..._pick(s, 'mcq', 20, k, const {}), ..._pick(s, 'num', 5, k, const {})]),
        ],
      ));
    }
    papers.add(MockPaper(
      id: 'bitsat-1',
      title: 'BITSAT Mock 1',
      pattern: Pattern.bitsat,
      sections: [
        for (final s in content.subjects) MockSection(s.name, _pick(s, 'mcq', _bitsatCount[s.id] ?? 40, 3, const {})),
      ],
    ));
  }
  final Content content;
  final List<MockPaper> papers = [];

  static const _bitsatCount = {'physics': 40, 'chemistry': 45, 'maths': 45};

  MockPaper? byId(String id) => papers.where((p) => p.id == id).firstOrNull;

  List<Question> _pick(Subject s, String kind, int n, int k, Set<String> avoid) {
    final byUnit = [
      for (final u in s.units) [for (final q in content.questions) if (q.unit == u.id && q.kind == kind) q],
    ].where((l) => l.isNotEmpty).toList();
    if (byUnit.isEmpty) return const [];
    final total = byUnit.fold<int>(0, (a, l) => a + l.length);
    final want = n.clamp(0, total);
    final out = <Question>[];
    final used = <String>{};
    var round = 0;
    while (out.length < want) {
      for (var j = 0; j < byUnit.length && out.length < want; j++) {
        final list = byUnit[(j + k * 5) % byUnit.length];
        final q = list[(round + k) % list.length];
        if (used.add(q.id)) out.add(q);
      }
      round++;
      if (round > 64) break;
    }
    return out;
  }
}
