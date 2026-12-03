import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:closet_rail/cutout.dart';
import 'package:closet_rail/cutout_io.dart';
import 'package:closet_rail/garment.dart' show Face;
import 'package:closet_rail/studio.dart';
import 'package:flutter_test/flutter_test.dart';

const _w = 225, _h = 300, _k = 2;

/// A test photo (twice the mask's size), its piece, and what the clothes model would say. web/scripts/check-studio.mts draws the very same ones.
(Pix, Mask, Classes?) photo(String kind) {
  final long = kind.startsWith('long'), worn = kind.endsWith('worn');
  final m = Uint8List(_w * _h), cls = Uint8List(_w * _h), rgba = Uint8List(_w * _k * _h * _k * 4);
  final legs = kind.startsWith('legs');
  bool tee(int x, int y) => legs
      ? y >= 30 && y < 280 && x >= 70 && x < 155 && (y < 110 || x < 108 || x >= 117)
      : y >= 60 && y < 250 && ((x >= 62 && x < 162) || (x >= 30 && x < 194 && y < (long ? 230 : 110)));
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      m[y * _w + x] = tee(x, y) ? 1 : 0;
      if (tee(x, y)) {
        cls[y * _w + x] = 4;
      } else if ((x >= 92 && x < 132 && y >= 15 && y < 60) || ((x >= 34 && x < 58) || (x >= 166 && x < 190)) && y >= 110 && y < 240) {
        cls[y * _w + x] = 2;
      }
    }
  }
  for (var y = 0; y < _h * _k; y++) {
    for (var x = 0; x < _w * _k; x++) {
      var c = [205, 200, 190];
      if (tee(x >> 1, y >> 1)) {
        c = kind.contains('black') ? [12, 10, 14] : [40, 60, 110];
        if (kind.contains('print') && x >= 190 && x < 250 && y >= 190 && y < 240 && (x + y) % 23 < 14) c = [220, 40, 30];
        if (kind.contains('across') && y % 24 < 12) c = [235, 230, 225];
        if (kind.contains('down') && x % 24 < 12) c = [235, 230, 225];
        if (kind.contains('checks') && (x ~/ 14 + y ~/ 14).isEven) c = [180, 40, 50];
        final shade = (x * 7 + y * 3) % 9;
        c = [for (final v in c) v + shade];
      }
      rgba.setAll((y * _w * _k + x) * 4, [...c, 255]);
    }
  }
  return (Pix(_w * _k, _h * _k, rgba), m, worn ? cls : null);
}

/// A made-up template: a top's, or a bottom's (narrower, and a little taller).
Pix template(int w, int h) {
  final rgba = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final grey = 90 + ((x * 3 + y * 5) >> 4) % 60;
      rgba.setAll((y * w + x) * 4, [grey, grey, grey, (x >= 100 && x < w - 100) || y < 330 ? (y == 0 ? 128 : 255) : 0]);
    }
  }
  return Pix(w, h, rgba);
}

void main() {
  final cases = jsonDecode(File('test/studio_cases.json').readAsStringSync()) as Map<String, dynamic>;

  test('which template a top gets, as the website', () {
    for (final [type as String, name as String, kind as String, cut as String?, short as bool] in cases['cuts'] as List) {
      final (_, m, cls) = photo(kind);
      expect(studioCut(type, name, m, _w, _h, cls), cut, reason: '$type "$name" $kind');
      expect(shortSleeves(m, _w, _h, cls), short, reason: kind);
    }
  });

  test('which template a bottom gets, as the website', () {
    for (final [type as String, name as String, fit as String, cut as String?] in cases['legs'] as List) {
      expect(legsCut(type, name, fit), cut, reason: '$type "$name" $fit');
    }
  });

  test('the studio look is the website’s, pixel for pixel', () {
    final top = template(kStudioW, kStudioH), bottom = template(308, 772);
    for (final [kind as String, cut as String, view as String, hash as String] in cases['looks'] as List) {
      final (p, m, cls) = photo(kind);
      final s = studio(kind.startsWith('legs') ? bottom : top, cut, Face.values.byName(view), p, m, _w, _h, cls: cls, exposure: kind == 'down' ? 120 : 100);
      expect(s == null ? 'none' : maskHash(s.rgba), hash, reason: '$kind $cut $view');
    }
  });

  testWidgets('every template is in the app, and three pictures of a new tee are made from them', (tester) async {
    await tester.runAsync(() async {
      for (final cut in ['tee', 'polo', 'henley', 'henley-short', 'sweatshirt', 'hoodie', 'shirt', 'shirt-short']) {
        for (final f in Face.values) {
          final t = await templateOf(cut, f);
          expect((t.w, t.h), (kStudioW, kStudioH), reason: '$cut ${f.name}');
          expect(t.rgba[3], 0, reason: 'clear round the piece');
        }
      }
      for (final cut in [for (final [_, _, _, c as String?] in cases['legs'] as List) if (c != null) c]) {
        for (final f in Face.values) {
          final t = await templateOf(cut, f);
          expect((t.w, t.h), (308, 772), reason: '$cut ${f.name}');
        }
      }
      final (lp, lm, _) = photo('legs');
      final jeans = await studioPngs('Jeans', 'Navy jeans', (full: await imageFrom(lp), m: lm, w: _w, h: _h, cls: null));
      expect(jeans, hasLength(3));
      final (p, m, _) = photo('plain');
      final full = await imageFrom(p);
      final made = await studioPngs('T-shirt', 'Navy T-shirt', (full: full, m: m, w: _w, h: _h, cls: null));
      expect(made, hasLength(3));
      final front = await pixelsOf(await pictureOf(made!.first));
      expect((front.w, front.h), (kStudioW, kStudioH));
      final i = (400 * kStudioW + kStudioW ~/ 2) * 4;
      expect(front.rgba[i + 2], greaterThan(front.rgba[i] + 30), reason: 'it is navy');
      expect(await studioPngs('Jacket', '', (full: full, m: m, w: _w, h: _h, cls: null)), isNull, reason: 'no template: its photo hangs');
    });
  });
}
