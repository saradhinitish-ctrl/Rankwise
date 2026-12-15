import 'dart:async';
import 'dart:typed_data';

import 'media.dart';
import 'thread.dart';
import 'voice.dart';

/// A picked item before sending: its bytes and name.
class Picked {
  Picked(this.name, this.bytes, {this.mime});
  final String name;
  final Uint8List bytes;
  final String? mime;

  bool get isPhoto {
    final n = name.toLowerCase();
    return Photos.sizeOf(bytes) != null || n.endsWith('.heic') || n.endsWith('.webp') || n.endsWith('.gif');
  }
}

/// Everything the conversation needs for media: the store, the voice deck, and the sending pipeline.
class MediaKit {
  MediaKit({required this.store, required this.thread, required this.deck, this.pick, this.export, this.recorder});
  final VoiceRecorder? recorder;
  final MediaStore store;
  final Thread thread;
  final VoiceDeck deck;

  /// The system picker (paperclip). Null in tests.
  final Future<List<Picked>> Function()? pick;

  /// "Export…" from the viewer: the only way out of the protected storage (leak row 28). Returns whether saved.
  final Future<bool> Function(String suggestedName, Uint8List bytes)? export;

  static const maxPerSend = 10;
  static const maxVoice = Duration(minutes: 15);

  /// Photos (album when several) with an optional caption, HD and view once (11.15). The line shows at once with
  /// each photo's shape and thumbnail; it is sent when every photo is re-encoded and encrypted.
  Future<Line> sendPhotos(List<Uint8List> photos, {String caption = '', bool hd = false, bool once = false}) async {
    final items = photos.take(maxPerSend).toList();
    final previews = [
      for (final p in items)
        () {
          final s = Photos.sizeOf(p) ?? (1, 1);
          return Att(kind: AttKind.photo, blob: '', key: Uint8List(0), hash: Uint8List(0), size: p.length, w: s.$1, h: s.$2, thumb: Photos.embeddedThumb(p));
        }()
    ];
    final line = thread.stage(caption, previews, once: once && items.length == 1);
    try {
      final atts = <Att>[];
      for (var i = 0; i < items.length; i++) {
        final thumb = await Photos.thumbnail(items[i]);
        // Show the thumbnail as soon as it exists, before the full photo is ready.
        line.att = [...line.att]..[i] = Att(kind: AttKind.photo, blob: '', key: Uint8List(0), hash: Uint8List(0), size: items[i].length,
            w: previews[i].w, h: previews[i].h, thumb: thumb);
        thread.notifyListeners();
        final prepared = await Photos.prepare(items[i], hd: hd);
        atts.add(await store.add(AttKind.photo, prepared.bytes, w: prepared.w, h: prepared.h, thumb: thumb));
      }
      thread.commit(line.id, atts);
    } catch (_) {
      thread.dropStaged(line.id);
      rethrow;
    }
    return line;
  }

  Future<Line> sendFile(Picked f) async {
    final a = await store.add(AttKind.file, f.bytes, name: f.name, mime: f.mime);
    return thread.send('', att: [a]);
  }

  /// [place] makes it a voice letter that opens only at that place on the receiver's side (round 2).
  Future<Line> sendVoice(Uint8List m4a, Duration length, List<double> dbfs, {String? place}) async {
    final a = await store.add(AttKind.voice, m4a, ms: length.inMilliseconds, wave: waveOf(dbfs), mime: 'audio/mp4');
    return thread.send('', att: [a], lock: place == null ? null : {'pl': place});
  }

  /// View once (11.15): shown once, then this device's copy goes and the sender sees "Opened".
  Future<void> viewedOnce(Line l) async {
    thread.markOpened(l.id);
    for (final a in l.att) {
      await store.forget(a.blob);
    }
  }
}
