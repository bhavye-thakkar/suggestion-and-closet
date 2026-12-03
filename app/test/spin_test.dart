// The 360° body (web/scripts/check-spin.mts checks the same), and its button: on a piece's page only.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/piece_detail.dart';
import 'package:closet_rail/spin.dart';
import 'package:closet_rail/spin_view.dart';
import 'package:closet_rail/stylist.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'layout_test.dart' show liftFirst;

const _w = 60, _h = 100;
const _red = [200, 30, 30], _green = [30, 200, 30], _blue = [30, 30, 200], _yellow = [200, 200, 30], _pink = [200, 30, 200];

/// A block from x0 to x1 and y 10 to 90; its left half one colour, its right half another.
Pixels block(int x0, int x1, List<int> left, [List<int>? right]) {
  final data = Uint8List(_w * _h * 4);
  for (var y = 10; y < 90; y++) {
    for (var x = x0; x < x1; x++) {
      data.setAll((y * _w + x) * 4, [...(x < _w / 2 ? left : right ?? left), 255]);
    }
  }
  return Pixels(_w, _h, data);
}

final _out = Uint32List(_w * _h);

/// Row 50 at an angle: where it starts and ends, and what a pixel of it is nearest to.
({int from, int to, int Function(int) colour}) at(Spin s, double deg) {
  drawSpin(s, deg, _out);
  final row = Uint32List.fromList(_out.sublist(50 * _w, 51 * _w)), solid = [for (final c in row) c >>> 24 == 255];
  int colour(int x) {
    final c = row[x], rgb = [c & 255, (c >> 8) & 255, (c >> 16) & 255];
    var best = -1, least = double.infinity;
    for (final (i, k) in [_red, _green, _blue, _yellow, _pink].indexed) {
      final d = math.sqrt([for (var n = 0; n < 3; n++) math.pow(k[n] - rgb[n], 2)].reduce((a, b) => a + b));
      if (d < least) (best, least) = (i, d);
    }
    return best;
  }

  return (from: solid.indexOf(true), to: solid.lastIndexOf(true) + 1, colour: colour);
}

void main() {
  test('from the front, behind and the sides it is each picture, and in between it is solid', () {
    // 40 wide, 16 deep: red and green in front, blue behind, yellow on both sides
    final s = buildSpin(SpinSource(front: block(10, 50, _red, _green), back: block(10, 50, _blue), right: block(22, 38, _yellow)), _h);
    var v = at(s, 0);
    expect(v.from, closeTo(10, 2));
    expect(v.to, closeTo(50, 2));
    expect([v.colour(20), v.colour(40)], [0, 1]);
    v = at(s, 180);
    expect(v.colour(30), 2);
    expect(v.to - v.from, closeTo(40, 2));
    for (final deg in [90.0, 270.0]) {
      v = at(s, deg);
      expect(v.to - v.from, closeTo(16, 2), reason: 'as deep as its side picture at $deg');
      expect(v.colour(30), 3, reason: '$deg');
    }
    v = at(s, 40);
    expect([v.colour(v.from + 2), v.colour(v.to - 8)], [3, 1], reason: 'turned to the right, its left side comes into view');
    expect(v.to - v.from, inExclusiveRange(16, 40));
    expect(at(s, 400).from, at(s, 40).from, reason: 'a full turn later it is the same');
  });

  test('a shoe has two ends, a photo turns like a card, an empty picture is no crash', () {
    final shoe = buildSpin(SpinSource(front: block(10, 50, _red), right: block(22, 38, _yellow), left: block(20, 40, _pink), round: 3.2), _h);
    expect(at(shoe, 270).colour(30), 3, reason: 'its toe');
    expect(at(shoe, 90).colour(30), 4, reason: 'its heel');
    final photo = buildSpin(SpinSource(front: block(10, 50, _red), depth: 0.022, round: 8), _h);
    final v = at(photo, 90);
    expect(v.to - v.from, lessThanOrEqualTo(5));
    expect(at(photo, 180).colour(30), 0, reason: 'with the photo on its back too');
    expect(buildSpin(SpinSource(front: Pixels(_w, _h, Uint8List(_w * _h * 4))), _h).x, isEmpty);
  });

  testWidgets('the 360° is drawn on a worker: its pictures until the first frame, then drawSpin\'s own frames', (tester) async {
    final body = buildSpin(SpinSource(front: block(10, 50, _red, _green), back: block(10, 50, _blue), right: block(22, 38, _yellow)), _h);
    final angle = AnimationController.unbounded(vsync: const TestVSync());
    const picture = ColoredBox(color: Color(0xFF00FF00));
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: SizedBox(width: _w.toDouble(), height: _h.toDouble(), child: SpinView(body: body, angle: angle, placeholder: picture))),
    ));
    expect(find.byWidget(picture), findsOneWidget, reason: 'never an empty frame while the first one is drawn');

    ui.Image? shown() => tester.widgetList<RawImage>(find.byType(RawImage)).firstOrNull?.image;
    // the worker and the decoding run outside the fake clock
    Future<ui.Image> next(ui.Image? old) async {
      for (var i = 0; i < 300; i++) {
        final now = shown();
        if (now != null && !identical(now, old)) return now;
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await tester.pump();
      }
      fail('no frame came from the worker');
    }

    Future<void> isDrawSpin(ui.Image image, double deg) async {
      final data = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.rawStraightRgba)))!;
      final got = data.buffer.asUint32List(data.offsetInBytes, data.lengthInBytes ~/ 4), want = Uint32List(_w * _h);
      drawSpin(body, deg, want);
      var solid = 0, wrong = 0;
      for (var i = 0; i < want.length; i++) {
        if (want[i] >>> 24 != 255) continue; // the feathered rim is premultiplied in one, straight in the other
        solid++;
        if (got[i] != want[i]) wrong++;
      }
      expect(solid, greaterThan(500), reason: 'at $deg');
      expect(wrong, 0, reason: 'at $deg');
    }

    final front = await next(null);
    expect(find.byWidget(picture), findsNothing);
    await isDrawSpin(front, 0);
    angle.value = 90;
    await isDrawSpin(await next(front), 90);
    await tester.pumpWidget(const SizedBox()); // disposes the view (its worker is killed then; not asserted here)
    angle.dispose();
  });

  testWidgets('an own cut-out: its front alone is the thin board it always was; with its side it is as deep, its hanger turned with it', (tester) async {
    final dir = Directory.systemTemp.createTempSync('ambara-spin');
    addTearDown(() {
      forgetBodies();
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    });
    Future<String> cut(String name, int width) async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(Rect.fromLTWH(150 - width / 2, 0, width.toDouble(), 400), Paint()..color = const Color(0xFF1E2850));
      final png = await (await rec.endRecording().toImage(300, 400)).toByteData(format: ui.ImageByteFormat.png);
      return (File('${dir.path}/$name.png')..writeAsBytesSync(png!.buffer.asUint8List())).path;
    }

    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    /// How wide the body is at its middle row, seen from [deg].
    Future<int> wide(RailGarment g, double deg) async {
      final body = (await spinBody(context, g))!, out = Uint32List(body.w * body.h);
      drawSpin(body, deg, out);
      return out.sublist(body.h ~/ 2 * body.w, (body.h ~/ 2 + 1) * body.w).where((c) => c >>> 24 == 255).length;
    }

    await tester.runAsync(() async {
      final front = await cut('front', 300), back = await cut('back', 300), side = await cut('side', 100);
      RailGarment own(String image, {String? back, String? side}) =>
          RailGarment(id: image, name: 'Mine', image: image, backImage: back, sideImage: side, cutout: true, type: 'Shirt');
      final alone = own(front), solid = own(await cut('front2', 299), back: back, side: side);
      expect(await wide(alone, 90), lessThan(await wide(alone, 0) / 12), reason: 'the front only: as before');
      expect(await wide(solid, 90) / await wide(solid, 0), closeTo(1 / 3, 0.08), reason: 'as deep as its side photo shows it');
      expect(await wide(solid, 180), closeTo(await wide(solid, 0), 6));
    });

    // the hangers themselves: from behind the front's mirror image, from the side edge on
    for (final (name, of) in <(String, CustomPainter Function(Face))>[('wooden', ShoulderHanger.new), ('clips', HookPainter.new)]) {
      Future<List<bool>> inked(Face face) async {
        final rec = ui.PictureRecorder();
        of(face).paint(Canvas(rec), const Size(200, 310));
        final data = (await (await rec.endRecording().toImage(200, 310)).toByteData())!.buffer.asUint8List();
        return [for (var k = 3; k < data.length; k += 4) data[k] > 200];
      }

      int width(List<bool> ink) {
        final xs = [for (final (k, on) in ink.indexed) if (on) k % 200]..sort();
        return xs.last - xs.first;
      }

      final [front, back, side] = (await tester.runAsync(() => Future.wait([for (final f in Face.values) inked(f)])))!;
      expect(width(front), greaterThan(45), reason: name); // the wooden one stands inside the collar
      expect(width(side), lessThan(24), reason: '$name, edge on');
      expect(back, isNot(front), reason: name);
      final off = [for (var y = 0; y < 310; y++) for (var x = 0; x < 200; x++) if (back[y * 200 + x] != front[y * 200 + 199 - x]) 1].length;
      expect(off, lessThan(120), reason: '$name: the mirror image, but for the edges');
    }
  });

  testWidgets('every built-in piece has the pictures for its 360', (tester) async {
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox)), closet = startingCloset();
    for (final slot in kSlots) {
      // the first and the last of each kind: building all 28 takes a while
      for (final g in [closet[slot]!.first, closet[slot]!.last]) {
        final body = await tester.runAsync(() => spinBody(context, g));
        expect(body, isNotNull, reason: g.name);
        expect(body!.x.length, greaterThan(50000), reason: g.name);
        expect(standsAlone(g), slot == kShoes || slot == kWatch, reason: g.name);
      }
    }
  });

  for (final dp in const [Size(360, 800), Size(1280, 800)]) {
    testWidgets('it opens on Wardrobe, with no 360° on the rail; a lifted piece’s page has it, at $dp', (tester) async {
      tester.view.physicalSize = dp * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ClosetApp(day: DayModel(stored: false)));
      await tester.pump(const Duration(seconds: 1));
      expect(find.bySemanticsLabel(RegExp('^Type: ')), findsOneWidget, reason: 'Wardrobe first, always');
      // the owner, 1 Dec 2026: the round 360° pill goes from the Wardrobe's rail (ADR-18)
      expect(find.byType(SpinButton), findsNothing);
      expect(find.bySemanticsLabel(RegExp('360')), findsNothing);
      expect(find.byIcon(Icons.threesixty_rounded), findsNothing);
      await liftFirst(tester);
      final spin = find.bySemanticsLabel('See it all round, 360°');
      expect(spin, findsOneWidget);
      final r = tester.getRect(spin);
      expect(r.left >= 0 && r.right <= dp.width && r.height >= 40, isTrue, reason: '$r');
      bool turning() => tester.widget<SpinButton>(find.byType(SpinButton)).on;
      expect(turning(), isFalse);
      await tester.tap(spin); // starts it, its body there or not
      await tester.pump(const Duration(milliseconds: 300));
      expect(turning(), isTrue);
      await tester.tap(spin); // and stops it
      await tester.pump(const Duration(milliseconds: 300));
      expect(turning(), isFalse);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Close'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PieceDetail), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
