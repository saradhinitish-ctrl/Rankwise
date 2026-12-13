import 'dart:convert';
import 'dart:typed_data';
import 'package:rankwise/crypto/identity.dart';
import 'package:rankwise/sync/auth.dart';
import 'package:rankwise/sync/firebase_config.dart';
import 'package:rankwise/sync/messenger.dart';
import 'package:rankwise/sync/rtdb.dart';
import 'package:rankwise/sync/store.dart';

Uint8List _seed(int n, int salt) => Uint8List.fromList([for (var i = 0; i < n; i++) (i * 13 + salt * 17 + (i >> 5) * 3) & 0xff]);

class TestDevice {
  TestDevice(this.name, this.person, this.auth, this.db, this.keys, this.cert, this.root);
  final String name, person;
  final FirebaseAuthClient auth;
  final Rtdb db;
  final DeviceKeys keys;
  final DeviceCert cert;
  final PersonRoot root;
  String get uid => auth.uid!;
  Peer asPeer() => Peer(uid: uid, deviceId: keys.deviceId, agreePublic: keys.agreePublic);
  late Messenger messenger;
  final store = MemoryStore();
}

/// Builds a real pair through the real security rules: invites, certificates, counter and the two person roots.
class PairFixture {
  PairFixture(this.pid);
  final String pid;
  final List<TestDevice> devices = [];
  int _n = 0;
  late final FirebaseConfig config = FirebaseConfig.emulator();

  Future<TestDevice> addDevice(String person, PersonRoot root, {required bool first}) async {
    final auth = FirebaseAuthClient(config);
    await auth.signUp();
    final db = Rtdb(config, auth, connectTimeout: const Duration(seconds: 5), idleTimeout: const Duration(seconds: 20), requestTimeout: const Duration(seconds: 10));
    final id = 'dev-$person${devices.where((d) => d.person == person).length + 1}';
    final keys = await DeviceKeys.fromSeed(id, _seed(64, 40 + devices.length));
    final cert = await DeviceCert.issue(root, keys, person: person, platform: 'macos', created: 1765584000000 + devices.length);
    final inv = 'inv${_n++}-$pid';
    // Only a member may invite into an existing pair (rules); the first device invites itself.
    await (devices.isEmpty ? db : devices.first.db).put('i/$inv', {'p': pid, 'e': DateTime.now().millisecondsSinceEpoch + 300000});
    final rid = await root.rootId();
    final slot = devices.isEmpty ? 'a' : (person != devices.first.person && !devices.any((d) => d.person == person) ? 'b' : null);
    await db.multi({
      'p/$pid/k/${auth.uid}': {'c': base64.encode(cert.encode()), 'r': rid, 'i': inv},
      'p/$pid/n': devices.length + 1,
      if (slot != null) 'p/$pid/R/$slot': rid,
    });
    final d = TestDevice(id, person, auth, db, keys, cert, root);
    devices.add(d);
    return d;
  }

  static Future<PairFixture> create(String pid, {int perPerson = 3}) async {
    final f = PairFixture(pid);
    final rootA = await PersonRoot.fromEntropy(_seed(16, 1)), rootB = await PersonRoot.fromEntropy(_seed(16, 2));
    for (var i = 0; i < perPerson; i++) {
      await f.addDevice('a', rootA, first: i == 0);
      await f.addDevice('b', rootB, first: false);
    }
    for (final d in f.devices) {
      d.messenger = Messenger(
        db: d.db, pid: pid, selfUid: d.uid, keys: d.keys, store: d.store,
        peers: [for (final o in f.devices) if (o != d) o.asPeer()],
      );
    }
    return f;
  }

  void close() {
    for (final d in devices) {
      d.db.close();
      d.auth.close();
    }
  }
}
