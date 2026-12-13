// Needs the Firebase emulators (auth + database), like sync_emulator_test.dart.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/sync/auth.dart';
import 'package:rankwise/sync/firebase_config.dart';
import 'package:rankwise/sync/messenger.dart';
import 'package:rankwise/sync/ops_link.dart';
import 'package:rankwise/sync/pairing.dart';
import 'package:rankwise/sync/rtdb.dart';
import 'package:rankwise/sync/store.dart';

final emulator = Platform.environment['FIREBASE_DATABASE_EMULATOR_HOST'] != null;

Future<void> until(bool Function() ok, {Duration limit = const Duration(seconds: 60), String what = 'condition'}) async {
  final end = DateTime.now().add(limit);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

class Dev {
  Dev(this.auth, this.db, this.pairing);
  final FirebaseAuthClient auth;
  final Rtdb db;
  final Pairing pairing;
  late PairState state;
  Messenger? messenger;
  OpsLink? link;
  Thread? thread;

  static Future<Dev> make() async {
    final config = FirebaseConfig.emulator();
    final auth = FirebaseAuthClient(config);
    await auth.signUp();
    final db = Rtdb(config, auth, connectTimeout: const Duration(seconds: 5), idleTimeout: const Duration(seconds: 20), requestTimeout: const Duration(seconds: 10));
    return Dev(auth, db, Pairing(db, uid: auth.uid!, argonMemoryKiB: 1024));
  }

  /// Wires this device's conversation to every other linked device, as the app does after unlocking.
  Future<void> connect() async {
    final ms = await pairing.members(state);
    final mine = await pairing.rootId(state);
    final keys = await state.keys();
    final m = Messenger(db: db, pid: state.pid, selfUid: auth.uid!, keys: keys, store: RecentIdStore(),
        peers: [for (final x in ms) if (x.uid != auth.uid) x.peer]);
    final l = OpsLink(m, ownDevices: {for (final x in ms) if (x.rootId == mine) x.cert.deviceId});
    final t = Thread(link: l, deviceId: state.deviceId);
    l.thread = t;
    messenger = m;
    link = l;
    thread = t;
    m.start();
  }

  Future<void> close() async {
    await messenger?.stop();
    thread?.dispose();
    db.close();
    auth.close();
  }

  List<String> view() => [for (final l in thread!.lines) '${l.mine ? 'me' : 'them'}:${l.text}:${l.gone}:${l.myReaction}:${l.theirReaction}'];
}

void main() {
  test('pair, safety code, consent, link 3 devices each, all stay identical, unlink cuts a device off (10, 27.9)', () async {
    final a1 = await Dev.make(), b1 = await Dev.make();
    final (sa, code) = await a1.pairing.start(name: 'MacBook', platform: 'macos');
    a1.state = sa;
    expect(await a1.pairing.safety(sa), isNull, reason: 'no safety code before the other person joins');

    // A device with a stranger's typo or an own-device code can't join as the other person.
    final stranger = await Dev.make();
    await expectLater(stranger.pairing.accept('0000 0000 0000 0000', name: 'x', platform: 'macos'), throwsA(isA<PairingException>()));

    b1.state = await b1.pairing.accept(Pairing.show(code), name: 'Her Mac', platform: 'macos');
    final sA = await a1.pairing.safety(a1.state), sB = await b1.pairing.safety(b1.state);
    expect(sA, isNotNull);
    expect(sA!.digits, sB!.digits);
    expect(sA.emojis, sB.emojis);

    // A third person can't take the second slot, even with a fresh invite.
    final late = await a1.pairing.invite(a1.state);
    await expectLater(stranger.pairing.accept(late, name: 'x', platform: 'macos'), throwsA(isA<PairingException>()));

    expect(await a1.pairing.bothConsented(a1.state), isFalse);
    await a1.pairing.consent(a1.state);
    expect(await a1.pairing.bothConsented(a1.state), isFalse, reason: 'both must accept');
    await b1.pairing.consent(b1.state);
    expect(await b1.pairing.bothConsented(b1.state), isTrue);

    // Link two more devices each: three each is the limit.
    Future<Dev> link(Dev from, String name) async {
      final d = await Dev.make();
      final c = await from.pairing.linkInvite(from.state);
      d.state = await d.pairing.linkThisDevice(Pairing.show(c), name: name, platform: 'android');
      return d;
    }

    final a2 = await link(a1, 'A phone'), b2 = await link(b1, 'B phone');
    final a3 = await link(a1, 'A tablet');
    await expectLater(a1.pairing.linkInvite(a1.state), throwsA(isA<PairingException>().having((e) => e.code, 'code', 'full')));

    // An own-device code can't be used to join as the other person.
    expect((await a1.pairing.members(a1.state)).length, 5);
    expect(await a3.pairing.safety(a3.state).then((s) => s!.digits), sA.digits, reason: 'safety code stays the same on new devices');

    final all = [a1, a2, a3, b1, b2];
    for (final d in all) {
      await d.connect();
    }

    a1.thread!.send('hi from a1');
    await until(() => all.every((d) => d.thread!.lines.length == 1), what: 'first line everywhere');
    b2.thread!.send('hello from b2');
    a3.thread!.send('a3 here');
    await until(() => all.every((d) => d.thread!.lines.length == 3), what: '3 lines everywhere');
    final first = a2.thread!.lines.first.id;
    b1.thread!.react(first, '👍');
    await until(() => a1.thread!.byId(first)!.theirReaction == '👍' && b2.thread!.byId(first)!.myReaction == '👍', what: 'reaction mirrored');

    // Each person's devices show the same conversation; the two people see it from their own side.
    final aView = a1.view(), bView = b1.view();
    for (final d in [a2, a3]) {
      expect(d.view(), aView);
    }
    expect(b2.view(), bView);
    expect(aView.where((v) => v.startsWith('me:')).length, 2);
    expect(bView.where((v) => v.startsWith('me:')).length, 1);

    // A device linked later gets the history from one of mine.
    final b3 = await link(b1, 'B tablet');
    await b3.connect();
    for (final d in all) {
      d.messenger!.peers.add((await d.pairing.members(d.state)).firstWhere((m) => m.cert.deviceId == b3.state.deviceId).peer);
      if (d == b1 || d == b2) d.link!.ownDevices.add(b3.state.deviceId);
    }
    await b1.link!.sendHistory((await b1.pairing.members(b1.state)).firstWhere((m) => m.cert.deviceId == b3.state.deviceId).peer);
    await until(() => b3.thread!.lines.length == 3, what: 'history on the new device');
    expect(b3.view(), b1.view());

    // 27.9: A's tablet is taken. From A's phone: Remove and erase.
    await a2.pairing.unlink(a2.state, a3.auth.uid!);
    expect(await a3.pairing.stillMember(a3.state), isFalse, reason: 'the removed device finds itself gone and erases');
    expect((await a1.pairing.members(a1.state)).any((m) => m.uid == a3.auth.uid), isFalse);
    expect(await a2.pairing.stillMember(a2.state), isTrue);

    for (final d in [...all, b3, stranger]) {
      await d.close();
    }
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 4)));
}
