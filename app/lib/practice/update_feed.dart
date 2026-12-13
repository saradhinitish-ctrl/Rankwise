import 'dart:convert';
import 'dart:typed_data';

// Pure Dart (no Flutter), so tool/update_key.dart signs feeds with exactly the code the app verifies them with.

/// The Android update feed (19.4): `/updates/android.json` = {version, url, sha256, sig}. `sig` is Ed25519 over
/// [UpdateFeed.signedBytes] with the release key; only its public half is in the app (`--dart-define=RW_UPDATE_PUB`).
class UpdateFeed {
  const UpdateFeed({required this.version, required this.url, required this.sha256, required this.sig});
  final String version, url, sha256;
  final Uint8List sig;

  static Uint8List signedBytes(String version, String sha256) => Uint8List.fromList(utf8.encode('rankwise-update\n$version\n${sha256.toLowerCase()}'));

  static UpdateFeed? parse(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map) return null;
      final v = j['version'], u = j['url'], h = j['sha256'], s = j['sig'];
      if (v is! String || u is! String || h is! String || s is! String) return null;
      if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(v) || !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(h)) return null;
      final uri = Uri.tryParse(u);
      if (uri == null || uri.scheme != 'https') return null;
      return UpdateFeed(version: v, url: u, sha256: h.toLowerCase(), sig: base64.decode(s));
    } catch (_) {
      return null;
    }
  }

  Map<String, String> toJson() => {'version': version, 'url': url, 'sha256': sha256, 'sig': base64.encode(sig)};
}

/// Compares dotted versions numerically: 1.4.10 is newer than 1.4.9.
int compareVersions(String a, String b) {
  final x = a.split('.').map(int.parse).toList(), y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    final c = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (c != 0) return c;
  }
  return 0;
}

String hexOf(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
