import 'package:flutter/widgets.dart';

import 'practice/content.dart';
import 'ui/app.dart';
import 'ui/widgets/paper.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Grain.load();
  final content = await Content.load();
  runApp(RankwiseApp(content: content));
}
