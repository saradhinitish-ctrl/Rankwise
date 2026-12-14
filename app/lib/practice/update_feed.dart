import 'dart:convert';
import 'dart:typed_data';

// Pure Dart (no Flutter), so tool/update_key.dart signs feeds with exactly the code the app verifies them with.

/// The Android update feed (19.4). Older APKs read the three-part version and signature.
/// Newer APKs prefer the optional buildVersion and buildSig fields, signed over the full version.
class UpdateFeed {
  const UpdateFeed({required this.version, required this.url, required this.sha256, required this.sig});
  final String version, url, sha256;
  final Uint8List sig;

  static Uint8List signedBytes(String version, String sha256) => Uint8List.fromList(utf8.encode('rankwise-update\n$version\n${sha256.toLowerCase()}'));

  static UpdateFeed? parse(String text) {
    try {
      final j = jsonDecode(text);
      if (j is! Map) return null;
      final u = j['url'], h = j['sha256'];
      var v = j['version'], s = j['sig'];
      if (j.containsKey('buildVersion') || j.containsKey('buildSig')) {
        final build = j['buildVersion'];
        if (v is! String || build is! String || !RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(build) ||
            build.substring(0, build.lastIndexOf('.')) != v) {
          return null;
        }
        v = build;
        s = j['buildSig'];
      }
      if (v is! String || u is! String || h is! String || s is! String) return null;
      if (!RegExp(r'^\d+\.\d+\.\d+(?:\.\d+)?$').hasMatch(v) || !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(h)) return null;
      final uri = Uri.tryParse(u);
      if (uri == null || uri.scheme != 'https') return null;
      final sig = base64.decode(s);
      if (sig.length != 64) return null;
      return UpdateFeed(version: v, url: u, sha256: h.toLowerCase(), sig: sig);
    } catch (_) {
      return null;
    }
  }

  Map<String, String> toJson() => {'version': version, 'url': url, 'sha256': sha256, 'sig': base64.encode(sig)};
}

/// Compares dotted versions numerically, treating an omitted build number as zero.
int compareVersions(String a, String b) {
  final x = a.split('.').map(int.parse).toList(), y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 4; i++) {
    final c = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (c != 0) return c;
  }
  return 0;
}

String hexOf(List<int> b) => [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
