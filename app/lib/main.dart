import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'practice/content.dart';
import 'practice/db.dart';
import 'practice/repo.dart';
import 'ui/app.dart';
import 'ui/margin/margin_area.dart';
import 'ui/margin/desk_art.dart' show DeskTextures;
import 'ui/widgets/paper.dart';
import 'vault/door.dart';
import 'vault/local_stores.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Grain.load();
  await DeskTextures.load();
  final content = await Content.load();
  final repo = PracticeRepo(await PracticeDb.open(), content);
  final door = await Door.open(supportDir: await getApplicationSupportDirectory(), secure: PlatformSecureStore());
  runApp(RankwiseApp(
    content: content,
    repo: repo,
    onEntry: door.knock,
    privateBuilder: (context, outcome, close) => MarginArea(door: door, outcome: outcome, close: close),
  ));
}
