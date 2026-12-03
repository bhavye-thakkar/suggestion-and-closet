// Find something like this (S8): a photo's kind, colour and pattern become the words of the want form; nothing is sent
// before Search, and the photo is not kept.
import 'dart:io';

import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/closet_store.dart' show savedPhotos, storeDir;
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/like_flow.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/taste.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'features_test.dart' show phone;
import 'layout_test.dart' show liftFirst, realFonts, sizes;
import 'link_flow_test.dart' show drawn, shopNet;
import 'shop_layout_test.dart' show bigEnough;
import 'shop_test.dart' show now;

void main() {
  late Directory tmp;
  setUpAll(realFonts);
  setUp(() => storeDir = tmp = Directory.systemTemp.createTempSync('ambara-like'));
  tearDown(() {
    storeDir = null;
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  Future<void> until(WidgetTester tester, Finder there) async {
    for (var i = 0; i < 160 && there.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(there, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
  }

  (ShopEngine, List<String>) shop() {
    final asked = <String>[];
    return (ShopEngine(ShopData(), client: shopNet(const [], asked), clock: () => now, save: (_) async {}), asked);
  }

  String what(WidgetTester tester) => tester.widget<TextField>(find.widgetWithText(TextField, 'e.g. white linen shirt')).controller!.text;

  testWidgets('+ → Find something like this: the photo gives the words, only Search sends them, the photo is gone', (tester) async {
    phone(tester, dp: const Size(400, 1600));
    final file = File('${tmp.path}/picked.png');
    await tester.runAsync(() async => file.writeAsBytesSync(await drawn(const Rect.fromLTRB(20, 24, 76, 104))));
    const picker = MethodChannel('plugins.flutter.io/image_picker');
    final messenger = tester.binding.defaultBinaryMessenger, picked = <Object?>[];
    messenger.setMockMethodCallHandler(picker, (c) async {
      if (c.method == 'pickImage') picked.add(c.arguments);
      return file.path;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(picker, null));
    final (engine, asked) = shop();
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: engine));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add a piece'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Find something like this'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a photo'));
    await until(tester, find.text('What is it?'));
    expect(picked, hasLength(1));
    await tester.tap(find.widgetWithText(ActionChip, 'Shirt'));
    await until(tester, find.text('Search'));
    expect(what(tester), 'Navy shirt');
    expect(asked, isEmpty, reason: 'nothing before Search');
    expect(await tester.runAsync(savedPhotos), isEmpty, reason: 'not kept with the owner’s photos');
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    expect(file.existsSync(), isFalse, reason: 'nor left behind');

    await tester.enterText(find.widgetWithText(TextField, 'e.g. white linen shirt'), 'navy linen shirt');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(asked, isNotEmpty);
    expect(engine.data.wants.single.words, 'navy linen shirt', reason: 'as the owner changed it');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a piece’s page has it: its own words, no photo asked; not with Shopping off', (tester) async {
    phone(tester, dp: const Size(400, 1600));
    final (engine, asked) = shop();
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: engine));
    await tester.pumpAndSettle();
    final g = await liftFirst(tester), look = readLook(g);
    await tester.ensureVisible(find.text('Find something like this'));
    await tester.tap(find.text('Find something like this'));
    await tester.pumpAndSettle();
    expect(what(tester), contains(look.type!));
    expect(asked, isEmpty);

    engine.data.shopping = false;
    await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: DayModel(stored: false), taste: TasteModel(stored: false), shop: engine));
    await tester.pumpAndSettle();
    await liftFirst(tester);
    expect(find.text('What goes with this?'), findsOneWidget);
    expect(find.text('Find something like this'), findsNothing);
  });

  testWidgets('the words of a piece: as chosen, else read from its photo', (tester) async {
    phone(tester);
    final photo = '${tmp.path}/own.png';
    await tester.runAsync(() async => File(photo).writeAsBytesSync(await drawn(const Rect.fromLTRB(20, 24, 76, 104))));
    late BuildContext at;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      at = context;
      return const Scaffold();
    })));
    expect(await wordsLike(at, piece: const RailGarment(id: 'a', name: 'My old favourite', image: 'x', type: 'Shirt', colour: 'Black', pattern: 'Striped')), 'Black striped shirt');
    expect(await wordsLike(at, piece: startingCloset()[kWatch]!.first), 'Black diver watch');
    final own = wordsLike(at, piece: RailGarment(id: 'b', name: 'Gift', image: photo));
    await until(tester, find.text('What is it?'));
    await tester.tap(find.widgetWithText(ActionChip, 'Polo'));
    for (var i = 0; i < 80 && find.byType(LikePage).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(await own, 'Navy polo');
    expect(File(photo).existsSync(), isTrue, reason: 'the piece’s own photo stays');
  });

  testWidgets('its screens fit every screen and text size', (tester) async {
    final photo = '${tmp.path}/own.png';
    await tester.runAsync(() async => File(photo).writeAsBytesSync(await drawn(const Rect.fromLTRB(20, 24, 76, 104))));
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        phone(tester, dp: dp, text: text);
        for (final page in [const Scaffold(body: SafeArea(child: LikeSheet())), LikePage(photo: photo)]) {
          await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$page at $dp, text x$text');
          bigEnough(tester, '$page at $dp, text x$text');
        }
      }
    }
  });
}
