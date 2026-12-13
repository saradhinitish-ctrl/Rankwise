import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'practice/content.dart';
import 'practice/db.dart';
import 'practice/repo.dart';
import 'ui/app.dart';
import 'margin/desk_session.dart';
import 'sync/firebase_config.dart';
import 'ui/margin/desk_host.dart';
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
  final config = await _config();
  final door = await Door.open(supportDir: await getApplicationSupportDirectory(), secure: PlatformSecureStore());
  runApp(RankwiseApp(
    content: content,
    repo: repo,
    onEntry: door.knock,
    privateBuilder: (context, outcome, close) => MarginArea(
      door: door,
      outcome: outcome,
      close: close,
      body: (context, key, lock) => DeskLoader(
        onLock: lock,
        create: () => DeskSession(
          dir: door.privateDir,
          key: key,
          config: config,
          platform: Platform.isAndroid ? 'android' : 'macos',
          deviceName: Platform.isAndroid ? 'Phone' : 'Mac',
          onRemoved: door.eraseLocal,
        ),
      ),
    ),
  ));
}

/// Sync settings from config/firebase.json (not secret, 27.3). An empty file means this build isn't set up yet.
Future<FirebaseConfig?> _config() async {
  try {
    final j = jsonDecode(await rootBundle.loadString('config/firebase.json')) as Map<String, dynamic>;
    return j['apiKey'] == null ? null : FirebaseConfig.fromJson(j);
  } catch (_) {
    return null;
  }
}
