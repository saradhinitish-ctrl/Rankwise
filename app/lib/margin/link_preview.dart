import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Link previews (11.17), made by the sender's device only: the receiver never fetches the link, so their address is
/// never exposed. Title, site, description and a small picture travel inside the encrypted line.
class LinkPreview {
  const LinkPreview({required this.url, this.title, this.site, this.desc, this.image});
  final String url;
  final String? title, site, desc;

  /// A small JPEG (at most 240 px on the long edge).
  final Uint8List? image;

  bool get useful => (title ?? '').isNotEmpty || (desc ?? '').isNotEmpty;

  Map<String, Object?> toJson() => {
        'u': url,
        if (title != null) 't': title,
        if (site != null) 's': site,
        if (desc != null) 'd': desc,
        if (image != null) 'i': base64.encode(image!),
      };

  static LinkPreview? fromJson(Object? v) {
    if (v is! Map) return null;
    final u = v['u'];
    if (u is! String) return null;
    final i = v['i'];
    return LinkPreview(url: u, title: v['t'] as String?, site: v['s'] as String?, desc: v['d'] as String?,
        image: i is String ? base64.decode(i) : null);
  }
}

final _link = RegExp(r'''(https?://[^\s<>"']+|www\.[^\s<>"']+\.[^\s<>"']+)''', caseSensitive: false);

/// The first web link in [text], with https:// added to a bare www. address.
String? firstLink(String text) {
  final m = _link.firstMatch(text);
  if (m == null) return null;
  var u = m.group(0)!.replaceFirst(RegExp(r'[.,;:!?)\]]+$'), '');
  if (!u.toLowerCase().startsWith('http')) u = 'https://$u';
  final uri = Uri.tryParse(u);
  if (uri == null || uri.host.isEmpty || !uri.host.contains('.')) return null;
  return u;
}

/// Reads a page's Open Graph / title tags. Gives up quietly after [timeout] or beyond 768 KB; never throws.
Future<LinkPreview?> fetchPreview(String url, {Duration timeout = const Duration(seconds: 5), HttpClient? client}) async {
  final c = client ?? HttpClient();
  c.connectionTimeout = timeout;
  c.userAgent = 'Mozilla/5.0 (compatible; LinkPreview)';
  try {
    final html = await _get(c, Uri.parse(url), 768 * 1024, timeout, wantHtml: true);
    if (html == null) return null;
    final page = utf8.decode(html, allowMalformed: true);
    String? meta(String key) {
      final a = RegExp('<meta[^>]+(?:property|name)=["\']$key["\'][^>]*>', caseSensitive: false).firstMatch(page)?.group(0);
      if (a == null) return null;
      final v = RegExp(r'''content=["']([^"']*)["']''', caseSensitive: false).firstMatch(a)?.group(1);
      return v == null || v.trim().isEmpty ? null : _unescape(v.trim());
    }

    final title = meta('og:title') ?? meta('twitter:title') ??
        RegExp(r'<title[^>]*>([^<]{1,300})</title>', caseSensitive: false).firstMatch(page)?.group(1)?.trim().let(_unescape);
    final desc = meta('og:description') ?? meta('description') ?? meta('twitter:description');
    final site = meta('og:site_name') ?? Uri.parse(url).host.replaceFirst(RegExp(r'^www\.'), '');
    Uint8List? image;
    final imgUrl = meta('og:image') ?? meta('twitter:image');
    if (imgUrl != null) {
      final abs = Uri.parse(url).resolve(imgUrl);
      final raw = await _get(c, abs, 2 * 1024 * 1024, timeout);
      if (raw != null) image = _thumb(raw);
    }
    final p = LinkPreview(url: url, title: _clip(title, 160), site: _clip(site, 60), desc: _clip(desc, 240), image: image);
    return p.useful ? p : null;
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close(force: true);
  }
}

Future<Uint8List?> _get(HttpClient c, Uri uri, int cap, Duration timeout, {bool wantHtml = false}) async {
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  final req = await c.getUrl(uri).timeout(timeout);
  req.followRedirects = true;
  req.maxRedirects = 4;
  final res = await req.close().timeout(timeout);
  if (res.statusCode != 200) {
    await res.drain<void>().catchError((_) {});
    return null;
  }
  if (wantHtml && !(res.headers.contentType?.mimeType.contains('html') ?? true)) {
    await res.drain<void>().catchError((_) {});
    return null;
  }
  final out = BytesBuilder(copy: false);
  await for (final chunk in res.timeout(timeout)) {
    out.add(chunk);
    if (out.length > cap) break;
  }
  return out.takeBytes();
}

Uint8List? _thumb(Uint8List raw) {
  try {
    final d = img.decodeImage(raw);
    if (d == null) return null;
    final small = d.width >= d.height ? img.copyResize(d, width: d.width > 240 ? 240 : d.width) : img.copyResize(d, height: d.height > 240 ? 240 : d.height);
    return img.encodeJpg(small, quality: 70);
  } catch (_) {
    return null;
  }
}

String? _clip(String? s, int n) => s == null ? null : (s.length <= n ? s : '${s.substring(0, n - 1)}…');

String _unescape(String s) => s
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ');

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
