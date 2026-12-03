import 'package:closet_rail/add_piece.dart';
import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/closet_store.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/nav.dart';
import 'package:closet_rail/piece_detail.dart';
import 'package:closet_rail/rail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sideW = List.filled(10, 0.3);

  test('every icon parses and sits inside its 24 x 24 box', () {
    for (final (label, icon) in [for (final c in railCategories) (c.label, c.icon), ...kSections, ('Add', kAddIcon)]) {
      final b = svgPath(icon).getBounds();
      expect(b.isEmpty, isFalse, reason: label);
      expect(b.left >= 0 && b.top >= 0 && b.right <= 24 && b.bottom <= 24, isTrue, reason: '$label: $b');
    }
  });

  test('every category has pieces, and ids are unique', () {
    final closet = startingCloset();
    for (final c in railCategories) {
      expect(closet[c.id], isNotEmpty, reason: c.id);
    }
    final ids = closet.values.expand((l) => l).map((g) => g.id).toList();
    expect(ids.toSet().length, ids.length);
  });

  test('an empty category keeps the rail the same size (no page jump)', () {
    expect(railSize(390, const []), railSize(390, sideW));
    expect(railSize(1300, const []), railSize(1300, sideW));
  });

  test('a phone gets the carousel, a desktop gets the full rail', () {
    expect(railSize(390, sideW).carousel, isTrue);
    expect(railSize(1300, sideW).carousel, isFalse);
  });

  test('targets are centred and never overlap', () {
    final s = railSize(1300, sideW);
    final xs = railTargets(s.h, 1300, false, 4, sideW);
    for (var i = 0; i < xs.length - 1; i++) {
      final need = (footprint(s.h, i == 4 ? 0 : kRest, 0.3) + footprint(s.h, i + 1 == 4 ? 0 : kRest, 0.3)) / 2;
      expect(xs[i + 1] - xs[i], greaterThanOrEqualTo(need - 1e-6));
    }
    expect((xs.first + xs.last) / 2, closeTo(650, s.h)); // roughly centred despite the wide front piece
  });

  test('a carried piece passes a neighbour only beyond the middle of their places', () {
    const tx = [100.0, 200.0, 300.0];
    expect(passTo(1, 200, tx, 10), 1); // on its own place
    expect(passTo(1, 255, tx, 10), 1); // past the middle, within the slack
    expect(passTo(1, 261, tx, 10), 2);
    expect(passTo(1, 139, tx, 10), 0);
    expect(passTo(0, 20, tx, 10), 0); // nothing before the first
    expect(passTo(2, 400, tx, 10), 2); // nothing after the last
  });

  test('a shoved piece springs back and the sim comes to rest', () {
    final sim = RailSim(10)..sideW = sideW;
    final xs = railTargets(300, 1300, false, null, sideW);
    for (var i = 0; i < 10; i++) {
      sim.tx[i] = xs[i];
    }
    sim.snap();
    sim.x[3] += 120;
    sim.vswing[3] = 40;
    var t = 0.0;
    while (sim.step(1 / 60, 300, 1300, false)) {
      t += 1 / 60;
      expect(t, lessThan(10), reason: 'sim never settled');
    }
    for (var i = 0; i < 10; i++) {
      expect(sim.x[i], closeTo(xs[i], 0.5));
    }
  });

  test('a piece picked up rises over a few frames, is put down the same way, and its lift goes where it goes', () {
    final sim = RailSim(3)..sideW = [0.3, 0.3, 0.3];
    final xs = railTargets(300, 1300, false, null, sim.sideW);
    for (var i = 0; i < 3; i++) {
      sim.tx[i] = xs[i];
    }
    sim.snap();
    sim.drag = 1;
    sim.step(1 / 60, 300, 1300, false);
    expect(sim.lift[1], inExclusiveRange(0.1, 0.5), reason: 'eased up, not a jump in one frame');
    for (var k = 0; k < 30; k++) {
      sim.step(1 / 60, 300, 1300, false);
    }
    expect(sim.lift[1], closeTo(1, 0.01));
    expect(sim.lift[0], 0);
    sim.drag = -1;
    sim.step(1 / 60, 300, 1300, false);
    expect(sim.lift[1], inExclusiveRange(0.5, 0.9), reason: 'eased down too');
    var t = 0.0;
    while (sim.step(1 / 60, 300, 1300, false)) {
      t += 1 / 60;
      expect(t, lessThan(10), reason: 'sim never settled');
    }
    expect(sim.lift[1], lessThan(0.011));
    sim.lift[1] = 0.7;
    sim.swap(1, 2);
    expect(sim.lift[2], 0.7, reason: 'a swap takes the lift along');
    expect(sim.remap(['a', 'b', 'c'], ['c', 'x'], [0.3, 0.3]).lift, [0.7, 0], reason: 'and so does a new list of pieces');
  });

  test('a saved closet reads back the same, and a broken file is ignored', () {
    final closet = startingCloset();
    final back = decodeCloset(encodeCloset(closet))!;
    expect(back.keys, closet.keys);
    for (final id in closet.keys) {
      expect([for (final g in back[id]!) g.toJson()], [for (final g in closet[id]!) g.toJson()], reason: id);
    }
    expect(decodeCloset('{not json'), isNull);
    expect(decodeCloset('[1, 2]'), isNull);
  });

  test('the add form turns its fields into a piece', () {
    final look = startingCloset()['bottom-wear']!.first;
    final drawn = pieceFrom(id: 'a', name: '  Wide jeans ', details: '12 oz, , Wide leg ', look: look);
    expect(drawn.name, 'Wide jeans');
    expect(drawn.details, ['12 oz', 'Wide leg']);
    expect([drawn.image, drawn.backImage, drawn.sideImage], [look.image, look.backImage, look.sideImage]);
    final mine = pieceFrom(id: 'b', name: 'My tee', photo: '/data/photos/1.jpg', look: look);
    expect([mine.image, mine.backImage, mine.sideImage], ['/data/photos/1.jpg', null, null]);
  });

  testWidgets('the line under the rail stays put whether a description has one line or two (ADR-25)', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final tops = startingCloset()[railCategories.first.id]!;
    RailGarment said(RailGarment g, String d) => RailGarment(id: g.id, name: g.name, image: g.image, sideImage: g.sideImage, description: d);
    final items = [
      said(tops[0], 'Short.'),
      said(tops[1], 'A much longer description that runs on well past one line on a phone, and then past two lines as well, so it is cut.'),
    ];
    Future<double> hintTop(String show) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ClothingRail(items: items, onMove: (_, __) {}, onDelete: (_) {}, show: show)),
        ),
      ));
      for (var k = 0; k < 40; k++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      return tester.getTopLeft(find.textContaining(' along the rail · ')).dy;
    }

    final one = await hintTop(items[0].id), two = await hintTop(items[1].id);
    expect(two, one);
    await tester.pumpWidget(const SizedBox()); // ends the rail's timers
  });

  testWidgets('the Wardrobe button lists the types, names the chosen one and shows no price', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true); // no autoplay: lets it settle
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), section: 0));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Wardrobe'));
    await tester.pumpAndSettle();
    expect(find.byType(ClothingRail), findsOneWidget);
    for (final c in railCategories.reversed) {
      await tester.tap(find.bySemanticsLabel('Wardrobe')); // pressed again: the list opens
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, c.label));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Type: ${c.label}'), findsOneWidget);
      expect(find.textContaining(r'$'), findsNothing, reason: c.id);
      expect(find.byType(SpinButton), findsNothing, reason: 'no 360° on the rail, whatever hangs there (ADR-18): ${c.id}');
      expect(find.textContaining('360°'), findsNothing, reason: c.id);
      expect(tester.takeException(), isNull, reason: c.id);
    }
    await tester.tap(find.bySemanticsLabel('Type: ${railCategories.first.label}'));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNWidgets(railCategories.length));
    await tester.tap(find.bySemanticsLabel('Wardrobe'));
    await tester.pumpAndSettle();
    expect(find.byType(MenuItemButton), findsNothing, reason: 'a tap on the bar closes the open list, it does not reopen it');
  });

  testWidgets('+ adds a piece to any type, from any section', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), section: 0));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add a piece'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a piece')); // the + offers Add a piece and Find something to buy (docs/shopping)
    await tester.pumpAndSettle();
    expect(find.text('Choose a photo'), findsOneWidget, reason: 'the photo tips come first');
    expect(find.text('Take a photo'), findsOneWidget);
    await tester.ensureVisible(find.text('No photo? Pick a drawing'));
    await tester.tap(find.text('No photo? Pick a drawing'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shoes').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Canvas slip-ons');
    await tester.ensureVisible(find.text('Hang it in the wardrobe'));
    await tester.tap(find.text('Hang it in the wardrobe'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Type: Shoes'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Canvas slip-ons')), findsWidgets);
    expect(find.text('Canvas slip-ons'), findsOneWidget, reason: 'the new piece faces the front, its name under the rail');
  });

  testWidgets('a hanger dragged along the rail stays where it is dropped', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), section: 1));
    await tester.pumpAndSettle();
    Finder piece(String name) => find.bySemanticsLabel(RegExp('^${RegExp.escape(name)}'));
    double x(String name) => tester.getCenter(piece(name)).dx;
    const tee = 'Heavyweight tee', graphic = 'Graphic tee', oxford = 'Oxford shirt';
    expect(x(tee), lessThan(x(graphic)));
    final g = await tester.startGesture(tester.getCenter(piece(tee)));
    for (var k = 0; k < 20; k++) {
      await g.moveBy(const Offset(14, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pumpAndSettle();
    expect(x(tee), greaterThan(x(oxford)), reason: 'the tee should now hang after the oxford shirt');
    expect(x(graphic), lessThan(x(oxford)));
  });

  testWidgets('a swipe along the phone rail holds it to the finger', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), section: 1));
    await tester.pump(const Duration(milliseconds: 300)); // well before the parade starts (1.1 s)
    final front = find.bySemanticsLabel(RegExp('^Heavyweight tee'));
    final start = tester.getCenter(front);
    final g = await tester.startGesture(start);
    for (var k = 0; k < 6; k++) {
      await g.moveBy(const Offset(-15, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // chasing its target on a spring, the rail trailed the finger by 0.15 s of motion
    expect(tester.getCenter(front).dx, closeTo(start.dx - 90, 2));
    await g.up();
    await tester.pump(const Duration(milliseconds: 16));
  });

  testWidgets('while a piece turns, one of its faces is solid and the other gone, and no shadow lies on a piece', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final items = startingCloset()[railCategories.first.id]!.take(3).toList();
    expect(items.every((g) => g.sideImage != null), isTrue);
    Widget rail(String show) => MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: ClothingRail(items: items, onMove: (_, __) {}, onDelete: (_) {}, show: show))),
        );
    await tester.pumpWidget(rail(items[0].id));
    final swapped = <String>{};
    for (var k = 0; k < 60; k++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (k == 20) await tester.pumpWidget(rail(items[1].id));
      for (final g in items) {
        final box = find.byKey(ValueKey(g.id));
        final faces = [for (final o in tester.widgetList<Opacity>(find.descendant(of: box, matching: find.byType(Opacity)))) o.opacity];
        if (faces.isEmpty) continue; // off the screen
        expect(faces..sort(), [0, 1], reason: '${g.name}, frame $k');
        if (tester.widget<Opacity>(find.descendant(of: box, matching: find.byType(Opacity)).last).opacity == 1) swapped.add(g.id);
      }
      final stage = tester.widget<Stack>(find.ancestor(of: find.byKey(ValueKey(items[1].id)), matching: find.byType(Stack)).first);
      final keys = [for (final w in stage.children) if (w.key case ValueKey<String> k) k.value];
      final shadows = [for (final k in keys) k.startsWith('shadow-')];
      expect(shadows.where((x) => x), isNotEmpty);
      expect(shadows.lastIndexOf(true), lessThan(shadows.indexOf(false)), reason: 'all shadows, then all pieces: $keys');
    }
    expect(swapped, containsAll([items[0].id, items[1].id]), reason: 'both came to the front');
    await tester.pumpWidget(const SizedBox()); // ends the rail's timers
  });

  testWidgets('a slide up or down that starts on a piece scrolls All and opens or turns nothing; a tap still does', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 640 * 3); // (3 px to the dp: the 10 in _onMove is dp)
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), section: 1));
    await tester.pumpAndSettle();
    Finder piece(String name) => find.bySemanticsLabel(RegExp('^${RegExp.escape(name)}')).first;
    const tee = 'Heavyweight tee', graphic = 'Graphic tee';
    double top() => tester.getTopLeft(find.byType(ClothingRail)).dy;
    Offset on(String name) => tester.getCenter(piece(name));
    Future<void> slide(String name, List<double> dys) async {
      final g = await tester.startGesture(on(name));
      for (final dy in dys) {
        await g.moveBy(Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pumpAndSettle();
    }

    final rest = top();
    await tester.tapAt(on(tee));
    await tester.pumpAndSettle();
    expect(find.textContaining(tee), findsOneWidget, reason: 'in front, its name under the rail');

    await slide(tee, [for (var i = 0; i < 6; i++) -10]);
    expect(top(), lessThan(rest - 30), reason: 'the page scrolled');
    expect(find.byType(PieceDetail), findsNothing);
    await slide(tee, [for (var i = 0; i < 12; i++) 10]);
    expect(top(), rest, reason: 'and back');
    expect(find.byType(PieceDetail), findsNothing);
    await slide(tee, [for (var i = 0; i < 6; i++) -10, for (var i = 0; i < 6; i++) 10]);
    expect(find.byType(PieceDetail), findsNothing, reason: 'down and back without letting go: a look, not a tap');
    await slide(graphic, [for (var i = 0; i < 6; i++) -10]);
    expect(find.textContaining(tee), findsOneWidget, reason: 'a piece at the side isn’t turned to the front either');

    await slide(graphic, [for (var i = 0; i < 3; i++) -2]);
    expect(find.textContaining(graphic), findsOneWidget, reason: 'a tap with a shake of 6 dp: turned to the front');
    expect(find.byType(PieceDetail), findsNothing);
    await slide(graphic, [for (var i = 0; i < 3; i++) 2]);
    expect(find.byType(PieceDetail), findsOneWidget, reason: 'and the next one opens it');
  });
}
