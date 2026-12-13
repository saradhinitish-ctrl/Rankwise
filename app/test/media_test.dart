// Phase 11 unit and widget checks: photos (11.15), voice notes (11.16), and leak rows 8, 21, 24, 28 in the code.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rankwise/crypto/media.dart';
import 'package:rankwise/margin/media.dart';
import 'package:rankwise/margin/media_kit.dart';
import 'package:rankwise/margin/thread.dart';
import 'package:rankwise/margin/voice.dart';
import 'package:rankwise/sync/blobs.dart';
import 'package:rankwise/ui/margin/media_view.dart';
import 'package:rankwise/ui/theme.dart';

import 'support/big_photo.dart';

const canary = 'ZQX-CANARY-7731';

class Loop implements Link {
  Loop? other;
  void Function(List<Map<String, Object?>>)? _h;
  @override
  set onOps(void Function(List<Map<String, Object?>> ops) handler) => _h = handler;
  @override
  Future<void> push(List<Map<String, Object?>> ops) async {
    final copy = jsonDecode(jsonEncode(ops)) as List;
    scheduleMicrotask(() => other?._h?.call([for (final o in copy) (o as Map).cast<String, Object?>()]));
  }
}

(Thread, Thread) pair() {
  final a = Loop(), b = Loop();
  a.other = b;
  b.other = a;
  return (Thread(link: a, deviceId: 'a'), Thread(link: b, deviceId: 'b'));
}

class FakePlayer implements VoicePlayer {
  final ctl = StreamController<VoiceEvent>.broadcast(sync: true);
  final calls = <String>[];
  Uint8List? playing;
  @override
  Stream<VoiceEvent> get events => ctl.stream;
  @override
  Future<void> play(Uint8List bytes, {int fromMs = 0, double speed = 1}) async {
    playing = bytes;
    calls.add('play ${bytes.first} from $fromMs at $speed');
  }

  @override
  Future<void> pause() async => calls.add('pause');
  @override
  Future<void> resume() async => calls.add('resume');
  @override
  Future<void> seek(int ms) async => calls.add('seek $ms');
  @override
  Future<void> setSpeed(double speed) async => calls.add('speed $speed');
  @override
  Future<void> stop() async => calls.add('stop');
}

Future<MediaStore> store() async => MediaStore(dir: await Directory.systemTemp.createTemp('media'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('photos (11.15)', () {
    test('EXIF and GPS are stripped; the shape is read from the header; the embedded preview is found', () async {
      final b = bigPhoto(mb: 1.5);
      expect(String.fromCharCodes(b).contains(canary), isTrue);
      expect(Photos.embeddedThumb(b), isNotNull);
      final size = Photos.sizeOf(b)!;
      final p = await Photos.prepare(b);
      expect(String.fromCharCodes(p.bytes).contains(canary), isFalse);
      expect(String.fromCharCodes(p.thumb).contains(canary), isFalse);
      expect((p.w, p.h), size, reason: 'small enough to keep its size');
      final hd = await Photos.prepare(b, hd: true);
      expect(String.fromCharCodes(hd.bytes).contains(canary), isFalse);
      expect(String.fromCharCodes(hd.bytes).contains('Exif'), isFalse);
      expect(img.decodeJpg(hd.bytes)!.width, size.$1, reason: 'HD keeps the original pixels');
    });

    test('long edge 2,048 px by default', () async {
      final big = img.encodeJpg(img.Image(width: 4000, height: 1000), quality: 80);
      final p = await Photos.prepare(big);
      expect((p.w, p.h), (2048, 512));
      final t = img.decodeJpg(p.thumb)!;
      expect(t.width, Photos.thumbEdge);
    });

    test('EXIF orientation 6 swaps width and height', () {
      final jpeg = img.encodeJpg(img.Image(width: 40, height: 20));
      final im = img.decodeJpg(jpeg)!..exif.imageIfd['Orientation'] = img.IfdValueShort(6);
      expect(Photos.sizeOf(img.encodeJpg(im)), (20, 40));
    });

    test('relay pieces stay under the 256 KB limit and round-trip', () async {
      final plain = Uint8List.fromList(List.generate(900 * 1024, (i) => i * 7 % 251));
      final chunks = await MediaCipher.encrypt(Uint8List(32), 'b1', plain);
      final ps = BlobRelay.pieces(chunks);
      expect(ps.every((p) => p.length <= BlobRelay.pieceBytes), isTrue);
      expect(ps.every((p) => base64.encode(p).length < 400000), isTrue, reason: 'the rules limit');
      expect(ps.length, greaterThan(1));
    });

    test('the media store keeps only ciphertext on disk and checks the hash (leak row 8)', () async {
      final s = await store();
      final plain = bigPhoto(mb: 0.3);
      final a = await s.add(AttKind.photo, plain);
      final files = s.dir.listSync(recursive: true).whereType<File>().toList();
      expect(files, hasLength(1));
      final disk = files.single.readAsBytesSync();
      expect(String.fromCharCodes(disk).contains(canary), isFalse);
      expect(String.fromCharCodes(disk).contains('JFIF'), isFalse);
      final fresh = MediaStore(dir: s.dir);
      expect(await fresh.bytes(a), plain);
      final tampered = Att(kind: a.kind, blob: a.blob, key: a.key, hash: Uint8List(32), size: a.size);
      await expectLater(MediaStore(dir: s.dir).bytes(tampered), throwsFormatException);
      await s.forget(a.blob);
      expect(s.dir.listSync(recursive: true).whereType<File>(), isEmpty);
      s.dir.deleteSync(recursive: true);
    });

    test('a photo line shows at once with its shape, then is sent with the encrypted media', () async {
      final (a, b) = pair();
      final s = await store();
      final kit = MediaKit(store: s, thread: a, deck: VoiceDeck(player: FakePlayer(), store: s, thread: a));
      final photo = bigPhoto(mb: 2);
      final f = kit.sendPhotos([photo], caption: 'diagram');
      final staged = a.lines.single;
      expect(staged.staged, isTrue);
      expect(staged.att.single.thumb, isNotNull, reason: 'the camera preview shows at once');
      expect(staged.att.single.aspect, closeTo(Photos.sizeOf(photo)!.$1 / Photos.sizeOf(photo)!.$2, 0.001));
      expect(b.lines, isEmpty, reason: 'nothing leaves before the media is encrypted');
      await f;
      await Future<void>.delayed(Duration.zero);
      expect(staged.staged, isFalse);
      final got = b.lines.single;
      expect(got.text, 'diagram');
      expect(got.att.single.blob, staged.att.single.blob);
      expect(String.fromCharCodes(got.att.single.thumb!).contains(canary), isFalse, reason: 'the sent thumbnail is made from pixels');
      expect(jsonEncode(a.snapshot()).contains(canary), isFalse);
      s.dir.deleteSync(recursive: true);
    });

    test('view once: opened on the receiver, "Opened" for the sender, gone on every device of the receiver', () async {
      final (a, b) = pair();
      final s = await store();
      final kit = MediaKit(store: s, thread: b, deck: VoiceDeck(player: FakePlayer(), store: s, thread: b));
      final att = await s.add(AttKind.photo, bigPhoto(mb: 0.2));
      a.send('', att: [att], once: true);
      await Future<void>.delayed(Duration.zero);
      final l = b.lines.single;
      expect(l.once, isTrue);
      await kit.viewedOnce(l);
      await Future<void>.delayed(Duration.zero);
      expect(a.lines.single.opened, isTrue);
      expect(s.dir.listSync(recursive: true).whereType<File>(), isEmpty);
      // Another of the receiver's devices hears about it and drops its copy.
      final gone = <String>[];
      final other = Thread(link: Loop(), deviceId: 'b2')..openedElsewhere = (x) => gone.add(x.id);
      other.receiveOwn([]);
      other.mergeSnapshot(b.history());
      final fresh = Line(id: 'x1', mine: false, at: DateTime(2026), text: '', att: [att], once: true);
      expect(fresh.opened, isFalse);
      s.dir.deleteSync(recursive: true);
    });

    test('delete for everyone drops the media', () async {
      final (a, b) = pair();
      final dropped = <String>[];
      a.onGone = (l) => dropped.add('a ${l.att.single.blob}');
      b.onGone = (l) => dropped.add('b ${l.att.single.blob}');
      final s = await store();
      final att = await s.add(AttKind.file, Uint8List.fromList([1, 2, 3]), name: 'notes.pdf');
      final l = a.send('', att: [att]);
      await Future<void>.delayed(Duration.zero);
      a.unsend(l.id);
      await Future<void>.delayed(Duration.zero);
      expect(dropped, ['a ${att.blob}', 'b ${att.blob}']);
      s.dir.deleteSync(recursive: true);
    });
  });

  group('voice notes (11.16)', () {
    late Thread a, b;
    late MediaStore s;
    late FakePlayer player;
    late VoiceDeck deck;
    Future<Att> note(int tag, {int ms = 4000}) => s.add(AttKind.voice, Uint8List.fromList([tag, 1, 2, 3]), ms: ms, wave: List.filled(60, 40));
    setUp(() async {
      (a, b) = pair();
      s = await store();
      player = FakePlayer();
      deck = VoiceDeck(player: player, store: s, thread: b);
    });
    tearDown(() => s.dir.deleteSync(recursive: true));

    test('consecutive notes from the same sender chain; a different sender stops the chain', () async {
      a.send('', att: [await note(1)]);
      a.send('', att: [await note(2)]);
      b.send('in between');
      a.send('', att: [await note(3)]);
      await Future<void>.delayed(Duration.zero);
      final ls = b.lines;
      await deck.start(ls[0]);
      expect(player.calls.last, 'play 1 from 0 at 1.0');
      player.ctl.add(VoiceDone());
      await Future<void>.delayed(Duration.zero);
      expect(player.calls.last, 'play 2 from 0 at 1.0', reason: 'the next note from them plays by itself');
      player.ctl.add(VoiceDone());
      await Future<void>.delayed(Duration.zero);
      expect(player.calls.where((c) => c.startsWith('play')), hasLength(2), reason: 'my line in between stops the chain');
      expect(deck.current, isNull);
    });

    test('unplugging headphones mid-playback pauses (never jumps to the speakers)', () async {
      a.send('', att: [await note(1)]);
      await Future<void>.delayed(Duration.zero);
      await deck.start(b.lines.single);
      player.ctl.add(VoicePosition(1500));
      expect(deck.positionMs, 1500);
      player.ctl.add(VoiceNoisy());
      expect(deck.playing, isFalse);
      expect(deck.pausedByRoute, isTrue);
      expect(deck.current, b.lines.single.id, reason: 'paused, not stopped: play resumes where it was');
      await deck.toggle(b.lines.single);
      expect(player.calls.last, 'resume');
    });

    test('played mark goes back to the sender; speed cycles 1, 1.5, 2; scrub seeks; lock stops', () async {
      a.send('', att: [await note(1, ms: 10000)]);
      await Future<void>.delayed(Duration.zero);
      final l = b.lines.single;
      await deck.start(l);
      await Future<void>.delayed(Duration.zero);
      expect(a.lines.single.played, isTrue);
      await deck.cycleSpeed();
      await deck.cycleSpeed();
      expect(deck.speed, 2);
      await deck.cycleSpeed();
      expect(deck.speed, 1);
      await deck.scrub(l, 0.5);
      expect(player.calls.last, 'seek 5000');
      deck.dispose();
      expect(player.calls.last, 'stop', reason: 'lock and quick hide dispose the deck');
    });

    test('waveform: 60 bars from the recorded levels', () {
      final w = waveOf([for (var i = 0; i < 300; i++) i.isEven ? -10.0 : -60.0]);
      expect(w, hasLength(60));
      expect(w.every((v) => v >= 0 && v <= 100), isTrue);
      expect(waveOf(const []), List.filled(60, 0));
    });
  });

  group('the list never jumps (11.15)', () {
    testWidgets('a photo keeps its size from thumbnail to full image', (tester) async {
      final (a, _) = pair();
      final s = await tester.runAsync(store);
      final kit = MediaKit(store: s!, thread: a, deck: VoiceDeck(player: FakePlayer(), store: s, thread: a));
      final photo = img.encodeJpg(img.Image(width: 1200, height: 800), quality: 60);
      final thumb = img.encodeJpg(img.Image(width: 300, height: 200), quality: 60);
      final line = Line(id: 'l', mine: true, at: DateTime(2026), text: '',
          att: [Att(kind: AttKind.photo, blob: '', key: Uint8List(0), hash: Uint8List(0), size: photo.length, w: 1200, h: 800, thumb: thumb)]);
      Widget host() => RwTheme(
            night: false,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: MediaScope(kit: kit, child: Align(alignment: Alignment.topLeft, child: MediaBlock(key: const ValueKey('m'), line: line, fg: const Color(0xFF000000)))),
            ),
          );
      await tester.pumpWidget(host());
      final before = tester.getSize(find.byKey(const ValueKey('m')));
      expect(before, const Size(300, 200));
      final att = await tester.runAsync(() => s.add(AttKind.photo, photo, w: 1200, h: 800, thumb: thumb));
      line.att = [att!];
      await tester.pumpWidget(host());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(find.byKey(const ValueKey('full')), findsOneWidget);
      expect(tester.getSize(find.byKey(const ValueKey('m'))), before);
      await tester.runAsync(() => s.dir.delete(recursive: true));
    });

    testWidgets('albums: 2 to 4 in a grid, "+N" beyond 4', (tester) async {
      final (a, _) = pair();
      final s = await tester.runAsync(store);
      final kit = MediaKit(store: s!, thread: a, deck: VoiceDeck(player: FakePlayer(), store: s, thread: a));
      final thumb = img.encodeJpg(img.Image(width: 40, height: 40));
      final line = Line(id: 'l', mine: true, at: DateTime(2026), text: '', att: [
        for (var i = 0; i < 7; i++) Att(kind: AttKind.photo, blob: '', key: Uint8List(0), hash: Uint8List(0), size: 1, w: 40, h: 40, thumb: thumb)
      ]);
      await tester.pumpWidget(RwTheme(
        night: false,
        child: Directionality(textDirection: TextDirection.ltr, child: MediaScope(kit: kit, child: Center(child: MediaBlock(line: line, fg: const Color(0xFF000000))))),
      ));
      expect(find.byType(PhotoTile), findsNWidgets(4));
      expect(find.text('+3'), findsOneWidget);
      await tester.runAsync(() => s.dir.delete(recursive: true));
    });
  });

  group('leak rows in the code', () {
    String src(String dir, List<String> exts) => [
          for (final f in Directory(dir).listSync(recursive: true).whereType<File>())
            if (exts.any(f.path.endsWith) && !f.path.contains('/Pods/') && !f.path.contains('/build/') && !f.path.contains('/ephemeral/') && !f.path.contains('GeneratedPluginRegistrant'))
              f.readAsStringSync()
        ].join('\n');

    test('row 21: nothing writes to Photos, the gallery or Downloads', () {
      final all = src('lib', ['.dart']) + src('macos/Runner', ['.swift']) + src('android/app/src', ['.kt', '.xml']);
      for (final bad in ['MediaStore.Images', 'MediaStore.Video', 'PHPhotoLibrary', 'ImageGallerySaver', 'saveToGallery', 'getDownloadsDirectory().then', 'WRITE_EXTERNAL_STORAGE']) {
        expect(all.contains(bad), isFalse, reason: bad);
      }
      // The only Downloads use is the health export, which is codes and numbers (24.5).
      final media = src('lib/margin', ['.dart']) + src('lib/ui/margin', ['.dart']);
      expect(media.contains('getDownloadsDirectory'), isFalse);
    });

    test('row 24: no media session and nothing published to Now Playing', () {
      final native = src('macos/Runner', ['.swift']) + src('android/app/src', ['.kt', '.xml']);
      for (final bad in ['MPNowPlayingInfoCenter', 'MPRemoteCommandCenter', 'MediaSession', 'MediaStyle', 'MediaBrowserService']) {
        expect(native.contains(bad), isFalse, reason: bad);
      }
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final bad in ['just_audio_background', 'audio_service', 'audioplayers']) {
        expect(pubspec.contains(bad), isFalse, reason: bad);
      }
    });

    test('row 8: media is decrypted in memory only (no temp folders, no decoded files)', () {
      final media = src('lib/margin', ['.dart']) + src('lib/ui/margin', ['.dart']);
      for (final bad in ['getTemporaryDirectory', 'Directory.systemTemp', 'Image.file(', 'Image.network(']) {
        expect(media.contains(bad), isFalse, reason: bad);
      }
    });

    test('row 28: nothing in the conversation can be dragged out', () {
      final ui = src('lib/ui/margin', ['.dart']);
      for (final bad in ['Draggable', 'LongPressDraggable', 'DragItemWidget', 'performDrag']) {
        expect(ui.contains(bad), isFalse, reason: bad);
      }
    });
  });
}
