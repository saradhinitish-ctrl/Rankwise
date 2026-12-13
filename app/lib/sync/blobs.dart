import 'dart:convert';
import 'dart:typed_data';

import '../crypto/bytes.dart';
import 'rtdb.dart';

/// Media over the relay (9.8, 12A): already-encrypted media goes up as pieces of up to 256 KB (before base64) under
/// `p/{pid}/f/{blobId}/{n}`. Each recipient device downloads, notes it under `d_{uid}`, and the last one deletes
/// the whole blob. Any device deletes blobs older than 7 days when it sweeps.
class BlobRelay {
  BlobRelay(this.db, {required this.pid, required this.uid, DateTime Function()? clock}) : _now = clock ?? DateTime.now;
  final Rtdb db;
  final String pid, uid;
  final DateTime Function() _now;

  static const pieceBytes = 256 * 1024;
  static const keepFor = Duration(days: 7);

  String _path(String blobId) => 'p/$pid/f/$blobId';

  /// Groups the 64 KB cipher chunks into relay pieces of at most [pieceBytes].
  static List<Uint8List> pieces(List<Uint8List> chunks) {
    final out = <Uint8List>[];
    var cur = <Uint8List>[];
    var size = 0;
    for (final c in chunks) {
      if (cur.isNotEmpty && size + c.length + 4 > pieceBytes) {
        out.add(lp(cur));
        cur = [];
        size = 0;
      }
      cur.add(c);
      size += c.length + 4;
    }
    if (cur.isNotEmpty) out.add(lp(cur));
    return out;
  }

  /// Uploads the pieces one by one (progress after each), then the meta record that says the blob is complete.
  Future<void> upload(String blobId, List<Uint8List> chunks, {required int recipients, void Function(double)? progress}) async {
    final ps = pieces(chunks);
    for (var i = 0; i < ps.length; i++) {
      await db.put('${_path(blobId)}/$i', {'b': base64.encode(ps[i]), 't': serverTimestamp});
      progress?.call((i + 1) / (ps.length + 1));
    }
    await db.put('${_path(blobId)}/m', {'b': jsonEncode({'n': ps.length, 'r': recipients, 'c': chunks.length}), 't': serverTimestamp});
    progress?.call(1);
  }

  /// Null while the blob is not complete yet (the sender is still uploading) or already gone.
  Future<List<Uint8List>?> download(String blobId, {void Function(double)? progress}) async {
    final m = await db.get('${_path(blobId)}/m');
    if (m is! Map) return null;
    final meta = jsonDecode(m['b'] as String) as Map<String, dynamic>;
    final n = meta['n'] as int;
    final chunks = <Uint8List>[];
    for (var i = 0; i < n; i++) {
      final p = await db.get('${_path(blobId)}/$i');
      if (p is! Map) return null;
      chunks.addAll([for (final c in unlp(base64.decode(p['b'] as String))) Uint8List.fromList(c)]);
      progress?.call((i + 1) / n);
    }
    await _done(blobId, meta['r'] as int);
    return chunks;
  }

  Future<void> _done(String blobId, int recipients) async {
    await db.put('${_path(blobId)}/d_$uid', {'b': '1', 't': serverTimestamp});
    final got = await db.get(_path(blobId), query: const {'shallow': 'true'});
    final count = got is Map ? got.keys.where((k) => '$k'.startsWith('d_')).length : 0;
    if (count >= recipients) await _erase(blobId, got.keys);
  }

  /// Deletes this blob from the relay (unsent media, or delete for everyone).
  Future<void> remove(String blobId) async {
    final got = await db.get(_path(blobId), query: const {'shallow': 'true'});
    if (got is Map) await _erase(blobId, got.keys);
  }

  /// The rules allow writes per piece only, so a blob goes as one atomic multi-path update of nulls.
  Future<void> _erase(String blobId, Iterable<dynamic> keys) async {
    if (keys.isEmpty) return;
    await db.multi({for (final k in keys) '${_path(blobId)}/$k': null});
  }

  /// Removes every blob older than 7 days (12A). Returns how many went.
  Future<int> sweep() async {
    final all = await db.get('p/$pid/f', query: const {'shallow': 'true'});
    if (all is! Map) return 0;
    var n = 0;
    final now = _now().millisecondsSinceEpoch;
    for (final id in all.keys) {
      final first = await db.get('${_path('$id')}/m/t') ?? await db.get('${_path('$id')}/0/t');
      if (first is int && now - first > keepFor.inMilliseconds) {
        await remove('$id');
        n++;
      }
    }
    return n;
  }
}
