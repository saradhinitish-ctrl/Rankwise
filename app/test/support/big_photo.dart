import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// A noisy photo of about [mb] MB (noise does not compress), carrying a camera-style EXIF block: a make string
/// with [canary], a GPS block with a position and [canary], and an embedded 160 px thumbnail in IFD1, as phone and
/// camera JPEGs have.
Uint8List bigPhoto({double mb = 12, int seed = 1, String canary = 'ZQX-CANARY-7731'}) {
  var w = 3000, h = 2000;
  final r = Random(seed);
  late Uint8List body;
  late img.Image im;
  for (var tries = 0; tries < 4; tries++) {
    im = img.Image(width: w, height: h);
    for (final p in im) {
      p
        ..r = (p.x * 255 ~/ w + r.nextInt(120)) & 255
        ..g = (p.y * 255 ~/ h + r.nextInt(120)) & 255
        ..b = r.nextInt(256);
    }
    body = img.encodeJpg(im, quality: 97);
    final got = body.length / 1024 / 1024;
    if ((got - mb).abs() < mb * 0.15) break;
    final f = sqrt(mb / got);
    w = (w * f).round();
    h = (h * f).round();
  }
  final thumb = img.encodeJpg(img.copyResize(im, width: 160), quality: 70);
  return withExif(body, canary: canary, thumb: thumb);
}

/// Inserts an APP1 Exif segment right after SOI.
Uint8List withExif(Uint8List jpeg, {required String canary, Uint8List? thumb}) {
  final make = ascii.encode('$canary camera\u0000');
  final area = ascii.encode('ASCII\u0000\u0000\u0000$canary home');
  final t = BytesBuilder();
  final d = ByteData(8 + 2 + 2 * 12 + 4 + 2 + 2 * 12 + 4 + 2 + 2 * 12 + 4);
  // Layout: header 8 | IFD0 (2 entries) | GPS IFD (2 entries) | IFD1 (2 entries) | make | area | thumb
  const ifd0 = 8, gps = ifd0 + 2 + 24 + 4, ifd1 = gps + 2 + 24 + 4, data = ifd1 + 2 + 24 + 4;
  final makeOff = data, areaOff = data + make.length, thumbOff = areaOff + area.length;
  d
    ..setUint16(0, 0x4D4D)
    ..setUint16(2, 0x2A)
    ..setUint32(4, ifd0);
  void entry(int at, int tag, int type, int count, int value) {
    d
      ..setUint16(at, tag)
      ..setUint16(at + 2, type)
      ..setUint32(at + 4, count)
      ..setUint32(at + 8, value);
  }

  d.setUint16(ifd0, 2);
  entry(ifd0 + 2, 0x010F, 2, make.length, makeOff);
  entry(ifd0 + 14, 0x8825, 4, 1, gps);
  d.setUint32(ifd0 + 26, thumb == null ? 0 : ifd1);
  d.setUint16(gps, 2);
  entry(gps + 2, 0x0001, 2, 2, 0x4E000000); // latitude ref "N"
  entry(gps + 14, 0x001C, 7, area.length, areaOff); // GPSAreaInformation with the canary
  d.setUint32(gps + 26, 0);
  d.setUint16(ifd1, 2);
  entry(ifd1 + 2, 0x0201, 4, 1, thumbOff);
  entry(ifd1 + 14, 0x0202, 4, 1, thumb?.length ?? 0);
  d.setUint32(ifd1 + 26, 0);
  t
    ..add(d.buffer.asUint8List())
    ..add(make)
    ..add(area);
  if (thumb != null) t.add(thumb);
  final tiff = t.toBytes();
  final seg = BytesBuilder()
    ..add([0xFF, 0xE1])
    ..add([(tiff.length + 8) >> 8, (tiff.length + 8) & 255])
    ..add(ascii.encode('Exif\u0000\u0000'))
    ..add(tiff);
  return Uint8List.fromList([...jpeg.sublist(0, 2), ...seg.toBytes(), ...jpeg.sublist(2)]);
}
