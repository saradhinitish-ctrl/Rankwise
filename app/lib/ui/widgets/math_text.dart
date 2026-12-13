import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';

/// Text with inline LaTeX between single dollar signs, as used in question stems and solutions.
class MathText extends StatelessWidget {
  const MathText(this.source, {super.key, required this.style, this.textAlign = TextAlign.start});
  final String source;
  final TextStyle style;
  final TextAlign textAlign;

  static List<(bool, String)> split(String s) {
    final out = <(bool, String)>[];
    final re = RegExp(r'\$([^$]+)\$');
    var last = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > last) out.add((false, s.substring(last, m.start)));
      out.add((true, m.group(1)!));
      last = m.end;
    }
    if (last < s.length) out.add((false, s.substring(last)));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final parts = split(source);
    return Text.rich(
      TextSpan(style: style, children: [
        for (final (isMath, text) in parts)
          if (isMath)
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Math.tex(text, textStyle: style.copyWith(fontSize: (style.fontSize ?? 14.5) * 1.08),
                  onErrorFallback: (e) => Text(text, style: style)),
            )
          else
            TextSpan(text: text),
      ]),
      textAlign: textAlign,
    );
  }
}
