// The features from the Rail video: the first-run screens, the photo tips, the chair and the wash, a piece's
// status and "What goes with this?", search, and the Stylist's quiz. Each at a phone's size, with nothing
// overflowing. The way back on every page, and touch and hold on a photo (2 Dec 2026).
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:closet_rail/add_flow.dart';
import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/files.dart' show openLink;
import 'package:closet_rail/garment.dart' show RailGarment;
import 'package:closet_rail/intro.dart';
import 'package:closet_rail/laundry.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/piece_detail.dart';
import 'package:closet_rail/rail.dart' show ClothingRail;
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/taste.dart';
import 'package:closet_rail/today.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'layout_test.dart' show liftFirst;

void phone(WidgetTester tester, {Size dp = const Size(360, 800), double text = 1}) {
  tester.view.physicalSize = dp * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

void main() {
  testWidgets('the first run: five screens, Skip, and the way out', (tester) async {
    phone(tester);
    String? got = 'not yet';
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => Center(child: TextButton(onPressed: () async => got = await showIntro(context), child: const Text('go')))),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Everything you own, on one rail.'), findsOneWidget);
    for (final title in ['Flat or on you.', 'Show all of it.', 'Busy background? It comes away.', 'Your photos stay yours.']) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(tester.takeException(), isNull, reason: title);
    }
    expect(find.text('Add my first piece'), findsOneWidget);
    await tester.tap(find.text('Look around first'));
    await tester.pumpAndSettle();
    expect(got, isNull);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add my first piece'));
    await tester.pumpAndSettle();
    expect(got, 'add');
  });

  testWidgets('the arrow at the top left does what the phone’s Back does, on every page (ADR-30)', (tester) async {
    phone(tester);
    // every word on the screen: the same after the arrow as after the phone's Back
    String words() => [for (final e in find.byType(Text).evaluate()) (e.widget as Text).data].join('|');
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> tips() async {
      await tap(find.bySemanticsLabel('Add a piece'));
      await tap(find.text('Add a piece'));
    }

    Future<void> quiz() async {
      await tap(find.bySemanticsLabel('More'));
      await tap(find.text('Your style'));
      await tap(find.text('Teach me your style'));
    }

    final pages = <String, (int, Future<void> Function())>{
      'Today': (0, () async {}),
      'Stylist': (2, () async {}),
      'a piece’s page': (1, () => liftFirst(tester)),
      'a piece’s page, then Edit': (
        1,
        () async {
          await liftFirst(tester);
          await tap(find.byTooltip('Edit'));
        }
      ),
      'Add a piece': (1, tips),
      'a drawing': (
        1,
        () async {
          await tips();
          await tester.ensureVisible(find.text('No photo? Pick a drawing'));
          await tap(find.text('No photo? Pick a drawing'));
        }
      ),
      'Find something to buy': (
        1,
        () async {
          await tap(find.bySemanticsLabel('Add a piece'));
          await tap(find.widgetWithText(OutlinedButton, 'Find something to buy').last); // the sheet's: All has the words on a button too
        }
      ),
      'its results': (
        1,
        () async {
          await tap(find.bySemanticsLabel('Add a piece'));
          await tap(find.widgetWithText(OutlinedButton, 'Find something to buy').last); // the sheet's: All has the words on a button too
          await tester.enterText(find.widgetWithText(TextField, 'e.g. white linen shirt'), 'linen shirt');
          await tester.pump();
          await tap(find.text('Search'));
          expect(find.text('Saved to Wants ·'), findsOneWidget);
        }
      ),
      'Settings': (1, () => tap(find.bySemanticsLabel('Settings'))),
      'search': (1, () => tap(find.bySemanticsLabel('Search the wardrobe'))),
      'the quiz’s first step': (2, quiz),
      'the quiz’s second step': (
        2,
        () async {
          await quiz();
          await tap(find.bySemanticsLabel('Men'));
        }
      ),
    };
    for (final MapEntry(key: name, value: (section, open)) in pages.entries) {
      final after = <String>[];
      for (final arrow in const [true, false]) {
        await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: DayModel(stored: false), taste: TasteModel(stored: false), section: section, shop: ShopEngine(ShopData(), save: (_) async {})));
        await tester.pumpAndSettle();
        await open();
        final before = words();
        if (arrow) {
          final glass = name == 'Today' || name == 'Stylist';
          await tester.tap(glass ? find.bySemanticsLabel('Back') : find.byType(BackButton));
        } else {
          await tester.binding.handlePopRoute();
        }
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        after.add(words());
        expect(after.last, isNot(before), reason: '$name: it went somewhere');
      }
      expect(after.first, after.last, reason: name);
      if (name == 'Today' || name == 'Stylist') expect(find.bySemanticsLabel(RegExp('^Type: ')), findsOneWidget, reason: '$name: home, to the Wardrobe');
      if (name == 'the quiz’s second step') expect(find.text('Who are we styling?'), findsOneWidget, reason: 'one step back');
      expect(tester.takeException(), isNull, reason: name);
    }
    // the first run: a screen back, and out of the first one
    String? got = 'not yet';
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => Center(child: TextButton(onPressed: () async => got = await showIntro(context), child: const Text('go')))),
    ));
    await tap(find.text('go'));
    await tap(find.text('Next'));
    await tap(find.byType(BackButton));
    expect(find.text('Everything you own, on one rail.'), findsOneWidget);
    await tap(find.text('Next'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Everything you own, on one rail.'), findsOneWidget);
    await tap(find.byType(BackButton));
    expect(got, isNull);
    expect(find.text('go'), findsOneWidget);
  });

  testWidgets('Back closes an open menu, and nothing under it', (tester) async {
    phone(tester);
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      expect(await tester.binding.handlePopRoute(), isTrue, reason: 'never out of the app');
      await tester.pumpAndSettle();
    }

    Future<void> open(int section) async {
      await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: DayModel(stored: false), taste: TasteModel(stored: false), section: section, shop: ShopEngine(ShopData(), save: (_) async {})));
      await tester.pumpAndSettle();
    }

    final line = find.byType(MenuItemButton);
    await open(1);
    await tap(find.bySemanticsLabel(RegExp('^Type: ')));
    expect(line, findsWidgets);
    await back();
    expect(line, findsNothing, reason: 'the Wardrobe’s types');
    await tap(find.bySemanticsLabel(RegExp('^Type: ')));
    await tap(line.last);
    expect(line, findsNothing, reason: 'a choice closes it');
    expect(await tester.binding.handlePopRoute(), isFalse, reason: 'and Back leaves the app again: nothing is left of the menu');

    await open(0);
    await tap(find.bySemanticsLabel('More'));
    await back();
    expect(line, findsNothing);
    expect(find.bySemanticsLabel('More'), findsOneWidget, reason: 'still Today');
    await back();
    expect(find.bySemanticsLabel(RegExp('^Type: ')), findsOneWidget, reason: 'then the Wardrobe');

    await tap(find.bySemanticsLabel('Add a piece'));
    await tap(find.widgetWithText(OutlinedButton, 'Find something to buy').last);
    await tester.enterText(find.widgetWithText(TextField, 'e.g. white linen shirt'), 'linen shirt');
    await tester.pump();
    await tap(find.text('Any size'));
    expect(find.text('XXL'), findsOneWidget);
    await back();
    expect(find.text('XXL'), findsNothing);
    expect(find.text('linen shirt'), findsOneWidget, reason: 'the form is there, with what was typed');
    await tap(find.text('Any size'));
    await tap(find.text('M'));
    await back();
    expect(find.text('linen shirt'), findsNothing, reason: 'one Back closes the form');
    expect(tester.takeException(), isNull);
  });

  testWidgets('touch and hold on the photo lifts the thing under the finger (ADR-31)', (tester) async {
    phone(tester);
    // a navy block and a red one on a pale floor; the models (a stand-in for MainActivity's) say which is where
    const w = 96, h = 128;
    bool inBlock(int x, int y, int x0) => x >= x0 && x < x0 + 36 && y >= 20 && y < 100;
    Uint8List block(int x0) => Uint8List.fromList([for (var k = 0; k < w * h; k++) inBlock(k % w, k ~/ w, x0) ? 1 : 0]);
    final rgba = Uint8List.fromList([
      for (var k = 0; k < w * h; k++) ...inBlock(k % w, k ~/ w, 8) ? [30, 40, 80, 255] : (inBlock(k % w, k ~/ w, 54) ? [190, 30, 40, 255] : [205, 185, 150, 255])
    ]);
    final file = File('${Directory.systemTemp.createTempSync('ambara-lift').path}/photo.png');
    addTearDown(() => file.parent.deleteSync(recursive: true));
    await tester.runAsync(() async {
      final made = Completer<ui.Image>();
      ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, made.complete);
      final png = await (await made.future).toByteData(format: ui.ImageByteFormat.png);
      file.writeAsBytesSync(png!.buffer.asUint8List());
    });
    final messenger = tester.binding.defaultBinaryMessenger, pointed = <(double, double)>[], buzzes = <Object?>[];
    const vision = MethodChannel('closet/vision');
    messenger.setMockMethodCallHandler(vision, (c) async {
      final a = c.arguments as Map;
      if (c.method == 'classes') return Uint8List(w * h); // no person
      if (c.method == 'subjectKit') return null; // its model isn't on the phone
      if (a['x'] == null) return block(8);
      pointed.add((a['x'] as double, a['y'] as double));
      final x = ((a['x'] as double) * w).floor(), y = ((a['y'] as double) * h).floor();
      return inBlock(x, y, 54) ? block(54) : (Uint8List(w * h)..fillRange(0, w * h, 1)); // the floor: the whole photo
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'HapticFeedback.vibrate') buzzes.add(c.arguments);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(vision, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    // the photo is read and cut out off the fake clock: real time and fake time in turns
    Future<void> until(bool Function() there, String what) async {
      for (var i = 0; i < 80 && !there(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(there(), isTrue, reason: what);
    }

    final name = find.byWidgetPredicate((x) => x is TextField && x.decoration?.hintText == 'Name it');
    String named() => name.evaluate().isEmpty ? '' : tester.widget<TextField>(name).controller!.text;
    final preview = find.bySemanticsLabel(RegExp('^The piece. Tap it'));
    Offset at(int x, int y) {
      final box = tester.getRect(preview), k = box.height / h;
      return Offset(box.center.dx + (x - w / 2) * k, box.top + y * k);
    }

    bool undo() => tester.widget<ActionChip>(find.widgetWithText(ActionChip, 'Undo')).onPressed != null;
    var hinted = 0;
    await tester.pumpWidget(MaterialApp(home: PieceReview(key: UniqueKey(), category: kTop, photo: file.path, onLiftHint: () => hinted++)));
    await until(() => named().isNotEmpty && preview.evaluate().isNotEmpty, 'the review');
    expect(named(), startsWith('Navy'));
    expect(hinted, 1);
    expect(find.text('Touch and hold a piece in the photo to lift it.'), findsOneWidget);
    expect(buzzes, isEmpty);

    // hold the red one: the object models look there, it comes up with one short haptic and becomes the cut-out
    var finger = await tester.startGesture(at(72, 60));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(CircularProgressIndicator), findsOneWidget, reason: 'a ring while the models look');
    await until(() => named().startsWith('Red'), 'the red one');
    expect(pointed.single.$1, closeTo(72 / w, 0.02));
    expect(pointed.single.$2, closeTo(60 / h, 0.02));
    expect(buzzes, ['HapticFeedbackType.mediumImpact']);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    double up() => (tester
            .widget<CustomPaint>(find.descendant(of: preview, matching: find.byWidgetPredicate((x) => x is CustomPaint && '${x.painter.runtimeType}' == '_CutPainter')))
            .painter as dynamic)
        .up
        .value as double;
    await until(() => up() == 1, 'it comes up');
    await tester.pump(const Duration(seconds: 2));
    expect(up(), 1, reason: 'and stays up while the finger holds it');
    await finger.up();
    await tester.pumpAndSettle();
    expect(up(), 0, reason: 'let go, it settles');
    expect(named(), startsWith('Red'), reason: 'it stays the cut-out');

    // hold the floor: no model sees a thing there, so it says so and nothing changes
    final undos = undo();
    finger = await tester.startGesture(at(50, 118));
    await tester.pump(const Duration(milliseconds: 600));
    await until(() => find.textContaining('Nothing found there').evaluate().isNotEmpty, 'it says so');
    await finger.up();
    await tester.pumpAndSettle();
    expect((named().startsWith('Red'), undo(), buzzes.length), (true, undos, 1), reason: 'nothing changed, no haptic');

    // Undo takes the lift back (one step: the floor added none), and a tap still picks
    await tester.drag(find.widgetWithText(ChoiceChip, 'Erase'), const Offset(-300, 0)); // the line of tools, sideways
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Undo'));
    await until(() => named().startsWith('Navy'), 'Undo');
    expect(undo(), isFalse);
    await tester.tapAt(at(72, 60));
    await until(() => named().startsWith('Red'), 'a tap');
    expect(pointed.length, 2, reason: 'the tap asks no model');
    await tester.tap(find.widgetWithText(ActionChip, 'Undo'));
    await until(() => named().startsWith('Navy'), 'Undo again');

    // a brush that rests before it moves still brushes
    await tester.drag(find.widgetWithText(ActionChip, 'Undo'), const Offset(300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Erase'));
    await tester.pump();
    finger = await tester.startGesture(at(26, 40));
    await tester.pump(const Duration(milliseconds: 700));
    await finger.moveBy(const Offset(0, 60));
    await tester.pump();
    await finger.up();
    await until(undo, 'the stroke is on Undo');
    expect((pointed.length, named().startsWith('Navy')), (2, true), reason: 'no lift with a brush');
    expect(tester.takeException(), isNull);

    // held while it is still being cut out: lifted as soon as the photo is read. The line is not shown again
    await tester.pumpWidget(MaterialApp(home: PieceReview(key: UniqueKey(), category: kTop, photo: file.path)));
    final photo = find.byType(Image);
    await until(() => photo.evaluate().isNotEmpty && tester.getSize(photo).height > 100, 'the photo, being cut out');
    expect(find.text('Making your cut-out'), findsOneWidget);
    final shown = tester.getRect(photo);
    await tester.longPressAt(shown.topLeft + Offset(shown.width * 72 / w, shown.height * 60 / h));
    await until(() => named().startsWith('Red'), 'the one held');
    await tester.pumpAndSettle();
    expect(undo(), isTrue, reason: 'back to what it found by itself');
    expect(find.text('Touch and hold a piece in the photo to lift it.'), findsNothing);
    expect(buzzes.last, 'HapticFeedbackType.mediumImpact');
    expect(tester.takeException(), isNull);

    // in the app itself: the line once, ever (taste.json keeps it), here on cutting out an older photo
    final taste = TasteModel(stored: false), mine = RailGarment(id: 'mine-1', name: 'My photo', image: file.path);
    final closet = {...startingCloset(), kTop: [mine, ...startingCloset()[kTop]!]};
    await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: DayModel(stored: false), taste: taste, saved: closet));
    await tester.pumpAndSettle();
    final piece = find.bySemanticsLabel(RegExp('^My photo'));
    await tester.tap(piece, warnIfMissed: false);
    await tester.pump(const Duration(seconds: 1));
    if (find.byType(PieceDetail).evaluate().isEmpty) await tester.tap(piece, warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    for (final first in const [true, false]) {
      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cut out the background'));
      await tester.pump();
      await until(() => preview.evaluate().isNotEmpty, 'the review');
      expect(find.text('Touch and hold a piece in the photo to lift it.'), first ? findsOneWidget : findsNothing);
      expect(taste.seen, contains('lift'));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the photo tips, at a phone and at large text', (tester) async {
    for (final text in const [1.0, 1.6]) {
      phone(tester, text: text);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AddSheet())));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'text x$text');
      for (final t in ['Lay it flat', 'Wear it', 'Busy room', 'Half hidden', 'Choose a photo', 'Take a photo', 'No photo? Pick a drawing']) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    }
  });

  testWidgets('names come from the chips', (tester) async {
    expect(autoName('Navy', 'Solid', 'Shirt'), 'Navy shirt');
    expect(autoName('Red', 'Checked', 'Shirt'), 'Red checked shirt');
    expect(autoName('Multicolour', 'Printed', 'T-shirt'), 'Printed T-shirt');
    expect(autoName(null, null, null), 'Piece');
  });

  testWidgets('Worn and Washing: empty, then filled from a piece’s page, then back', (tester) async {
    phone(tester);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('^Washing')));
    await tester.pumpAndSettle();
    expect(find.text('The wash is empty'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Worn')));
    await tester.pumpAndSettle();
    expect(find.text('Nothing on the chair'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // a piece's page sends it to the chair
    await tester.tap(find.bySemanticsLabel('All'));
    await tester.pumpAndSettle();
    expect(find.byType(SpinButton), findsNothing, reason: 'no 360° on the rail (ADR-18)');
    await liftFirst(tester);
    expect(find.byType(SpinButton), findsOneWidget, reason: 'it is on the piece’s page');
    expect(tester.getCenter(find.text('Front')).dy, tester.getCenter(find.text('Back')).dy, reason: 'side by side');
    await tester.ensureVisible(find.text('Worn').last);
    await tester.tap(find.text('Worn').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.bySemanticsLabel('Worn: 1'));
    await tester.pumpAndSettle();
    expect(find.text('1 piece on the chair'), findsOneWidget);
    await tester.tap(find.text('Wash them all'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing on the chair'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Washing: 1'));
    await tester.pumpAndSettle();
    expect(find.text('1 piece in the wash'), findsOneWidget);
    await tester.tap(find.text('All clean'));
    await tester.pumpAndSettle();
    expect(find.text('The wash is empty'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Delete on a piece’s page goes back to the rail, where Undo is in reach', (tester) async {
    phone(tester);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false)));
    await tester.pumpAndSettle();
    int hung() => tester.widget<ClothingRail>(find.byType(ClothingRail)).items.length;
    final had = hung();
    await liftFirst(tester);
    await tester.tap(find.byTooltip('Delete').evaluate().isNotEmpty ? find.byTooltip('Delete') : find.text('Delete'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SpinButton), findsNothing);
    expect(hung(), had - 1);
    await tester.tap(find.text('Undo').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    expect(hung(), had);
    expect(tester.takeException(), isNull);
  });

  testWidgets('What goes with this? builds today’s look round the piece', (tester) async {
    phone(tester);
    final day = DayModel(stored: false);
    await tester.pumpWidget(ClosetApp(day: day, taste: TasteModel(stored: false)));
    await tester.pumpAndSettle();
    final name = (await liftFirst(tester)).name;
    await tester.ensureVisible(find.text('What goes with this?'));
    await tester.tap(find.text('What goes with this?'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(PieceDetail), findsNothing);
    expect(find.text('Today’s wear'), findsOneWidget, reason: 'it shows Today');
    final top = day.lookFor(day.today, startingCloset())[kTop]!;
    expect(top.name, name, reason: 'the look is built round the piece');
    // another idea keeps it
    day.another(day.today);
    expect(day.lookFor(day.today, startingCloset())[kTop]!.name, name);
  });

  testWidgets('search finds pieces by their words and where they are', (tester) async {
    final closet = startingCloset();
    expect(searchCloset(closet, 'olive').map((p) => p.piece.id), containsAll(['cardigan-olive', 'shorts-olive']));
    expect(searchCloset(closet, 'denim slim').map((p) => p.piece.id), ['jeans-indigo']);
    expect(searchCloset(closet, 'olive', status: 'washing'), isEmpty);
    phone(tester);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Search the wardrobe'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'chelsea');
    await tester.pumpAndSettle();
    expect(find.text('1 piece'), findsOneWidget);
    await tester.tap(find.text('Chelsea boots · Tan suede'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PieceDetail), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Stylist’s quiz learns a taste, step by step', (tester) async {
    phone(tester);
    final taste = TasteModel(stored: false), day = DayModel(stored: false);
    await tester.pumpWidget(ClosetApp(day: day, taste: taste, section: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your style'));
    await tester.pumpAndSettle();
    expect(find.text('Still learning'), findsOneWidget);
    await tester.tap(find.text('Teach me your style'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Men'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Western'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 10'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // like the first two, skip one, undo it, skip the rest
    await tester.tap(find.bySemanticsLabel('Like this look'));
    await tester.tap(find.bySemanticsLabel('Like this look'));
    await tester.tap(find.bySemanticsLabel('Skip this look'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('3 / 10'), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tester.tap(find.bySemanticsLabel('Skip this look'));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 300)); // the deck is done: on to the next step
    await tester.pumpAndSettle();
    expect(find.text('Which build is closest to yours?'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Broad: Big and solid'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Tall'));
    await tester.pumpAndSettle();
    expect(find.text('Tap the pieces you love'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Oxford shirt · Sky'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done (1)'));
    await tester.pumpAndSettle();

    final t = taste.taste;
    expect(t.who, 'men');
    expect(t.wear, 'western');
    expect(t.liked, ['minimal', 'classic']);
    expect(t.skipped.length, 8);
    expect((t.shape, t.height), ('broad', 'tall'));
    expect(t.loved, ['oxford-sky']);
    expect(day.taste, same(t), reason: 'the looks lean on it straight away');
    expect(tester.takeException(), isNull);
  });

  testWidgets('everything is in the wash: Today says so and shows the wash', (tester) async {
    phone(tester);
    final closet = startingCloset();
    final washed = {
      ...closet,
      kTop: [for (final g in closet[kTop]!) g.copyWith(status: 'washing')],
      kBottom: [for (final g in closet[kBottom]!) g.copyWith(status: 'washing')],
    };
    var shown = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: TodayPage(day: DayModel(stored: false), closet: washed, onAdd: ([c]) {}, onSettings: () {}, onWash: () => shown = true)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Everything is in the wash.'), findsOneWidget);
    await tester.tap(find.text('See the wash'));
    expect(shown, isTrue);
  });

  testWidgets('the + offers Find something to buy; its want shows under Wants (docs/shopping)', (tester) async {
    phone(tester);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: ShopEngine(ShopData(), save: (_) async {})));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add a piece'));
    await tester.pumpAndSettle();
    expect(find.text('Add a piece'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Find something to buy').last); // the sheet's: All has the words on a button too
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'e.g. white linen shirt'), 'linen shirt');
    await tester.pump();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Saved to Wants ·'), findsOneWidget, reason: 'its results');
    expect(tester.takeException(), isNull);
    // a store's link goes to the phone's browser through MainActivity's 'view'
    final calls = <MethodCall>[], messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('closet/files'), (c) async {
      calls.add(c);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('closet/files'), null));
    final amazon = find.widgetWithText(OutlinedButton, 'Amazon');
    await tester.scrollUntilVisible(amazon, 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(amazon);
    await tester.pumpAndSettle();
    await tester.tap(amazon);
    expect(calls.single.method, 'view');
    expect(calls.single.arguments, {'url': 'https://www.amazon.in/s?k=linen%20shirt&i=fashion'});
    expect(await openLink(Uri.parse('http://www.amazon.in/')), isFalse, reason: 'https only');
    expect(calls, hasLength(1));
    await tester.tap(find.byType(BackButton)); // one Back: the form is not under its results
    await tester.pumpAndSettle();
    expect(find.text('linen shirt'), findsOneWidget, reason: 'in All too, under the rail');
    await tester.tap(find.bySemanticsLabel('Wants: 1'));
    await tester.pumpAndSettle();
    expect(find.text('linen shirt'), findsOneWidget, reason: 'kept under Wants');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings has Shopping; switched off, the + is Add a piece again', (tester) async {
    phone(tester);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    final shopping = find.widgetWithText(SwitchListTile, 'Shopping');
    await tester.ensureVisible(shopping);
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNWidgets(6), reason: 'Shopping, and the five tier B stores');
    await tester.tap(shopping);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute(); // the system's Back closes the sheet
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNothing);
    await tester.tap(find.bySemanticsLabel('Add a piece'));
    await tester.pumpAndSettle();
    expect(find.text('Find something to buy'), findsNothing);
    expect(find.text('Choose a photo'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Worn, Washing and Wants keep the page where All has it, at every size (the page fills the screen)', (tester) async {
    for (final dp in const [Size(320, 568), Size(360, 640), Size(360, 800), Size(412, 915), Size(800, 1280), Size(1280, 800)]) {
      phone(tester, dp: dp);
      tester.view.padding = const FakeViewPadding(top: 36 * 3);
      await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: DayModel(stored: false), taste: TasteModel(stored: false)));
      await tester.pumpAndSettle();
      Rect search() => tester.getRect(find.bySemanticsLabel('Search the wardrobe'));
      final all = search();
      for (final view in ['Worn', 'Washing', 'Wants']) {
        await tester.tap(find.bySemanticsLabel(RegExp('^$view')));
        await tester.pumpAndSettle();
        expect(search(), all, reason: '$view at $dp');
        expect(tester.takeException(), isNull, reason: '$view at $dp');
      }
      await tester.tap(find.bySemanticsLabel('All'));
      await tester.pumpAndSettle();
      expect(search(), all, reason: 'All again at $dp');
    }
  });
}
