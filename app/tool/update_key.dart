// 19.4 release key for the Android update feed.
//   dart run tool/update_key.dart new <file>            writes a fresh private key (keep it offline) and prints the public key
//   dart run tool/update_key.dart public <file>         prints the public key for --dart-define=RW_UPDATE_PUB
//   dart run tool/update_key.dart sign <file> <version> <apk> <url>   prints android.json
//   dart run tool/update_key.dart sign-file <file> <path>   prints the base64 Ed25519 signature of a file (Sparkle's
//                                                           sparkle:edSignature; the same key's public half is SUPublicEDKey)
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:rankwise/crypto/primitives.dart';
import 'package:rankwise/practice/update_feed.dart';

Future<void> main(List<String> a) async {
  if (a.length < 2) {
    stderr.writeln('usage: new|public|sign <keyfile> [version apk url]');
    exit(64);
  }
  final file = File(a[1]);
  switch (a[0]) {
    case 'new':
      if (file.existsSync()) {
        stderr.writeln('${file.path} already exists; refusing to overwrite a release key');
        exit(1);
      }
      final r = Random.secure();
      file.writeAsStringSync(base64.encode(List.generate(32, (_) => r.nextInt(256))));
      if (!Platform.isWindows) Process.runSync('chmod', ['600', file.path]);
      stdout.writeln(base64.encode(await Prim.edPublic(await Prim.edFromSeed(base64.decode(file.readAsStringSync().trim())))));
    case 'public':
      stdout.writeln(base64.encode(await Prim.edPublic(await Prim.edFromSeed(base64.decode(file.readAsStringSync().trim())))));
    case 'sign':
      final kp = await Prim.edFromSeed(base64.decode(file.readAsStringSync().trim()));
      final version = a[2], apk = File(a[3]), url = a[4];
      final sha = hexOf(await Prim.sha256(await apk.readAsBytes()));
      final pub = await Prim.edPublic(kp);
      Future<UpdateFeed> sign(String v) async {
        final bytes = UpdateFeed.signedBytes(v, sha);
        final sig = await Prim.edSign(kp, bytes);
        if (!await Prim.edVerify(pub, bytes, sig)) exit(1);
        return UpdateFeed(version: v, url: url, sha256: sha, sig: sig);
      }

      final appVersion = version.split('.').take(3).join('.');
      final feed = (await sign(appVersion)).toJson();
      if (version != appVersion) {
        final build = await sign(version);
        feed['buildVersion'] = build.version;
        feed['buildSig'] = base64.encode(build.sig);
      }
      final json = const JsonEncoder.withIndent('  ').convert(feed);
      if (UpdateFeed.parse(json) == null) exit(1);
      stdout.writeln(json);
    case 'sign-file':
      final kp = await Prim.edFromSeed(base64.decode(file.readAsStringSync().trim()));
      final bytes = await File(a[2]).readAsBytes();
      final sig = await Prim.edSign(kp, bytes);
      if (!await Prim.edVerify(await Prim.edPublic(kp), bytes, sig)) exit(1);
      stdout.writeln(base64.encode(sig));
    default:
      exit(64);
  }
}
