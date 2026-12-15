import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../crypto/bytes.dart';
import '../crypto/media.dart';
import '../sync/blobs.dart';

/// What one attachment is: a photo, a voice note or a file (11.15, 11.16). It travels inside the line, which is
/// already end-to-end encrypted, with the media key and the plaintext hash. The bytes travel separately.
enum AttKind { photo, voice, file }

class Att {
  Att({required this.kind, required this.blob, required this.key, required this.hash, required this.size, this.w = 0, this.h = 0,
      this.thumb, this.ms = 0, this.wave = const [], this.name, this.mime});
  final AttKind kind;
  final String blob;
  final Uint8List key, hash;
  final int size, w, h, ms;
  final Uint8List? thumb; // small JPEG shown at once (photos)
  final List<int> wave; // 60 bars, 0..100 (voice)
  final String? name, mime; // files only

  double get aspect => w > 0 && h > 0 ? w / h : 1;

  Map<String, Object?> toJson() => {
        'k': kind.index, 'b': blob, 'key': base64.encode(key), 'h': base64.encode(hash), 'n': size,
        if (w > 0) 'w': w, if (h > 0) 'hh': h, if (thumb != null) 'th': base64.encode(thumb!), if (ms > 0) 'd': ms,
        if (wave.isNotEmpty) 'wv': wave, if (name != null) 'nm': name, if (mime != null) 'mt': mime,
      };

  static Att fromJson(Map<String, dynamic> j) => Att(
        kind: AttKind.values[j['k'] as int], blob: j['b'] as String, key: base64.decode(j['key'] as String), hash: base64.decode(j['h'] as String),
        size: j['n'] as int, w: (j['w'] as int?) ?? 0, h: (j['hh'] as int?) ?? 0, thumb: j['th'] == null ? null : base64.decode(j['th'] as String),
        ms: (j['d'] as int?) ?? 0, wave: ((j['wv'] as List?) ?? const []).cast<int>(), name: j['nm'] as String?, mime: j['mt'] as String?,
      );
}

/// A photo ready to send: re-encoded (so EXIF and GPS are gone), its size, and the thumbnail for the line.
class PreparedPhoto {
  PreparedPhoto(this.bytes, this.w, this.h, this.thumb);
  final Uint8List bytes, thumb;
  final int w, h;
}

class Photos {
  static const longEdge = 2048;
  static const hdLimit = 25 * 1024 * 1024;
  static const thumbEdge = 320;

  /// Width and height from the file's header, without decoding the pixels (so a 12 MB photo's bubble can reserve
  /// its exact shape at once). Handles JPEG (with EXIF orientation 5 to 8 swapping) and PNG.
  static (int, int)? sizeOf(Uint8List b) {
    if (b.length > 24 && b[0] == 0x89 && b[1] == 0x50) {
      final d = ByteData.sublistView(b);
      return (d.getUint32(16), d.getUint32(20));
    }
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
    var i = 2, orient = 1;
    while (i + 9 < b.length) {
      if (b[i] != 0xFF) return null;
      final marker = b[i + 1];
      final len = (b[i + 2] << 8) | b[i + 3];
      if (marker == 0xE1 && i + 10 < b.length && String.fromCharCodes(b.sublist(i + 4, i + 8)) == 'Exif') orient = _orientation(b, i + 10, len - 8);
      if (marker >= 0xC0 && marker <= 0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC) {
        final h = (b[i + 5] << 8) | b[i + 6], w = (b[i + 7] << 8) | b[i + 8];
        return orient >= 5 ? (h, w) : (w, h);
      }
      i += 2 + len;
    }
    return null;
  }

  static int _orientation(Uint8List b, int start, int len) {
    try {
      final d = ByteData.sublistView(b, start, min(b.length, start + len));
      final le = d.getUint16(0) == 0x4949;
      final e = le ? Endian.little : Endian.big;
      final ifd = d.getUint32(4, e);
      final n = d.getUint16(ifd, e);
      for (var k = 0; k < n; k++) {
        final o = ifd + 2 + k * 12;
        if (d.getUint16(o, e) == 0x0112) return d.getUint16(o + 8, e);
      }
    } catch (_) {}
    return 1;
  }

  /// The small preview a camera embeds in the EXIF block (IFD1), or null. Shown at once on this device only; what is
  /// sent is a thumbnail made from the pixels, so no camera metadata travels.
  static Uint8List? embeddedThumb(Uint8List b) {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
    var i = 2;
    while (i + 10 < b.length && b[i] == 0xFF) {
      final marker = b[i + 1];
      final len = (b[i + 2] << 8) | b[i + 3];
      if (marker == 0xDA) return null;
      if (marker == 0xE1 && String.fromCharCodes(b.sublist(i + 4, i + 8)) == 'Exif') {
        try {
          final t = i + 10;
          final d = ByteData.sublistView(b, t, min(b.length, i + 2 + len));
          final e = d.getUint16(0) == 0x4949 ? Endian.little : Endian.big;
          final ifd0 = d.getUint32(4, e);
          final next = d.getUint32(ifd0 + 2 + d.getUint16(ifd0, e) * 12, e);
          if (next == 0) return null;
          int? off, n;
          for (var k = 0; k < d.getUint16(next, e); k++) {
            final o = next + 2 + k * 12;
            final tag = d.getUint16(o, e);
            if (tag == 0x0201) off = d.getUint32(o + 8, e);
            if (tag == 0x0202) n = d.getUint32(o + 8, e);
          }
          if (off == null || n == null || off + n > d.lengthInBytes) return null;
          final thumb = Uint8List.sublistView(b, t + off, t + off + n);
          return thumb.length > 2 && thumb[0] == 0xFF && thumb[1] == 0xD8 ? Uint8List.fromList(thumb) : null;
        } catch (_) {
          return null;
        }
      }
      i += 2 + len;
    }
    return null;
  }

  /// A JPEG with every APPn (EXIF, XMP, ICC with names) and comment segment removed; the pixels are untouched.
  static Uint8List stripJpeg(Uint8List b) {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return b;
    final out = BytesBuilder(copy: false)..add([0xFF, 0xD8]);
    var i = 2;
    while (i + 4 <= b.length) {
      if (b[i] != 0xFF) break;
      final marker = b[i + 1];
      if (marker == 0xDA) {
        out.add(b.sublist(i));
        return out.toBytes();
      }
      final len = (b[i + 2] << 8) | b[i + 3];
      final keep = !(marker >= 0xE1 && marker <= 0xEF) && marker != 0xFE;
      if (keep) out.add(b.sublist(i, i + 2 + len));
      i += 2 + len;
    }
    return b;
  }

  /// The thumbnail, decoded natively at a small size (fast even for a 12 MB photo).
  static Future<Uint8List> thumbnail(Uint8List original) async {
    final codec = await ui.instantiateImageCodecWithSize(await ui.ImmutableBuffer.fromUint8List(original),
        getTargetSize: (w, h) => w >= h ? ui.TargetImageSize(width: min(w, thumbEdge)) : ui.TargetImageSize(height: min(h, thumbEdge)));
    final frame = await codec.getNextFrame();
    final rgba = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = frame.image.width, h = frame.image.height;
    frame.image.dispose();
    return _jpeg((rgba!.buffer.asUint8List(), w, h, 70)); // small: an isolate would cost more than the encode
  }

  /// Full photo for sending: long edge 2,048 px at quality 0.8, or with HD the original (metadata stripped) up to 25 MB.
  static Future<PreparedPhoto> prepare(Uint8List original, {bool hd = false}) async {
    final thumb = await thumbnail(original);
    final size = sizeOf(original);
    if (hd && original.length <= hdLimit && size != null && original[0] == 0xFF) {
      return PreparedPhoto(stripJpeg(original), size.$1, size.$2, thumb);
    }
    final codec = await ui.instantiateImageCodecWithSize(await ui.ImmutableBuffer.fromUint8List(original),
        getTargetSize: (w, h) => max(w, h) <= longEdge ? ui.TargetImageSize(width: w, height: h) : (w >= h ? ui.TargetImageSize(width: longEdge) : ui.TargetImageSize(height: longEdge)));
    final frame = await codec.getNextFrame();
    final rgba = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = frame.image.width, h = frame.image.height;
    frame.image.dispose();
    final jpeg = await compute(_jpeg, (rgba!.buffer.asUint8List(), w, h, 80));
    return PreparedPhoto(jpeg, w, h, thumb);
  }

  static Uint8List _jpeg((Uint8List, int, int, int) a) {
    final im = img.Image.fromBytes(width: a.$2, height: a.$3, bytes: a.$1.buffer, numChannels: 4, order: img.ChannelOrder.rgba);
    return img.encodeJpg(im, quality: a.$4);
  }
}

/// 60 bars for a voice note's waveform from the amplitudes sampled while recording (dBFS, -160..0).
List<int> waveOf(List<double> dbfs, {int bars = 60}) {
  if (dbfs.isEmpty) return List.filled(bars, 0);
  final out = <int>[];
  for (var i = 0; i < bars; i++) {
    final a = (i * dbfs.length / bars).floor(), b = max(a + 1, ((i + 1) * dbfs.length / bars).floor());
    final peak = dbfs.sublist(a, min(b, dbfs.length)).fold(-160.0, max);
    out.add(((peak.clamp(-50, 0) + 50) * 2).round());
  }
  return out;
}

/// Where media lives on this device (leak rows 8 and 21): encrypted pieces in the private folder, decrypted bytes
/// only in memory, never in Photos, the gallery, Downloads or a temp folder.
class MediaStore extends ChangeNotifier {
  MediaStore({required this.dir, this.relay, this.recipients = 1, this.memoryBytes = 96 * 1024 * 1024});
  final Directory dir;
  BlobRelay? relay;
  int recipients;
  final int memoryBytes;

  /// Pauses between download attempts while the blob is not complete on the relay yet.
  List<Duration> retries = const [Duration(milliseconds: 500), Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 4),
    Duration(seconds: 8), Duration(seconds: 15), Duration(seconds: 30), Duration(seconds: 60), Duration(seconds: 60)];

  /// Upload or download progress by blob id, 0..1. Absent once complete.
  final Map<String, double> progress = {};
  final LinkedHashMap<String, Uint8List> _mem = LinkedHashMap();
  int _memSize = 0;
  final Map<String, Future<Uint8List?>> _loading = {};

  File _file(String blob) => File('${dir.path}/b/$blob');

  static String newBlobId() {
    final r = Random.secure();
    return [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  /// Encrypts once, keeps the encrypted copy here, puts the plaintext in memory for instant display, and uploads.
  Future<Att> add(AttKind kind, Uint8List plain, {int w = 0, int h = 0, Uint8List? thumb, int ms = 0, List<int> wave = const [], String? name, String? mime}) async {
    final r = Random.secure();
    final key = Uint8List.fromList([for (var i = 0; i < 32; i++) r.nextInt(256)]);
    final blob = newBlobId();
    final hash = await MediaCipher.hash(plain);
    final chunks = await MediaCipher.encrypt(key, blob, plain);
    await _keep(blob, chunks);
    _remember(blob, plain);
    final a = Att(kind: kind, blob: blob, key: key, hash: hash, size: plain.length, w: w, h: h, thumb: thumb, ms: ms, wave: wave, name: name, mime: mime);
    unawaited(upload(a, chunks));
    return a;
  }

  Future<void> upload(Att a, [List<Uint8List>? chunks]) async {
    final r = relay;
    if (r == null) return;
    progress[a.blob] = 0;
    notifyListeners();
    try {
      await r.upload(a.blob, chunks ?? await _local(a.blob) ?? const [], recipients: recipients, progress: (p) {
        progress[a.blob] = p;
        notifyListeners();
      });
      progress.remove(a.blob);
    } catch (_) {
      progress.remove(a.blob); // retried when the line is resent
    }
    notifyListeners();
  }

  /// The plaintext, from memory, the encrypted copy here, or the relay. Null while it isn't available yet.
  Future<Uint8List?> bytes(Att a) {
    final m = _mem.remove(a.blob);
    if (m != null) {
      _mem[a.blob] = m;
      return Future.value(m);
    }
    // A block body: an arrow would hand the removed future back to whenComplete, which would then wait on itself.
    return _loading[a.blob] ??= _load(a).whenComplete(() {
      _loading.remove(a.blob);
    });
  }

  bool has(Att a) => _mem.containsKey(a.blob);

  Future<Uint8List?> _load(Att a) async {
    var chunks = await _local(a.blob);
    if (chunks == null) {
      final r = relay;
      if (r == null) return null;
      progress[a.blob] = 0;
      notifyListeners();
      try {
        // The line can arrive before the sender's upload has finished: wait for it, backing off, for about 3 minutes.
        for (var i = 0; chunks == null && i < retries.length + 1; i++) {
          if (i > 0) await Future<void>.delayed(retries[i - 1]);
          chunks = await r.download(a.blob, progress: (p) {
            progress[a.blob] = p;
            notifyListeners();
          });
        }
      } finally {
        progress.remove(a.blob);
        notifyListeners();
      }
      if (chunks == null) return null;
      await _keep(a.blob, chunks);
    }
    final plain = await MediaCipher.decrypt(a.key, a.blob, chunks);
    if (!listEquals(await MediaCipher.hash(plain), a.hash)) throw const FormatException('media hash');
    _remember(a.blob, plain);
    notifyListeners();
    return plain;
  }

  Future<void> _keep(String blob, List<Uint8List> chunks) async {
    final f = _file(blob);
    if (!await dir.exists()) return; // never recreate the private folder after a wipe
    await f.parent.create();
    await f.writeAsBytes(lp(chunks), flush: true);
  }

  Future<List<Uint8List>?> _local(String blob) async {
    final f = _file(blob);
    if (!await f.exists()) return null;
    return [for (final c in unlp(await f.readAsBytes())) Uint8List.fromList(c)];
  }

  void _remember(String blob, Uint8List plain) {
    _mem[blob] = plain;
    _memSize += plain.length;
    while (_memSize > memoryBytes && _mem.length > 1) {
      final k = _mem.keys.first;
      _memSize -= _mem.remove(k)!.length;
    }
  }

  /// Time capsule: fetches and keeps the encrypted bytes now, without the key (which arrives on the day), so the relay's
  /// 7-day sweep can't take them first. Retries like a normal download while the sender's upload finishes.
  Future<bool> prefetch(String blob) async {
    if (blob.isEmpty || await _local(blob) != null) return true;
    final r = relay;
    if (r == null) return false;
    List<Uint8List>? chunks;
    for (var i = 0; chunks == null && i < retries.length + 1; i++) {
      if (i > 0) await Future<void>.delayed(retries[i - 1]);
      try {
        chunks = await r.download(blob);
      } catch (_) {}
    }
    if (chunks == null) return false;
    await _keep(blob, chunks);
    return true;
  }

  /// View once after viewing, or delete for everyone: the encrypted copy and the memory copy both go.
  Future<void> forget(String blob) async {
    final m = _mem.remove(blob);
    if (m != null) _memSize -= m.length;
    final f = _file(blob);
    if (await f.exists()) await f.delete();
    notifyListeners();
  }
}
