import 'package:characters/characters.dart';
import 'package:flutter/painting.dart';

import 'thread.dart';

/// Position of a line inside its group (11.2): same author, each within 3 minutes of the previous.
enum GroupPos { single, top, middle, bottom }

const groupGap = Duration(minutes: 3);

bool _joins(Line a, Line b) => !a.isNote && !b.isNote && a.mine == b.mine && b.at.difference(a.at) <= groupGap && _sameDay(a.at, b.at);
bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

GroupPos groupPos(List<Line> ls, int i) {
  final before = i > 0 && _joins(ls[i - 1], ls[i]);
  final after = i < ls.length - 1 && _joins(ls[i], ls[i + 1]);
  if (before && after) return GroupPos.middle;
  if (before) return GroupPos.bottom;
  if (after) return GroupPos.top;
  return GroupPos.single;
}

/// Whether a date pill goes above line [i] (11.3).
bool startsDay(List<Line> ls, int i) => i == 0 || !_sameDay(ls[i - 1].at, ls[i].at);

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Today", "Yesterday", a weekday within the last 7 days, else "12 Nov 2026" (11.3).
String dayLabel(DateTime t, DateTime now) {
  final d = DateTime(t.year, t.month, t.day);
  final n = DateTime(now.year, now.month, now.day);
  final days = n.difference(d).inHours ~/ 24;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days > 1 && days < 7) return _weekdays[t.weekday - 1];
  return '${t.day} ${_months[t.month - 1]} ${t.year}';
}

/// "9:41 pm".
String clockLabel(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
}

bool _emojiRune(int r) =>
    (r >= 0x1F000 && r <= 0x1FAFF) || (r >= 0x2600 && r <= 0x27BF) || (r >= 0x2190 && r <= 0x21FF) || (r >= 0x2B00 && r <= 0x2BFF) ||
    r == 0x200D || r == 0xFE0F || r == 0x20E3 || (r >= 0xE0020 && r <= 0xE007F) || r == 0x00A9 || r == 0x00AE || r == 0x3030 || r == 0x303D;

/// 1 to 3 emoji and nothing else → that count (jumbomoji, 11.2); otherwise 0.
int jumboCount(String text) {
  final t = text.trim();
  if (t.isEmpty) return 0;
  final g = t.characters.where((c) => c.trim().isNotEmpty).toList();
  if (g.isEmpty || g.length > 3) return 0;
  for (final c in g) {
    if (!c.runes.any((r) => r >= 0x2190) || !c.runes.every((r) => _emojiRune(r) || (r >= 0x30 && r <= 0x39) || r == 0x23 || r == 0x2A)) return 0;
  }
  return g.length;
}

final _url = RegExp(r'(https?://[^\s]+|www\.[^\s]+\.[^\s]+|[\w.+-]+@[\w-]+\.[\w.]+|\+?\d[\d \-]{7,}\d)');

/// WhatsApp-style formatting (11.8): *bold*, _italic_, ~strike~, `code`, ``` block ```; links, emails and phone numbers
/// styled as links. [highlight] marks search matches.
List<InlineSpan> styledSpans(String text, TextStyle base, {required Color link, required TextStyle mono, String? highlight, Color? mark}) {
  final out = <InlineSpan>[];
  // Code blocks first: their content is never formatted.
  final block = RegExp(r'```([\s\S]+?)```');
  var last = 0;
  for (final m in block.allMatches(text)) {
    out.addAll(_inline(text.substring(last, m.start), base, link, mono, highlight, mark));
    out.add(TextSpan(text: m.group(1), style: mono));
    last = m.end;
  }
  out.addAll(_inline(text.substring(last), base, link, mono, highlight, mark));
  return out;
}

final _marks = RegExp(r'(?<![\w*_~`])([*_~`])(?=\S)(.+?)(?<=\S)\1(?![\w*_~`])');

List<InlineSpan> _inline(String s, TextStyle base, Color link, TextStyle mono, String? hl, Color? mark) {
  final out = <InlineSpan>[];
  var last = 0;
  for (final m in _marks.allMatches(s)) {
    out.addAll(_links(s.substring(last, m.start), base, link, hl, mark));
    final inner = m.group(2)!;
    final style = switch (m.group(1)) {
      '*' => base.copyWith(fontWeight: FontWeight.w700),
      '_' => base.copyWith(fontStyle: FontStyle.italic),
      '~' => base.copyWith(decoration: TextDecoration.lineThrough),
      _ => mono,
    };
    out.addAll(m.group(1) == '`' ? [TextSpan(text: inner, style: style)] : _links(inner, style, link, hl, mark));
    last = m.end;
  }
  out.addAll(_links(s.substring(last), base, link, hl, mark));
  return out;
}

List<InlineSpan> _links(String s, TextStyle base, Color link, String? hl, Color? mark) {
  final out = <InlineSpan>[];
  var last = 0;
  for (final m in _url.allMatches(s)) {
    out.addAll(_hl(s.substring(last, m.start), base, hl, mark));
    out.addAll(_hl(m.group(0)!, base.copyWith(color: link, decoration: TextDecoration.underline, decorationColor: link), hl, mark));
    last = m.end;
  }
  out.addAll(_hl(s.substring(last), base, hl, mark));
  return out;
}

List<InlineSpan> _hl(String s, TextStyle style, String? hl, Color? mark) {
  if (s.isEmpty) return const [];
  if (hl == null || hl.isEmpty || mark == null) return [TextSpan(text: s, style: style)];
  final out = <InlineSpan>[];
  final lower = s.toLowerCase(), q = hl.toLowerCase();
  var i = 0;
  while (true) {
    final j = lower.indexOf(q, i);
    if (j < 0) break;
    if (j > i) out.add(TextSpan(text: s.substring(i, j), style: style));
    out.add(TextSpan(text: s.substring(j, j + q.length), style: style.copyWith(backgroundColor: mark)));
    i = j + q.length;
  }
  if (i < s.length) out.add(TextSpan(text: s.substring(i), style: style));
  return out;
}

/// Plain one-line preview for reply bars and quotes (markers stripped).
String preview(String text) => text.replaceAll(RegExp(r'```|[*_~`]'), '').replaceAll('\n', ' ');

/// `:` autocomplete (11.8): common names to emoji.
const emojiNames = {
  'heart': '❤️', 'heart_eyes': '😍', 'hearts': '💕', 'hug': '🤗', 'joy': '😂', 'laugh': '😆', 'smile': '😊', 'grin': '😁',
  'wink': '😉', 'kiss': '😘', 'cry': '😢', 'sob': '😭', 'pray': '🙏', 'thumbsup': '👍', 'ok': '👌', 'fire': '🔥', 'star': '⭐',
  'sparkles': '✨', 'moon': '🌙', 'sun': '☀️', 'sleepy': '😴', 'think': '🤔', 'shy': '🥺', 'party': '🥳', 'wow': '😮',
  'clap': '👏', 'cake': '🎂', 'coffee': '☕', 'book': '📚', 'pencil': '✏️', 'rocket': '🚀', 'hundred': '💯', 'flower': '🌸',
};

List<MapEntry<String, String>> emojiSuggestions(String prefix) {
  final p = prefix.toLowerCase();
  if (p.length < 2) return const [];
  return emojiNames.entries.where((e) => e.key.startsWith(p)).take(6).toList();
}
