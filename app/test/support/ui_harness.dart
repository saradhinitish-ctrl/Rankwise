import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/practice/content.dart';
import 'package:rankwise/ui/margin/desk_art.dart' show DeskTextures;
import 'package:rankwise/ui/widgets/paper.dart';
import 'package:rankwise/ui/widgets/book.dart';

bool _fontsLoaded = false;

/// Loads the bundled fonts and Material Icons so snapshots show real type instead of the test font.
Future<void> loadAppFonts() async {
  if (_fontsLoaded) return;
  Future<void> family(String name, List<String> assets) async {
    final loader = FontLoader(name);
    for (final a in assets) {
      loader.addFont(rootBundle.load(a));
    }
    await loader.load();
  }

  await family('Nunito', ['assets/fonts/Nunito.ttf']);
  await family('Inter', ['assets/fonts/Inter.ttf']);
  await family('Kalam', ['assets/fonts/Kalam-Regular.ttf']);
  await family('JetBrainsMono', ['assets/fonts/JetBrainsMono.ttf']);
  await family('Newsreader', ['assets/fonts/Newsreader-Regular.ttf', 'assets/fonts/Newsreader-Medium.ttf', 'assets/fonts/Newsreader-Italic.ttf']);
  await family('NanumPen', ['assets/fonts/NanumPenScript-Regular.ttf']);
  await family('IMFell', ['assets/fonts/IMFellEnglish-Regular.ttf', 'assets/fonts/IMFellEnglish-Italic.ttf']);
  await family('IMFellSC', ['assets/fonts/IMFellEnglishSC-Regular.ttf']);
  await family('Caslon', ['assets/fonts/LibreCaslonText.ttf', 'assets/fonts/LibreCaslonText-Italic.ttf']);
  await family('Reenie', ['assets/fonts/ReenieBeanie.ttf']);
  await family('CourierPrime', ['assets/fonts/CourierPrime-Bold.ttf']);
  await family('CormorantGaramond', ['assets/fonts/CormorantGaramond.ttf', 'assets/fonts/CormorantGaramond-Italic.ttf']);
  await family('PinyonScript', ['assets/fonts/PinyonScript-Regular.ttf']);
  await family('Cinzel', ['assets/fonts/Cinzel.ttf']);
  await family('InstrumentSerif', ['assets/fonts/InstrumentSerif-Regular.ttf', 'assets/fonts/InstrumentSerif-Italic.ttf']);
  await family('Jost', ['assets/fonts/Jost.ttf']);
  await family('BodoniModa', ['assets/fonts/BodoniModa.ttf', 'assets/fonts/BodoniModa-Italic.ttf']);
  await family('InstrumentSans', ['assets/fonts/InstrumentSans.ttf']);
  await family('PlexMono', ['assets/fonts/IBMPlexMono-Regular.ttf', 'assets/fonts/IBMPlexMono-Medium.ttf']);
  await family('JosefinSlab', ['assets/fonts/JosefinSlab.ttf', 'assets/fonts/JosefinSlab-Italic.ttf']);
  await family('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
  // The emoji font the Android system provides; goldens use the copy shipped with the Flutter engine or the OS.
  for (final path in ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']) {
    if (File(path).existsSync()) {
      final loader = FontLoader('Noto Color Emoji')..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
      await loader.load();
      break;
    }
  }
  // KaTeX fonts from flutter_math_fork, registered under the package prefix as the app does.
  final mathRoot = _packageRoot('flutter_math_fork');
  final pubspec = File('$mathRoot/pubspec.yaml').readAsLinesSync();
  String? current;
  final families = <String, List<String>>{};
  for (final line in pubspec) {
    final f = RegExp(r'^\s*- family:\s*(\S+)').firstMatch(line);
    final a = RegExp(r'^\s*- asset:\s*(\S+)').firstMatch(line);
    if (f != null) current = f.group(1);
    if (a != null && current != null) families.putIfAbsent(current, () => []).add('packages/flutter_math_fork/${a.group(1)}');
  }
  for (final e in families.entries) {
    await family('packages/flutter_math_fork/${e.key}', e.value);
  }
  _fontsLoaded = true;
}

Content? _content;

/// The real bundled content, read from disk.
Content loadContent() => _content ??= Content.parse(
      File('assets/content/syllabus.json').readAsStringSync(),
      File('assets/content/questions.json').readAsStringSync(),
    );

Future<void> loadGrain(WidgetTester tester) async {
  await tester.runAsync(() async {
    await Grain.load();
    await BookTextures.load();
    await DeskTextures.load();
  });
}

String _packageRoot(String name) {
  final config = jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map<String, dynamic>;
  final pkg = (config['packages'] as List).cast<Map<String, dynamic>>().firstWhere((p) => p['name'] == name);
  var uri = Uri.parse(pkg['rootUri'] as String);
  if (!uri.isAbsolute) uri = Uri.file('${Directory.current.path}/.dart_tool/').resolveUri(uri);
  return uri.toFilePath();
}
