// Needs the Firebase emulators: run through `tools/ci.sh` or
//   cd shared/firebase && npx firebase emulators:exec --only auth,database --project demo-rankwise "cd ../../app && flutter test test/sync_emulator_test.dart"
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/crypto/bundle.dart';
import 'package:rankwise/crypto/bytes.dart';
import 'support/pair_fixture.dart';

final emulator = Platform.environment['FIREBASE_DATABASE_EMULATOR_HOST'] != null;

Future<void> until(bool Function() ok, {Duration limit = const Duration(seconds: 150), String what = 'condition'}) async {
  final end = DateTime.now().add(limit);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

void main() {
  test('two devices exchange messages both ways; mailboxes empty after delivery', () async {
    final f = await PairFixture.create('pair-basic-0000000001', perPerson: 1);
    final a = f.devices[0], b = f.devices[1];
    a.messenger.start();
    b.messenger.start();
    for (var i = 0; i < 20; i++) {
      await a.messenger.send(['from a $i']);
      await b.messenger.send(['from b $i']);
    }
    await until(() => a.store.all().length == 40 && b.store.all().length == 40, what: '40 messages on both');
    expect([for (final m in a.store.all()) m.id], [for (final m in b.store.all()) m.id]);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    // Each device may read only its own mailbox (rules), so every device checks its own.
    for (final d in f.devices) {
      expect(await d.db.get('p/${f.pid}/m/${d.uid}'), isNull, reason: 'server holds nothing once everyone has it');
    }
    expect(a.messenger.stats.decryptFailures + b.messenger.stats.decryptFailures, 0);
    await a.messenger.stop();
    await b.messenger.stop();
    f.close();
  }, skip: emulator ? null : 'needs Firebase emulators');

  test('9.4: 3 devices per person, 10,000 messages, random disconnects: identical sets, in order, empty mailboxes', () async {
    final f = await PairFixture.create('pair-soak-000000000001', perPerson: 3);
    for (final d in f.devices) {
      d.messenger.start();
    }
    final perDevice = int.parse(Platform.environment['SOAK_PER_DEVICE'] ?? '1667'); // 6 devices x 1667 = 10,002 messages
    final rnd = Random(42);
    final startedAt = DateTime.now();
    var dropping = true;
    final chaos = Future(() async {
      while (dropping) {
        await Future<void>.delayed(Duration(milliseconds: 150 + rnd.nextInt(350)));
        f.devices[rnd.nextInt(f.devices.length)].db.dropConnections();
      }
    });
    await Future.wait([
      for (final d in f.devices)
        Future(() async {
          var sent = 0;
          while (sent < perDevice) {
            final n = min(1 + rnd.nextInt(10), perDevice - sent);
            await d.messenger.send([for (var i = 0; i < n; i++) '${d.name} #${sent + i}']);
            sent += n;
          }
        }),
    ]);
    dropping = false; // chaos runs while traffic flows; afterwards the system must converge on its own
    await chaos;
    final total = perDevice * f.devices.length;
    // ignore: avoid_print
    print('DIAG sending finished after ${DateTime.now().difference(startedAt).inSeconds}s');
    final progress = Timer.periodic(const Duration(seconds: 10), (_) {
      // ignore: avoid_print
      print('PROG ${DateTime.now().difference(startedAt).inSeconds}s ${[for (final d in f.devices) d.store.all().length]} events=${[for (final d in f.devices) d.messenger.stats.events]}');
    });
    try {
      await until(() => f.devices.every((d) => d.store.all().length == total), limit: const Duration(seconds: 180), what: 'every device to hold $total messages');
    } catch (_) {
      final Object left = {for (final d in f.devices) d.uid: await d.db.get('p/${f.pid}/m/${d.uid}') ?? const {}};
      final per = left is Map ? {for (final e in left.entries) e.key: (e.value as Map).length} : left;
      // ignore: avoid_print
      print('DIAG total=$total mailboxes=${left is Map ? left.map((k, v) => MapEntry(k, (v as Map).length)) : left}');
      for (final d in f.devices) {
        // ignore: avoid_print
        print('DIAG ${d.name}: store=${d.store.all().length} stats recv=${d.messenger.stats.received} dup=${d.messenger.stats.duplicates} fail=${d.messenger.stats.decryptFailures} deleted=${d.messenger.stats.deleted} events=${d.messenger.stats.events} drainErrors=${d.messenger.stats.drainErrors} last=${d.messenger.stats.lastError} bytesDown=${d.db.bytesDown ~/ 1024}KB reconnects=${d.db.reconnects} streamErr=${d.db.lastStreamError} sinceEvent=${DateTime.now().difference(d.messenger.stats.lastEventAt ?? DateTime(2000)).inSeconds}s sinceDrain=${DateTime.now().difference(d.messenger.stats.lastDrainAt ?? DateTime(2000)).inSeconds}s');
      }
      // ignore: avoid_print
      print('DIAG per=$per');
      if (left is Map) {
        for (final e in left.entries) {
          final who = f.devices.firstWhere((d) => d.uid == e.key).name;
          final rows = <String>[];
          for (final c in (e.value as Map).values) {
            final b = base64.decode((c as Map)['b'] as String);
            final fields = unlp(b);
            rows.add('${utf8.decode(fields[0])}#${Bundle.seqOf(fields[1])}');
          }
          // ignore: avoid_print
          print('DIAG left in $who: ${rows.take(12).join(' ')} (${rows.length})');
        }
      }
      rethrow;
    } finally {
      progress.cancel();
    }
    final reference = [for (final m in f.devices.first.store.all()) m.id];
    for (final d in f.devices) {
      expect([for (final m in d.store.all()) m.id], reference, reason: '${d.name} has the identical ordered history');
      expect(d.messenger.stats.decryptFailures, 0, reason: '${d.name} had no decryption failures');
    }
    await Future<void>.delayed(const Duration(seconds: 2));
    for (final d in f.devices) {
      expect(await d.db.get('p/${f.pid}/m/${d.uid}'), isNull, reason: 'every mailbox is empty');
    }
    // own messages never travel back to the sender, and each message was delivered to the 5 other devices exactly once
    final recv = f.devices.fold<int>(0, (s, d) => s + d.messenger.stats.received);
    expect(recv, total * 5);
    for (final d in f.devices) {
      await d.messenger.stop();
    }
    f.close();
  }, timeout: const Timeout(Duration(minutes: 6)), skip: emulator ? null : 'needs Firebase emulators');
}
