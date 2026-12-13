import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// 24.5: "Export report" writes `health-<date>.json` and `.md`; "Copy summary" copies the Markdown as concealed
/// data (clipboard managers skip it) and clears it after 60 s if it is still there.
class HealthExport {
  static const _ch = MethodChannel('in.rankwise/system');

  static String stamp(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}-${t.hour.toString().padLeft(2, '0')}${t.minute.toString().padLeft(2, '0')}';

  /// Writes both files into [dir] (default: Downloads, else app documents) and returns the json file's path.
  static Future<String> write(Map<String, Object?> json, String md, {Directory? dir, DateTime? now}) async {
    final d = dir ?? await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
    await d.create(recursive: true);
    final name = 'health-${stamp(now ?? DateTime.now())}';
    final j = File('${d.path}/$name.json');
    await j.writeAsString(const JsonEncoder.withIndent('  ').convert(json));
    await File('${d.path}/$name.md').writeAsString(md);
    return j.path;
  }

  static Timer? _clear;

  static Future<void> copy(String md, {Duration clearAfter = const Duration(seconds: 60)}) async {
    var done = false;
    try {
      done = await _ch.invokeMethod<bool>('copyConcealed', {'text': md}) ?? false;
    } catch (_) {}
    if (!done) await Clipboard.setData(ClipboardData(text: md));
    _clear?.cancel();
    _clear = Timer(clearAfter, () async {
      final now = await Clipboard.getData(Clipboard.kTextPlain);
      if (now?.text == md) await Clipboard.setData(const ClipboardData(text: ''));
    });
  }
}
