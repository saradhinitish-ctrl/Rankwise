import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../crypto/primitives.dart';
import '../health/health.dart';
import 'update_feed.dart';

export 'update_feed.dart';

Future<Uint8List> httpGet(Uri u) async {
  final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final r = await (await c.getUrl(u)).close();
    if (r.statusCode != 200) throw HttpException('status ${r.statusCode}', uri: u);
    final b = BytesBuilder(copy: false);
    await for (final part in r) {
      b.add(part);
    }
    return b.toBytes();
  } finally {
    c.close();
  }
}

/// Checks the feed at most every [every] (10 minutes, Kira's request: an update shows as soon as it is ready), downloads into app-private storage, verifies SHA-256 and the signature, and
/// hands the file to the system installer. A file that fails any check is deleted and never installed (UPD-012).
class Updater extends ChangeNotifier {
  Updater({
    required this.feed,
    required this.publicKey,
    required this.dir,
    required this.current,
    this.get = httpGet,
    this.installer,
    this.health,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final Uri feed;
  final List<int> publicKey;
  final Directory dir;
  final String current;
  final Future<Uint8List> Function(Uri) get;
  final Future<bool> Function(File apk)? installer;
  final Health? health;
  final DateTime Function() _now;

  static const every = Duration(minutes: 10);

  /// A downloaded, verified update waiting for the one "Update" tap.
  UpdateFeed? ready;
  File? readyFile;
  bool installing = false;

  /// A newer signed build named by the feed, known before its file is fetched. The card shows from this moment
  /// (Kira, 16 Dec: on the phone the card only came once the whole APK had downloaded, minutes later).
  UpdateFeed? found;

  /// The newer build to tell about: the verified file once it is here, else what the feed named.
  UpdateFeed? get offered => ready ?? found;

  /// "Later" on the card: hidden until the app is opened again or Check for updates is pressed.
  bool hidden = false;

  /// "Okay, update" was tapped before the file was here: fetching, and installing as soon as it checks out.
  bool fetching = false;

  /// Opens the card again (app opened again, or Settings > Check for updates).
  void show() {
    if (!hidden) return;
    hidden = false;
    notifyListeners();
  }

  void later() {
    hidden = true;
    notifyListeners();
  }

  /// One download at a time: the poll, the card's tap and Check for updates share it.
  Future<File?>? _inflight;
  Future<File?> _fetch(UpdateFeed f) => _inflight ??= download(f).whenComplete(() => _inflight = null);

  void _found(UpdateFeed f) {
    if (found?.version == f.version) return;
    found = f;
    notifyListeners();
  }

  File get _stamp => File('${dir.path}/last-check');

  Future<bool> due() async {
    try {
      final last = DateTime.fromMillisecondsSinceEpoch(int.parse(await _stamp.readAsString()));
      return _now().difference(last) >= every || _now().isBefore(last);
    } catch (_) {
      return true;
    }
  }

  Future<void> _mark() async {
    await dir.create(recursive: true);
    await _stamp.writeAsString('${_now().millisecondsSinceEpoch}');
  }

  /// The feed, if it is validly signed and newer than this build; otherwise null.
  Future<UpdateFeed?> check() async => (await _checkFeed()).update;

  Future<({UpdateFeed? update, bool rejected})> _checkFeed() async {
    final f = UpdateFeed.parse(utf8.decode(await get(feed)));
    await _mark();
    if (f == null) return (update: null, rejected: true);
    if (!await Prim.edVerify(publicKey, UpdateFeed.signedBytes(f.version, f.sha256), f.sig)) {
      health?.report(HCode.upd012, ctx: const {'p': 1});
      return (update: null, rejected: true);
    }
    health?.ok(Part.updates);
    return (update: compareVersions(f.version, current) > 0 ? f : null, rejected: false);
  }

  /// Downloads and verifies. Returns the file, or null after deleting anything that does not match.
  Future<File?> download(UpdateFeed f) async {
    await dir.create(recursive: true);
    final out = File('${dir.path}/Rankwise-${f.version}.apk');
    final part = File('${out.path}.part');
    try {
      final bytes = await get(Uri.parse(f.url));
      await part.writeAsBytes(bytes, flush: true);
      final hash = hexOf(await Prim.sha256(await part.readAsBytes()));
      final signed = await Prim.edVerify(publicKey, UpdateFeed.signedBytes(f.version, hash), f.sig);
      if (hash != f.sha256 || !signed) {
        await part.delete();
        health?.report(HCode.upd012, ctx: const {'p': 2});
        return null;
      }
      await part.rename(out.path);
      return out;
    } catch (e) {
      if (await part.exists()) await part.delete();
      rethrow;
    }
  }

  /// The daily run: check, download and verify, then wait for the tap. Old files are cleared first.
  Future<void> run({bool force = false}) async {
    if (!force && (ready != null || !await due())) return;
    try {
      final f = await check();
      if (f == null) return;
      _found(f);
      final file = await _fetch(f);
      if (file == null) return;
      await _arrived(f, file);
    } catch (_) {
      // Offline or the site is down: try again on the next poll. Not a health problem on its own.
    }
  }

  Future<void> _arrived(UpdateFeed f, File file) async {
    if (ready != null) return; // the other caller of the shared download got here first
    ready = f;
    readyFile = file;
    notifyListeners();
    if (fetching) {
      fetching = false;
      await install();
    }
  }

  /// "Okay, update" on the card: installs the verified file, or fetches it first and then installs.
  Future<void> take() async {
    if (ready != null) {
      await install();
      return;
    }
    final f = found;
    if (f == null || fetching) return;
    fetching = true;
    notifyListeners();
    try {
      final file = await _fetch(f);
      if (file != null) {
        await _arrived(f, file);
        return;
      }
    } catch (_) {}
    fetching = false;
    notifyListeners();
  }

  /// Opening the app, and every [soon] while it runs (Kira, 15 Dec): ask the feed now, unless an update is already
  /// waiting or a check is running.
  static const soon = Duration(minutes: 2);
  bool _polling = false;
  Future<void> poll() async {
    if (ready != null || _polling || fetching) return;
    _polling = true;
    try {
      await run(force: true);
    } finally {
      _polling = false;
    }
  }

  /// Settings > Check for updates: checks now whatever the clock says, and says in plain words what it found.
  /// An update it finds opens the update card at once (Kira, 16 Dec).
  Future<String> checkNow() async {
    final r = ready;
    if (r != null) {
      show();
      return 'Rankwise ${r.version} is ready. Tap Update.';
    }
    try {
      final (:update, :rejected) = await _checkFeed();
      if (rejected) return 'The update did not check out. Try again later.';
      final f = update;
      if (f == null) return 'You have the newest version.';
      _found(f);
      show();
      final file = await _fetch(f);
      if (file == null) return 'The update did not check out. Try again later.';
      await _arrived(f, file);
      return 'Rankwise ${f.version} is ready. Tap Update.';
    } catch (_) {
      return "Couldn't reach the update site. Check the connection and try again.";
    }
  }

  /// The one "Update" tap.
  Future<bool> install() async {
    final file = readyFile, inst = installer;
    if (file == null || inst == null || installing) return false;
    installing = true;
    notifyListeners();
    try {
      final ok = await inst(file);
      if (!ok) health?.report(HCode.upd013, ctx: const {'p': 3});
      return ok;
    } catch (_) {
      health?.report(HCode.upd013, ctx: const {'p': 3});
      return false;
    } finally {
      installing = false;
      notifyListeners();
    }
  }

  /// Removes downloaded files once this build is the newest (after an update installed).
  Future<void> tidy() async {
    if (!await dir.exists()) return;
    await for (final e in dir.list()) {
      if (e is File && (e.path.endsWith('.apk') || e.path.endsWith('.part'))) {
        final m = RegExp(r'Rankwise-(\d+\.\d+\.\d+(?:\.\d+)?)\.apk$').firstMatch(e.path);
        if (m == null || compareVersions(m.group(1)!, current) <= 0) await e.delete();
      }
    }
  }
}

/// Android's PackageInstaller session, in MainActivity (19.4).
class NativeInstaller {
  static const _ch = MethodChannel('in.rankwise/update');
  static Future<bool> install(File apk) async => await _ch.invokeMethod<bool>('install', {'path': apk.path}) ?? false;
}

/// The release key's public half, from `--dart-define=RW_UPDATE_PUB=<base64>`. Empty in debug builds: no updates.
const updatePublicKey = String.fromEnvironment('RW_UPDATE_PUB');
const siteBase = String.fromEnvironment('RW_SITE');
