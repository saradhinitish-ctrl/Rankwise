import 'dart:convert';
import 'bytes.dart';
import 'primitives.dart';

const _emoji = [
  '🌵', '🍎', '🚀', '🎸', '🐢', '🌙', '⚡', '🍋', '🎲', '🐙', '🔔', '🌊', '🍄', '🎈', '🦊', '🧭',
  '🌻', '🍉', '🛶', '🎺', '🐝', '❄️', '🔥', '🍇', '🎯', '🦉', '🪁', '🌈', '🥑', '🎹', '🐧', '⛵',
  '🌴', '🍓', '🚲', '🎻', '🐳', '☀️', '💎', '🍪', '🎨', '🦋', '🪐', '🌋', '🥕', '🥁', '🐘', '🏔️',
  '🌹', '🍒', '🚂', '🎷', '🦀', '⭐', '🔑', '🥨', '🎭', '🐞', '🛸', '🌀', '🍕', '🪀', '🦜', '🗝️',
];

/// 4 emojis + 12 digits derived from both person roots (8.4). Order of the two roots does not matter.
Future<({List<String> emojis, String digits})> safetyCode(List<int> rootPublicA, List<int> rootPublicB) async {
  final pubs = [rootPublicA, rootPublicB]..sort((a, b) {
      for (var i = 0; i < a.length && i < b.length; i++) {
        if (a[i] != b[i]) return a[i] - b[i];
      }
      return a.length - b.length;
    });
  final d = await Prim.hkdf(concat([...pubs]), info: utf8.encode('rankwise-safety-v1'), length: 32);
  final emojis = [for (var i = 0; i < 4; i++) _emoji[d[i] & 63]];
  var n = BigInt.zero;
  for (var i = 4; i < 12; i++) {
    n = (n << 8) | BigInt.from(d[i]);
  }
  final digits = (n % BigInt.from(10).pow(12)).toString().padLeft(12, '0');
  return (emojis: emojis, digits: digits);
}
