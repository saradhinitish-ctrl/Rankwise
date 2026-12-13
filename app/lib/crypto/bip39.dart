import 'dart:typed_data';
import 'bip39_words.g.dart';
import 'primitives.dart';

/// 12-word recovery phrase (128 bits + 4 bit checksum), standard BIP-39 encoding.
class Bip39 {
  static Future<List<String>> fromEntropy(List<int> entropy) async {
    if (entropy.length != 16) throw ArgumentError('12 words need exactly 16 bytes of entropy');
    final hash = await Prim.sha256(entropy);
    final bits = StringBuffer();
    for (final b in entropy) {
      bits.write(b.toRadixString(2).padLeft(8, '0'));
    }
    bits.write(hash[0].toRadixString(2).padLeft(8, '0').substring(0, 4));
    final s = bits.toString();
    return [for (var i = 0; i < 12; i++) bip39English[int.parse(s.substring(i * 11, i * 11 + 11), radix: 2)]];
  }

  /// Returns the 16 entropy bytes, or throws [FormatException] for an unknown word or a bad checksum.
  static Future<Uint8List> toEntropy(List<String> words) async {
    if (words.length != 12) throw const FormatException('recovery phrase must be 12 words');
    final bits = StringBuffer();
    for (final w in words) {
      final i = bip39English.indexOf(w.trim().toLowerCase());
      if (i < 0) throw FormatException('unknown word: $w');
      bits.write(i.toRadixString(2).padLeft(11, '0'));
    }
    final s = bits.toString();
    final entropy = Uint8List.fromList([for (var i = 0; i < 16; i++) int.parse(s.substring(i * 8, i * 8 + 8), radix: 2)]);
    final hash = await Prim.sha256(entropy);
    if (hash[0].toRadixString(2).padLeft(8, '0').substring(0, 4) != s.substring(128)) throw const FormatException('checksum mismatch');
    return entropy;
  }
}
