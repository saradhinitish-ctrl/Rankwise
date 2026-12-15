import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rankwise/margin/link_preview.dart';

void main() {
  test('reads Open Graph tags and shrinks the picture; a page without them gives nothing', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final pic = img.encodePng(img.Image(width: 800, height: 400));
    server.listen((r) {
      if (r.uri.path == '/og.png') {
        r.response.headers.contentType = ContentType('image', 'png');
        r.response.add(pic);
      } else if (r.uri.path == '/page') {
        r.response.headers.contentType = ContentType.html;
        r.response.write('<html><head><meta property="og:title" content="Kirchhoff&#39;s laws">'
            '<meta name="description" content="Loops &amp; junctions"><meta property="og:image" content="/og.png">'
            '<title>ignored</title></head><body></body></html>');
      } else {
        r.response.headers.contentType = ContentType.html;
        r.response.write('<html><body>nothing</body></html>');
      }
      r.response.close();
    });
    final base = 'http://127.0.0.1:${server.port}';
    final p = await fetchPreview('$base/page');
    expect(p?.title, "Kirchhoff's laws");
    expect(p?.desc, 'Loops & junctions');
    expect(p?.site, '127.0.0.1');
    final thumb = img.decodeImage(p!.image!)!;
    expect(thumb.width, 240);
    expect(LinkPreview.fromJson(p.toJson())?.title, p.title);
    expect(await fetchPreview('$base/empty'), isNull);
    expect(await fetchPreview('http://127.0.0.1:1/x', timeout: const Duration(seconds: 1)), isNull);
    await server.close(force: true);
  });
}
