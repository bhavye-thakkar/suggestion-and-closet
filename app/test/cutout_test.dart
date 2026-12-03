import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:closet_rail/cutout.dart';
import 'package:closet_rail/cutout_io.dart' show bothOf, liftLook, readLook, tapLook;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';

const _w = 96, _h = 128;
const kinds = ['flat', 'wall', 'stripes', 'checks', 'worn', 'print', 'pinstripe', 'cut'];

/// The worn photo in other clothes, cut out with the clothes model: the shirt over trousers of nearly its colour, and a
/// checked shirt, which its colours alone give in patches.
const dressed = ['set', 'plaid'];

/// A test picture and the truth (the piece in it). web/scripts/check-cutout.mts draws the very same ones.
(Pix, Mask) picture(String kind) {
  var seed = [...kinds, ...dressed].indexOf(kind) + 1;
  int rand() => seed = (seed * 1103515245 + 12345) & 0x7fffffff;
  final rgba = Uint8List(_w * _h * 4), truth = Uint8List(_w * _h);
  bool tee(int x, int y) => (x >= 30 && x < 66 && y >= 36 && y < 116) || (x >= 14 && x < 82 && y >= 36 && y < 60);
  bool disc(int x, int y, int cx, int cy, int r) => (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r;
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      var (r, g, b, a, piece) = (0, 0, 0, 0, false);
      switch (kind) {
        case 'flat':
          (r, g, b, a) = (205, 185, 150, 10);
          if (tee(x, y)) (r, g, b, a, piece) = (30, 40, 80, 6, true);
        case 'wall':
          final v = 215 - 50 * y ~/ _h;
          (r, g, b, a) = (v, v, v + 3, 5);
          if (tee(x, y)) (r, g, b, a, piece) = (180, 30, 40, 8, true);
        case 'stripes':
          (r, g, b, a) = (128, 128, 130, 6);
          if (tee(x, y)) (r, g, b, a, piece) = (y ~/ 6).isEven ? (235, 235, 232, 5, true) : (30, 40, 80, 5, true);
        case 'checks':
          (r, g, b, a) = (70, 72, 68, 8);
          if (tee(x, y)) (r, g, b, a, piece) = (x ~/ 8 + y ~/ 8).isEven ? (190, 30, 40, 6, true) : (25, 25, 28, 6, true);
        case 'worn' || 'set' || 'plaid':
          (r, g, b, a) = (x ~/ 10).isEven ? (150, 100, 60, 8) : (120, 80, 45, 8);
          if (x < 24 && y >= 84) (r, g, b, a) = (220, 180, 40, 8);
          if (x >= 34 && x < 62 && y >= 88) (r, g, b, a) = kind == 'set' ? (20, 27, 55, 4) : (200, 180, 135, 6);
          if (disc(x, y, 48, 22, 12) || disc(x, y, 28, 90, 4) || disc(x, y, 68, 90, 4)) (r, g, b, a) = (225, 180, 150, 6);
          if ((x >= 32 && x < 64 && y >= 36 && y < 88) || ((x >= 24 && x < 32 || x >= 64 && x < 72) && y >= 38 && y < 84)) {
            (r, g, b, a, piece) = (35, 45, 85, 6, true);
            if (kind == 'plaid') (r, g, b) = const [(235, 233, 230), (135, 133, 135), (35, 33, 36)][(x ~/ 9) % 2 + (y ~/ 9) % 2];
          }
        case 'cut': // a piece copied out of a photo: the tee on a see-through background
          if (tee(x, y)) (r, g, b, a, piece) = (30, 40, 80, 6, true);
        case 'pinstripe':
          (r, g, b, a) = (215, 215, 212, 5);
          if (tee(x, y)) (r, g, b, a, piece) = x % 5 == 0 ? (62, 62, 66, 4, true) : (30, 30, 34, 4, true);
        case 'print':
          (r, g, b, a) = (240, 240, 240, 4);
          if (tee(x, y)) {
            (r, g, b) = const [(230, 200, 60), (20, 120, 120), (230, 120, 170), (100, 60, 140)][(x * 7 + y * 13) ~/ 9 % 4];
            (a, piece) = (5, true);
          }
      }
      final k = y * _w + x;
      for (final (i, v) in [r, g, b].indexed) {
        rgba[k * 4 + i] = (v + rand() % (2 * a + 1) - a).clamp(0, 255);
      }
      rgba[k * 4 + 3] = kind == 'cut' && !piece ? 0 : 255;
      truth[k] = piece ? 1 : 0;
    }
  }
  return (Pix(_w, _h, rgba), truth);
}

/// What the clothes model would say of the drawn worn photo: face, hands as skin, shirt and trousers as clothes.
Classes wornClasses() {
  final c = Uint8List(_w * _h);
  bool disc(int x, int y, int cx, int cy, int r) => (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r;
  for (var y = 0; y < _h; y++) {
    for (var x = 0; x < _w; x++) {
      var v = 0;
      if (x >= 34 && x < 62 && y >= 88) v = kClothes;
      if (disc(x, y, 48, 22, 12)) v = 3;
      if (disc(x, y, 28, 90, 4) || disc(x, y, 68, 90, 4)) v = 2;
      if ((x >= 32 && x < 64 && y >= 36 && y < 88) || ((x >= 24 && x < 32 || x >= 64 && x < 72) && y >= 38 && y < 84)) v = kClothes;
      c[y * _w + x] = v;
    }
  }
  return c;
}

/// The worn photo's shirt and trousers as one object, as the object model sees a figure with no person.
Mask wornFigure(Mask shirt) => Uint8List.fromList([
      for (var k = 0; k < _w * _h; k++) shirt[k] | (k % _w >= 34 && k % _w < 62 && k ~/ _w >= 88 ? 1 : 0),
    ]);

double iou(Mask a, Mask b) {
  var both = 0, either = 0;
  for (var k = 0; k < a.length; k++) {
    both += a[k] & b[k];
    either += a[k] | b[k];
  }
  return both / either;
}

void main() {
  test('the cut-out finds the piece, and reads its colour and pattern', () {
    final expected = {
      'flat': ('Navy', 'Solid'),
      'wall': ('Red', 'Solid'),
      'stripes': (null, 'Striped'),
      'checks': ('Red', 'Checked'),
      'worn': ('Navy', 'Solid'),
      'print': (null, 'Printed'),
      'pinstripe': ('Black', 'Striped'),
      'cut': ('Navy', 'Solid'),
    };
    for (final kind in kinds) {
      final (pix, truth) = picture(kind);
      final auto = autoMask(pix);
      expect(auto.found, isTrue, reason: kind);
      expect(iou(auto.mask, truth), greaterThan(0.85), reason: '$kind: ${iou(auto.mask, truth)}');
      final read = readPiece(pix, truth);
      final (colour, pattern) = expected[kind]!;
      if (colour != null) expect(read.colour, colour, reason: kind);
      expect(read.pattern, pattern, reason: kind);
    }
    final (worn, shirt) = picture('worn');
    expect(iou(tapMask(worn, 48, 60), shirt), greaterThan(0.85), reason: 'a tap on the shirt keeps only the shirt');
    // a tap on a button (a speck of another colour, a tenth of the tap's disc) keeps the shirt round it, not
    // nothing: the flat photo four times as big, the size the app's masks are
    final (flat, tee) = picture('flat');
    const s = 4;
    final big = Uint8List(_w * s * _h * s * 4), bigTee = Uint8List(_w * s * _h * s);
    for (var y = 0; y < _h * s; y++) {
      for (var x = 0; x < _w * s; x++) {
        final from = y ~/ s * _w + x ~/ s, to = y * _w * s + x;
        big.setRange(to * 4, to * 4 + 4, flat.rgba, from * 4);
        bigTee[to] = tee[from];
        if ((x - 192).abs() <= 3 && (y - 240).abs() <= 3) big.setRange(to * 4, to * 4 + 3, [240, 240, 235]);
      }
    }
    expect(iou(tapMask(Pix(_w * s, _h * s, big), 192, 240), bigTee), greaterThan(0.85), reason: 'a tap on a button');
    // with the model, a pocket of the room inside the clothes (the gap between an arm and the body, too wide
    // for the closing, small enough to count as a small hole) stays out: only clothes are filled in
    final (wornPix, _) = picture('worn');
    final wornCls = wornClasses(), roomy = Uint8List(_w * s * _h * s * 4), roomyCls = Uint8List(_w * s * _h * s);
    for (var y = 0; y < _h * s; y++) {
      for (var x = 0; x < _w * s; x++) {
        final from = y ~/ s * _w + x ~/ s, to = y * _w * s + x;
        roomy.setRange(to * 4, to * 4 + 4, wornPix.rgba, from * 4);
        roomyCls[to] = wornCls[from];
        if (x >= 176 && x < 194 && y >= 220 && y < 238) {
          roomy.setRange(to * 4, to * 4 + 3, [150, 100, 60]);
          roomyCls[to] = 0;
        }
      }
    }
    expect(autoMask(Pix(_w * s, _h * s, roomy), roomyCls).mask[229 * _w * s + 185], 0, reason: 'the room between arm and body');
    // with the clothes model: the shirt by itself, and a tap on the trousers gives the trousers
    final cls = wornClasses(), trousers = Uint8List(_w * _h);
    for (var y = 88; y < _h; y++) {
      for (var x = 34; x < 62; x++) {
        trousers[y * _w + x] = 1;
      }
    }
    expect(hasPerson(cls), isTrue);
    expect(iou(autoMask(worn, cls).mask, shirt), greaterThan(0.9), reason: 'the shirt, not the trousers or the face');
    expect(iou(tapMask(worn, 48, 110, cls), trousers), greaterThan(0.85), reason: 'a tap on the trousers');
    // only a scrap of the trousers is clothes to the model: the tap goes by their colour instead
    final scrap = wornClasses();
    for (var y = 88; y < _h; y++) {
      for (var x = 34; x < 62; x++) {
        scrap[y * _w + x] = y >= 108 && y < 112 && x >= 46 && x < 50 ? kClothes : 0;
      }
    }
    expect(iou(tapMask(worn, 48, 110, scrap), trousers), greaterThan(0.85), reason: 'a scrap of clothes');
    expect(hasPerson(Uint8List(_w * _h)), isFalse, reason: 'no person: the colours decide');
    // no person, and the object model's mask: one garment comes whole; a figure in a shirt and trousers gives
    // the shirt for a top (aim 30) and the trousers for bottoms (aim 65); an "object" reaching all four sides
    // (the bed itself) is ignored
    expect(iou(autoMask(flat, null, tee).mask, tee), greaterThan(0.95), reason: 'one garment, whole');
    final figure = Uint8List.fromList([for (var k = 0; k < _w * _h; k++) shirt[k] | trousers[k]]);
    expect(iou(autoMask(worn, null, figure, 30).mask, shirt), greaterThan(0.85), reason: 'the top of a figure');
    expect(iou(autoMask(worn, null, figure, 65).mask, trousers), greaterThan(0.85), reason: 'the bottoms of a figure');
    expect(iou(tapMask(worn, 48, 110, null, figure), trousers), greaterThan(0.85), reason: 'a tap on the figure');
    final bed = Uint8List(_w * _h)..fillRange(0, _w * _h, 1);
    expect(maskHash(autoMask(flat, null, bed).mask), maskHash(autoMask(flat).mask), reason: 'the bed is no object');
  });

  test('a shirt over trousers of nearly its colour ends at its hem, and a checked shirt comes whole', () {
    final cls = wornClasses(), trousers = Uint8List.fromList([for (var k = 0; k < _w * _h; k++) k % _w >= 34 && k % _w < 62 && k ~/ _w >= 88 ? 1 : 0]);
    final (set, shirt) = picture('set');
    expect(iou(autoMask(set, cls, null, 30).mask, shirt), greaterThan(0.9), reason: 'the top, without the trousers');
    expect(iou(tapMask(set, 48, 60, cls), shirt), greaterThan(0.9), reason: 'a tap on the shirt');
    expect(iou(tapMask(set, 48, 110, cls), trousers), greaterThan(0.85), reason: 'a tap on the trousers');
    final (plaid, checked) = picture('plaid');
    expect(iou(autoMask(plaid, cls, null, 30).mask, checked), greaterThan(0.9), reason: 'all the checks');
    // one garment with a band across it is one garment: below the band the first colour is back
    final (worn, _) = picture('set');
    final banded = Uint8List.fromList(worn.rgba);
    for (var y = 88; y < _h; y++) {
      for (var x = 34; x < 62; x++) {
        banded.setRange((y * _w + x) * 4, (y * _w + x) * 4 + 3, y < 94 ? [20, 27, 55] : [35, 45, 85]);
      }
    }
    final both = Uint8List.fromList([for (var k = 0; k < _w * _h; k++) shirt[k] | trousers[k]]);
    expect(iou(autoMask(Pix(_w, _h, banded), cls, null, 30).mask, both), greaterThan(0.9), reason: 'a band is no hem');
  });

  test('an object whose middle gives nothing by its colours is kept whole', () {
    // specks of every colour: no region of them survives the tidying (this threw before 3 Dec 2026)
    final (pix, _) = picture('flat');
    final rgba = Uint8List.fromList(pix.rgba), object = Uint8List(_w * _h);
    for (var y = 36; y < 116; y++) {
      for (var x = 30; x < 66; x++) {
        final k = y * _w + x;
        object[k] = 1;
        rgba.setRange(k * 4, k * 4 + 3, const [[250, 20, 20], [20, 250, 20], [20, 20, 250], [250, 250, 20], [20, 250, 250], [250, 20, 250], [10, 10, 10]][(x * 3 + y * 5) % 7]);
      }
    }
    expect(iou(autoMask(Pix(_w, _h, rgba), null, object, 30).mask, object), greaterThan(0.9));
  });

  test('the two object models as one', () {
    final a = Uint8List.fromList([1, 1, 1, 1, 0, 0]), b = Uint8List.fromList([1, 1, 1, 0, 0, 0]);
    expect(bothOf(a, b), [1, 1, 1, 0, 0, 0], reason: 'they agree: the overlap trims the stray edge');
    expect(bothOf(a, Uint8List.fromList([0, 0, 0, 0, 1, 1])), a, reason: 'they disagree: MagicTouch, as the website');
    expect(bothOf(null, b), b);
    expect(bothOf(a, null), a);
  });

  test('a tap and a read worked out in a background isolate give what they give here', () async {
    final (worn, shirt) = picture('worn');
    final cls = wornClasses();
    final (mask, read) = await tapLook(worn, 48, 110, cls);
    expect(maskHash(mask), maskHash(tapMask(worn, 48, 110, cls)), reason: 'the tap on the trousers, with the model');
    expect(read, readPiece(worn, mask));
    expect(await readLook(worn, shirt), readPiece(worn, shirt));
    expect(await readLook(worn, Uint8List(_w * _h)), isNull, reason: 'an empty mask keeps the colour and pattern as they are');
  });

  test('touch and hold lifts only what a model sees there, by the tap’s own path (ADR-31)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final (worn, shirt) = picture('worn');
    final cls = wornClasses(), none = Uint8List(_w * _h), everything = Uint8List(_w * _h)..fillRange(0, _w * _h, 1);
    expect(liftable(worn, 48, 60, cls), isTrue, reason: 'on the shirt, a person in the photo');
    expect(liftable(worn, 48, 22, cls), isFalse, reason: 'on the face');
    expect(liftable(worn, 5, 5, cls), isFalse, reason: 'on the wall');
    expect(liftable(worn, 48, 60), isFalse, reason: 'no model: the colours alone don’t say there is a thing');
    expect(liftable(worn, 48, 60, null, shirt), isTrue, reason: 'the object model’s thing');
    expect(liftable(worn, 5, 5, null, shirt), isFalse, reason: 'beside it');
    expect(liftable(worn, 48, 60, null, everything), isFalse, reason: 'the photo itself is no thing');
    final (cut, tee) = picture('cut');
    expect((liftable(cut, 48, 60), liftable(cut, 2, 2)), (true, false), reason: 'a pasted cut-out: its own shape');

    // the object models answer when they are pointed at the finger: the trousers there, else the whole photo
    final trousers = Uint8List.fromList([for (var k = 0; k < _w * _h; k++) k % _w >= 34 && k % _w < 62 && k ~/ _w >= 88 ? 1 : 0]);
    final asked = <(String, int, int)>[];
    const vision = MethodChannel('closet/vision');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(vision, (c) async {
      final at = c.arguments as Map, x = ((at['x'] as double) * _w).floor(), y = ((at['y'] as double) * _h).floor();
      asked.add((c.method, x, y));
      return c.method == 'subjectKit' ? null : (trousers[y * _w + x] == 1 ? trousers : everything);
    });
    addTearDown(() => messenger.setMockMethodCallHandler(vision, null));

    final (mask, read) = (await liftLook(worn, 48, 110, cls))!;
    expect(maskHash(mask), maskHash(tapMask(worn, 48, 110, cls)), reason: 'what a tap there keeps');
    expect(read, readPiece(worn, mask));
    expect(asked, isEmpty, reason: 'the clothes model had seen them: nothing more to ask');
    expect(await liftLook(worn, 48, 22, cls), isNull, reason: 'the face');
    expect(asked, isEmpty, reason: 'skin is never lifted as an object');

    final (there, _) = (await liftLook(worn, 48, 110, none, shirt))!;
    expect(iou(there, trousers), greaterThan(0.85), reason: 'not the object at the photo’s middle, the one under the finger');
    expect(asked, [('subject', 48, 110), ('subjectKit', 48, 110)], reason: 'both object models, at the finger');
    expect(await liftLook(worn, 5, 5, none, shirt), isNull, reason: 'the wall: the models give the whole photo, which is no thing');
    messenger.setMockMethodCallHandler(vision, null);
    expect(await liftLook(worn, 48, 60), isNull, reason: 'no models here: nothing is guessed');
    final (whole, _) = (await liftLook(cut, 48, 60))!;
    expect(maskHash(whole), maskHash(tee), reason: 'a pasted cut-out stays as it is');
  });

  test('colour names', () {
    expect(colourName(30, 40, 80), 'Navy');
    expect(colourName(45, 90, 180), 'Blue');
    expect(colourName(160, 190, 225), 'Light blue');
    expect(colourName(20, 20, 22), 'Black');
    expect(colourName(245, 245, 245), 'White');
    expect(colourName(238, 228, 205), 'Cream');
    expect(colourName(200, 180, 135), 'Beige');
    expect(colourName(190, 130, 40), 'Mustard');
    expect(colourName(230, 120, 30), 'Orange');
    expect(colourName(110, 75, 45), 'Brown');
    expect(colourName(190, 30, 40), 'Red');
    expect(colourName(110, 25, 35), 'Maroon');
    expect(colourName(110, 110, 50), 'Olive');
    expect(colourName(46, 139, 70), 'Green');
    expect(colourName(190, 170, 215), 'Lilac');
    for (final name in kColours.keys) {
      if (name == 'Multicolour') continue;
      final c = kColours[name]!;
      expect(colourName(c >> 16 & 255, c >> 8 & 255, c & 255), name, reason: 'its own swatch');
    }
  });

  test('brush, box and a tap anywhere', () {
    final m = Uint8List(10 * 8);
    brush(m, 10, 8, 4, 3, 2, true);
    expect(maskArea(m), 13);
    expect(maskBox(m, 10, 8), (2, 1, 7, 6));
    brush(m, 10, 8, 4, 3, 1, false);
    expect(maskArea(m), 8);
    expect(maskBox(Uint8List(4), 2, 2), isNull);
    final (pix, _) = picture('flat');
    expect(maskArea(tapMask(pix, 0, 0)), greaterThan(0), reason: 'a tap on the floor keeps the floor, not nothing');
  });

  // The website runs the same file (web/scripts/check-cutout.mts), so the two can't drift apart.
  test('masks match the shared cases (UPDATE_CASES=1 rewrites them)', () {
    final file = File('test/cutout_cases.json');
    final update = Platform.environment['UPDATE_CASES'] == '1';
    final out = <String, Object?>{};
    for (final kind in kinds) {
      final (pix, truth) = picture(kind);
      final auto = autoMask(pix), read = readPiece(pix, auto.mask), box = maskBox(auto.mask, pix.w, pix.h);
      out[kind] = {
        'found': auto.found,
        'area': maskArea(auto.mask),
        'box': box == null ? null : [box.$1, box.$2, box.$3, box.$4],
        'hash': maskHash(auto.mask),
        'tap': maskHash(tapMask(pix, 48, 60)),
        'colour': read.colour,
        'pattern': read.pattern,
        'truth': readPiece(pix, truth).colour,
        if (kind == 'worn') 'model': maskHash(autoMask(pix, wornClasses()).mask),
        if (kind == 'worn') 'modelTap': maskHash(tapMask(pix, 48, 110, wornClasses())),
        'object': maskHash(autoMask(pix, null, truth, 30).mask),
        if (kind == 'worn') 'figureTop': maskHash(autoMask(pix, null, wornFigure(truth), 30).mask),
        if (kind == 'worn') 'figureBottom': maskHash(autoMask(pix, null, wornFigure(truth), 65).mask),
      };
    }
    for (final kind in dressed) {
      final (pix, _) = picture(kind);
      final cls = wornClasses();
      out[kind] = {
        'top': maskHash(autoMask(pix, cls, null, 30).mask),
        'bottom': maskHash(autoMask(pix, cls, null, 80).mask),
        'tap': maskHash(tapMask(pix, 48, 60, cls)),
        'modelTap': maskHash(tapMask(pix, 48, 110, cls)),
      };
    }
    if (update) {
      file.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(out)}\n');
    } else {
      expect(out, jsonDecode(file.readAsStringSync()));
    }
  });
}
