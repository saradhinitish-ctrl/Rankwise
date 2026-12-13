import 'dart:typed_data';

Uint8List u8(List<int> v) => v is Uint8List ? v : Uint8List.fromList(v);

Uint8List concat(List<List<int>> parts) {
  final out = BytesBuilder(copy: false);
  for (final p in parts) {
    out.add(p);
  }
  return out.toBytes();
}

/// 8-byte big-endian unsigned integer (sequence numbers, lengths in AAD).
Uint8List be64(int v) {
  final b = ByteData(8)..setUint64(0, v);
  return b.buffer.asUint8List();
}

Uint8List be32(int v) {
  final b = ByteData(4)..setUint32(0, v);
  return b.buffer.asUint8List();
}

/// Length-prefixed field list: the one canonical binary encoding used for anything that is signed.
Uint8List lp(List<List<int>> fields) => concat([for (final f in fields) ...[be32(f.length), f]]);

List<List<int>> unlp(List<int> data) {
  final out = <List<int>>[];
  var i = 0;
  final bd = ByteData.sublistView(u8(data));
  while (i < data.length) {
    if (i + 4 > data.length) throw const FormatException('truncated field length');
    final n = bd.getUint32(i);
    i += 4;
    if (i + n > data.length) throw const FormatException('truncated field');
    out.add(data.sublist(i, i + n));
    i += n;
  }
  return out;
}

bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    d |= a[i] ^ b[i];
  }
  return d == 0;
}

/// Overwrite key material in place (best effort; Dart has no guaranteed zeroisation).
void zero(List<int> b) {
  for (var i = 0; i < b.length; i++) {
    b[i] = 0;
  }
}
