// Needs the Firebase emulators (auth + database). Spec 11.15: media between two real sessions over the relay.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rankwise/margin/desk_session.dart';
import 'package:rankwise/margin/media.dart';
import 'package:rankwise/margin/voice.dart';
import 'package:rankwise/sync/firebase_config.dart';

import 'support/big_photo.dart';

final emulator = Platform.environment['FIREBASE_DATABASE_EMULATOR_HOST'] != null;

Future<void> until(bool Function() ok, {Duration limit = const Duration(seconds: 90), String what = 'condition'}) async {
  final end = DateTime.now().add(limit);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('timed out waiting for $what');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

class QuietPlayer implements VoicePlayer {
  final ctl = StreamController<VoiceEvent>.broadcast();
  Uint8List? playing;
  @override
  Stream<VoiceEvent> get events => ctl.stream;
  @override
  Future<void> play(Uint8List bytes, {int fromMs = 0, double speed = 1}) async => playing = bytes;
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> seek(int ms) async {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // the test binding fakes HTTP; this test talks to the real emulators

  test('a 12 MB photo and a voice note go between two real sessions, encrypted, and leave the relay once received', () async {
    final tmp = await Directory.systemTemp.createTemp('media');
    final key = Uint8List.fromList(List.generate(32, (i) => i * 11));
    final players = <QuietPlayer>[];
    DeskSession make(String name) => DeskSession(dir: Directory('${tmp.path}/$name'), key: key, config: FirebaseConfig.emulator(),
        deviceName: name, voicePlayer: () => (QuietPlayer()..let(players.add)));
    final a = make('a'), b = make('b');
    await a.open();
    await b.open();
    await a.invite();
    await b.join(a.code!);
    await until(() => a.step == DeskStep.safety && b.step == DeskStep.safety, what: 'safety code');
    a.confirmSafety();
    b.confirmSafety();
    await a.agree();
    await b.agree();
    await until(() => a.step == DeskStep.phrase && b.step == DeskStep.phrase, what: 'consent');
    await a.phraseWritten();
    await b.phraseWritten();
    await until(() => a.media != null && b.media != null, what: 'media kits');

    // --- the photo ---
    const canary = 'ZQX-CANARY-7731';
    final photo = bigPhoto(mb: 12, canary: canary);
    final seen = <double>[];
    void track() => seen.addAll(a.media!.store.progress.values);
    a.media!.store.addListener(track);

    final sw = Stopwatch()..start();
    final sending = a.media!.sendPhotos([photo], caption: 'board work', hd: true);
    final previewMs = sw.elapsedMicroseconds / 1000;
    final staged = a.thread!.lines.last;
    expect(staged.att.single.thumb, isNotNull, reason: 'the preview is there as soon as the photo is chosen');
    stderr.writeln('MEASURE photo preview ${previewMs.toStringAsFixed(1)} ms for ${(photo.length / 1e6).toStringAsFixed(1)} MB');
    expect(previewMs, lessThan(100));

    await sending;
    final att = staged.att.single;
    await until(() => !a.media!.store.progress.containsKey(att.blob) && seen.isNotEmpty, what: 'upload done');
    stderr.writeln('MEASURE photo upload ${sw.elapsedMilliseconds} ms, ${att.size} bytes, progress ${seen.length} steps');
    a.media!.store.removeListener(track);
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i], greaterThanOrEqualTo(seen[i - 1]), reason: 'progress only moves forward');
    }
    expect(seen.last, 1.0);

    await until(() => b.thread!.lines.any((l) => l.att.isNotEmpty), what: 'photo line delivered');
    final got = b.thread!.lines.lastWhere((l) => l.att.isNotEmpty);
    expect(got.text, 'board work');
    expect(got.att.single.thumb, isNotNull, reason: 'the receiver shows the thumbnail before the full image');
    final rx = Stopwatch()..start();
    final full = await b.media!.store.bytes(got.att.single);
    stderr.writeln('MEASURE photo download ${rx.elapsedMilliseconds} ms');
    expect(full, isNotNull);
    expect(full!.length, att.size);
    expect(String.fromCharCodes(full).contains(canary), isFalse, reason: 'EXIF and GPS are gone before sending');
    expect(full.sublist(0, 2), [0xFF, 0xD8]);

    // The last recipient deletes the blob from the relay.
    expect(await a.media!.store.relay!.download(att.blob), isNull, reason: 'the relay copy is gone after receipt');

    // --- the voice note ---
    final voice = Uint8List.fromList([for (var i = 0; i < 90000; i++) (i * 31 + 7) & 0xFF]);
    await a.media!.sendVoice(voice, const Duration(seconds: 7), [for (var i = 0; i < 70; i++) -40.0 + (i % 20)]);
    await until(() => b.thread!.lines.any((l) => l.att.isNotEmpty && l.att.single.kind == AttKind.voice), what: 'voice line');
    final vline = b.thread!.lines.lastWhere((l) => l.att.isNotEmpty && l.att.single.kind == AttKind.voice);
    expect(vline.att.single.ms, 7000);
    expect(vline.att.single.wave, hasLength(60));
    await b.media!.deck.toggle(vline);
    await until(() => players.any((p) => p.playing != null), what: 'voice playing');
    expect(players.firstWhere((p) => p.playing != null).playing, voice);
    expect(vline.played, isTrue);

    // Only ciphertext on both devices' disks.
    await Future<void>.delayed(const Duration(milliseconds: 500)); // let pending sealed saves land
    var scanned = 0;
    for (final f in tmp.listSync(recursive: true).whereType<File>()) {
      final Uint8List raw;
      try {
        raw = f.readAsBytesSync();
      } on PathNotFoundException {
        continue; // an atomic save's temp file, renamed while listing
      }
      scanned++;
      final s = String.fromCharCodes(raw);
      expect(s.contains(canary), isFalse, reason: '${f.path} holds no photo metadata');
      expect(s.contains('JFIF') || s.contains('Exif'), isFalse, reason: '${f.path} holds no plain image');
      expect(s.contains('board work'), isFalse, reason: '${f.path} is sealed');
    }
    expect(scanned, greaterThan(4));

    a.dispose();
    b.dispose();
    await tmp.delete(recursive: true);
  }, skip: emulator ? null : 'needs Firebase emulators', timeout: const Timeout(Duration(minutes: 5)));
}

extension<T> on T {
  T let(void Function(T) f) {
    f(this);
    return this;
  }
}
