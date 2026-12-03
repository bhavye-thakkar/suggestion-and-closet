// Order screenshots (S16): what shot.dart's rules make of the lines of text on an order or product page, and the flow in
// the app. Every page here is made up (no real store's page, no real person), laid out the way such pages usually are.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:closet_rail/closet_store.dart' show savedPhotos, storeDir;
import 'package:closet_rail/cutout.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/link_flow.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/rail.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/shot.dart';
import 'package:closet_rail/shot_flow.dart';
import 'package:closet_rail/taste.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'features_test.dart' show phone;
import 'layout_test.dart' show realFonts, sizes;
import 'link_flow_test.dart' show drawn, shopNet;
import 'shop_layout_test.dart' show bigEnough;
import 'shop_test.dart' show now;

/// A line at ([x], [y]), as wide as its letters, on a page 1080 wide.
ShotLine l(String text, double x, double y, {double h = 40}) => (text: text, box: Rect.fromLTWH(x, y, text.length * h * 0.5, h));

/// An order's details in the manner of Myntra: brand over a two-line name, beside its picture.
final myntraish = [
  l('ORDER DETAILS', 120, 120),
  l('Delivered', 60, 300),
  l('On Thu, 12 Nov', 60, 350),
  l('Highstreet Lane', 360, 520),
  l('Men Navy Blue Slim Fit Solid', 360, 570),
  l('Casual Shirt', 360, 620),
  l('Size: 40', 360, 690),
  l('Delivery Address', 60, 1000),
  l('Asha Verma | 9876543210', 60, 1060),
  l('12, Rose Villa Society, Satellite Road', 60, 1110),
  l('Ahmedabad, Gujarat - 380015', 60, 1160),
  l('Total Order Price', 60, 1400),
  l('₹1,099', 860, 1402),
  l('You saved ₹900 on this order', 60, 1460),
  l('Updates sent to: 9876543210, asha@example.com', 60, 1600),
  l('You may also like on Myntra', 60, 1800),
];

/// In the manner of Amazon: a long name over three lines, sold by, the price under it.
final amazonish = [
  l('Search Amazon.in', 120, 100),
  l('Order placed 3 November 2026', 40, 260),
  l('Order number 408-1234567-1234567', 40, 310),
  l('Delivered 5 November', 40, 420),
  l('Package was handed to resident', 40, 470),
  l("Sunfold Men's Cotton Regular", 360, 560),
  l('Fit Formal Shirt with Spread', 360, 608),
  l('Collar', 360, 656),
  l('Size: M, Colour: Light Blue', 360, 710),
  l('Sold by: Sunfold Retail Pvt Ltd', 360, 760),
  l('₹749.00', 360, 815),
  l('Buy it again', 400, 880),
  l('Payment method', 40, 1200),
  l('Visa ending in 4321', 40, 1250),
  l('Ship to', 40, 1350),
  l('Ravi Kumar', 40, 1400),
  l('Flat 12, Lake View Apartments', 40, 1450),
  l('Grand Total: ₹789.00', 40, 1700),
];

/// In the manner of Ajio: capitals for the brand, the MRP crossed out beside the price.
final ajioish = [
  l('AJIO', 60, 100),
  l('Order ID: FN1234567890', 60, 220),
  l('Shipped', 60, 280),
  l('NORTHBAY', 400, 420),
  l('Striped Crew-Neck T-shirt', 400, 470),
  l('Size: L | Qty: 1', 400, 520),
  l('Colour: Black', 400, 570),
  l('MRP ₹999 ₹499 (50% off)', 400, 620),
  l('Deliver to: Meera, 4th floor, Hill Road', 60, 900),
];

/// A product page in the manner of Flipkart: the name under a large picture, no size, "Men" in the middle.
final flipkartish = [
  l('Flipkart', 60, 60),
  l('Search for products', 160, 140),
  l('QUILLON Men Solid Casual Black', 40, 1300),
  l('Sneakers', 40, 1350),
  l('4.2 ★ 1,234 ratings', 40, 1420),
  l('56% off ₹2,999 ₹1,299', 40, 1480),
  l('Deliver to 560001', 40, 1600),
  l('Similar Men Shoes', 40, 1900),
];

void main() {
  late Directory tmp;
  setUpAll(realFonts);
  setUp(() => storeDir = tmp = Directory.systemTemp.createTempSync('ambara-shot'));
  tearDown(() {
    storeDir = null;
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('four made-up pages: the name, brand, size, colour and price, and nothing of the person', () {
    for (final (page, want) in [
      (myntraish, ('Men Navy Blue Slim Fit Solid Casual Shirt', 'Highstreet Lane', '40', 'Shirt', 'Navy', 1099, 'Myntra')),
      (amazonish, ("Men's Cotton Regular Fit Formal Shirt with Spread Collar", 'Sunfold', 'M', 'Shirt', 'Light blue', 749, 'Amazon')),
      (ajioish, ('Striped Crew-Neck T-shirt', 'NORTHBAY', 'L', 'T-shirt', 'Black', 499, 'Ajio')),
      (flipkartish, ('Men Solid Casual Black Sneakers', 'QUILLON', null, 'Sneakers', 'Black', 1299, 'Flipkart')),
    ]) {
      final r = readShot(page)!;
      expect((r.name, r.brand, r.size, r.look.type, r.look.colour, r.price, r.store), want);
      final all = '${r.name} ${r.brand} ${r.store}';
      for (final no in ['Asha', 'Ravi', 'Meera', '9876', 'Road', 'Flat', '4321', '@']) {
        expect(all, isNot(contains(no)));
      }
    }
    expect(readShot(myntraish)!.fit, 'Fitted');
    expect(readShot(ajioish)!.look.pattern, 'Striped');
    // in any order the reader gives them, and the first product of two
    expect(readShot(myntraish.reversed.toList())!.name, readShot(myntraish)!.name);
    final two = [...ajioish.take(8), l('Solid Regular Fit Chinos', 400, 1000), l('Size: 32', 400, 1050), l('₹899', 400, 1100)];
    expect(readShot(two)!.price, 499);
    expect(readShot([...two.skip(7)])!.look.type, 'Chinos');
    expect(readShot([for (final x in ajioish) x.text.contains('499') ? l('R499', 400, 620) : x])!.price, 499, reason: '₹ often comes as an R');
  });

  test('no product: a chat, a settings page, an address, a title alone, an empty photo', () {
    for (final page in [
      <ShotLine>[],
      [l('Did you like the shirt?', 60, 300), l('Yes! Meet at 7:30', 60, 400)],
      [l('Settings', 60, 100), l('Shopping', 60, 300), l('Find something to buy', 60, 380)],
      [l('Asha Verma', 60, 100), l('12, Shirt Wali Gali, Near Market, Jaipur 302001', 60, 150), l('₹499', 60, 200), l('Size: M', 60, 250)],
      [l('Blue Shirt', 60, 100)],
    ]) {
      expect(readShot(page), isNull);
    }
  });

  test('private lines', () {
    for (final s in [
      '98765 43210', '+91 9876543210', 'asha@example.com', 'Flat 12, Lake View', '3rd floor, Tower B', 'MG Road, Pune', 'Pune 411 001', 'Deliver to Asha',
      'UPI', 'Visa ending in 4321', 'XXXX 4321', 'Paid via card', 'Order 408123456789', 'OTP 1234', 'Cash on Delivery', 'Hello Asha', //
    ]) {
      expect(isPrivate(s), isTrue, reason: s);
    }
    for (final s in ['Men Colour Block Polo, Navy', 'Hi-Top Sneakers', 'Rs. 1,299', 'Size: 40', 'Street Style T-shirt', '₹12,499', 'Delivered on 12 Nov', 'House of Linen']) {
      expect(isPrivate(s), isFalse, reason: s);
    }
  });

  test('a whole product link is found; one cut short, or a store that isn’t read, is not', () {
    Uri? link(String s) => linkInShot([l('Hi', 0, 0), l(s, 0, 100)]);
    expect('${link('https://www.myntra.com/shirts/lane/a-shirt/12345678/buy')}', contains('12345678'));
    expect(link('myntra.com/shirts/lane/a-shirt/12345678/buy'), isNotNull, reason: 'as an address bar shows it');
    expect(link('myntra.com/shirts/lane/a-sh…'), isNull);
    expect(link('https://www.ajio.com/some-shirt/p/4600'), isNull);
    expect(link('example.com/shirts/12345678'), isNull);
  });

  /// A page [w] x [h] of [ground], with [things] drawn on it.
  Pix page(int w, int h, int ground, Map<Rect, int> things) {
    final p = Pix(w, h, Uint8List(w * h * 4));
    for (var k = 0; k < w * h; k++) {
      var c = ground;
      for (final MapEntry(key: r, value: v) in things.entries) {
        if (r.contains(Offset(k % w + 0.5, k ~/ w + 0.5))) c = v;
      }
      p.rgba.setAll(k * 4, [c >> 16 & 255, c >> 8 & 255, c & 255, 255]);
    }
    return p;
  }

  test('the product’s picture: beside its name on an order, over it on a product page, light and dark', () {
    Rect f(Rect r) => Rect.fromLTRB(r.left / 200, r.top / 440, r.right / 200, r.bottom / 440);
    bool near(Rect? a, Rect b) => a != null && [a.left - b.left, a.top - b.top, a.right - b.right, a.bottom - b.bottom].every((d) => d.abs() < 0.03);
    const thumb = Rect.fromLTRB(12, 90, 56, 150), name = Rect.fromLTRB(66, 95, 180, 118), banner = Rect.fromLTRB(0, 250, 200, 400);
    for (final (ground, card) in [(0xFFFFFF, 0xFFFFFF), (0xF5F5F6, 0xFFFFFF), (0x121212, 0x1E1E1E)]) {
      final order = page(200, 440, ground, {const Rect.fromLTRB(6, 80, 194, 220): card, thumb: 0x1E2850, name: 0x777777, banner: 0xC03020});
      expect(near(pictureIn(order, [f(name)], f(name)), f(thumb)), isTrue, reason: 'on $ground: ${pictureIn(order, [f(name)], f(name))}');
      const shirt = Rect.fromLTRB(50, 60, 150, 210), title = Rect.fromLTRB(8, 270, 150, 290);
      final product = page(200, 440, ground, {const Rect.fromLTRB(0, 40, 200, 240): 0xE4E2DD, shirt: 0x1E2850, title: 0x777777});
      expect(near(pictureIn(product, [f(title)], f(title)), f(shirt)), isTrue, reason: 'on $ground: ${pictureIn(product, [f(title)], f(title))}');
    }
    expect(pictureIn(page(200, 440, 0xFFFFFF, {name: 0x777777}), [f(name)], f(name)), isNull);
  });

  // ---- in the app ----------------------------------------------------------------------------------

  Future<void> until(WidgetTester tester, Finder there) async {
    for (var i = 0; i < 160 && there.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(there, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
  }

  /// The phone's text reader answers [text]; what is shared waits in [share].
  void device(WidgetTester tester, {required Object? Function() text, Map<String, Object?>? Function()? share}) {
    final messenger = tester.binding.defaultBinaryMessenger;
    const vision = MethodChannel('closet/vision'), files = MethodChannel('closet/files');
    messenger.setMockMethodCallHandler(vision, (c) async => c.method == 'text' ? text() : null);
    messenger.setMockMethodCallHandler(files, (c) async => c.method == 'shared' ? share?.call() : true);
    addTearDown(() {
      messenger.setMockMethodCallHandler(vision, null);
      messenger.setMockMethodCallHandler(files, null);
    });
  }

  /// [myntraish] at a quarter of its size, as the reader would send it, and its screenshot: the piece beside its name.
  final quarter = [
    for (final x in myntraish) [x.text, x.box.left ~/ 4, x.box.top ~/ 4, x.box.right ~/ 4, x.box.bottom ~/ 4],
  ];
  Future<Uint8List> screenshot() async {
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 270, 600), Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawRect(const Rect.fromLTRB(12, 120, 82, 215), Paint()..color = const Color(0xFFE1DACD));
    canvas.drawRect(const Rect.fromLTRB(24, 136, 70, 204), Paint()..color = const Color(0xFF1E2850));
    final image = await recorder.endRecording().toImage(270, 600);
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  }

  testWidgets('a shared order screenshot: filled in, every detail can be changed, its picture cut out, the page itself not kept', (tester) async {
    phone(tester, dp: const Size(400, 1400));
    final shot = (await tester.runAsync(screenshot))!, asked = <String>[];
    Map<String, Object?>? waiting = {'picture': shot, 'page': shot};
    Object? says = 'fetching';
    device(tester, text: () => says, share: () {
      final item = waiting;
      waiting = null;
      return item;
    });
    final shop = ShopEngine(ShopData(), client: shopNet(const [], asked), clock: () => now, save: (_) async {});
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: shop));
    await until(tester, find.text('The text reader is on its way.'));
    says = quarter;
    await tester.tap(find.text('Try again'));
    await until(tester, find.text('Review piece'));
    await until(tester, find.text('Save to wardrobe'));
    expect(find.text('Men Navy Blue Slim Fit Solid Casual Shirt'), findsOneWidget);
    for (final d in ['Brand Highstreet Lane', 'Size 40', 'Paid ₹1,099 at Myntra']) {
      expect(find.widgetWithText(InputChip, d), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Size 40'));
    await tester.tap(find.text('Size 40'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Size 40'), 'Size 42');
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Size 42'), findsOneWidget);
    for (var i = 0; i < 60 && find.text('Making your cut-out').evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(find.text('Save to wardrobe'));
    await tester.tap(find.text('Save to wardrobe'));
    for (var i = 0; i < 400 && find.byType(ClothingRail).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(seconds: 1));
    final g = tester.widget<ClothingRail>(find.byType(ClothingRail)).items.last;
    expect((g.name, g.type, g.colour, g.fit, g.link), ('Men Navy Blue Slim Fit Solid Casual Shirt', 'Shirt', 'Navy', 'Fitted', null));
    expect(g.details, ['Brand Highstreet Lane', 'Size 42', 'Paid ₹1,099 at Myntra']);
    expect(asked, isEmpty, reason: 'nothing leaves the phone');
    expect(await tester.runAsync(savedPhotos), isEmpty, reason: 'not among the photos');
    final kept = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(await File(photoPath(g)).readAsBytes());
      return (await codec.getNextFrame()).image;
    });
    expect(kept!.width, lessThan(100), reason: 'the product’s picture alone, without the address');
    for (final f in tmp.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.json'))) {
      expect(f.readAsStringSync(), isNot(anyOf(contains('9876543210'), contains('Asha'))));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screenshot without a product, or a phone without the reader, is an ordinary photo', (tester) async {
    phone(tester, dp: const Size(400, 1400));
    final shot = (await tester.runAsync(screenshot))!;
    Object? says = [
      ['Asha Verma', 10, 10, 90, 20]
    ];
    Map<String, Object?>? waiting = {'picture': shot, 'page': shot};
    device(tester, text: () => says, share: () {
      final item = waiting;
      waiting = null;
      return item;
    });
    final shop = ShopEngine(ShopData(), client: shopNet(const [], []), clock: () => now, save: (_) async {});
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: shop));
    await until(tester, find.text('Review piece'));
    expect(await tester.runAsync(savedPhotos), isEmpty, reason: 'shaped like a screen it may be an order: with the stores’ pictures, not among “How it looks”');
    expect(Directory('${tmp.path}/store').listSync(), hasLength(1));
    expect(find.byType(InputChip), findsNothing);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    says = 'missing';
    waiting = {'picture': shot, 'page': shot};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await until(tester, find.text('This phone has no text reader.'));
    expect(find.text('Try again'), findsNothing);
    await tester.tap(find.text('Go on without it'));
    await until(tester, find.text('Review piece'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a readable product link in it: the link flow takes over', (tester) async {
    phone(tester, dp: const Size(400, 1400));
    final shot = (await tester.runAsync(screenshot))!, asked = <String>[];
    Map<String, Object?>? waiting = {'picture': shot, 'page': shot};
    device(
        tester,
        text: () => [
              ['thehouseofrare.com/products/mink-mens-shirt-dark-grey', 10, 10, 250, 20],
              ...quarter,
            ],
        share: () {
          final item = waiting;
          waiting = null;
          return item;
        });
    final shop = ShopEngine(ShopData(), client: shopNet(const [], asked), clock: () => now, save: (_) async {});
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: shop));
    await until(tester, find.byType(LinkPage));
    expect(asked.first, contains('mink-mens-shirt-dark-grey'));
  });

  testWidgets('its page fits every screen and text size, in each state', (tester) async {
    final shot = (await tester.runAsync(() => drawn(const Rect.fromLTRB(20, 24, 76, 104))))!;
    Object? says = 'fetching';
    device(tester, text: () => says);
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        phone(tester, dp: dp, text: text);
        for (final state in ['fetching', 'missing']) {
          says = state;
          await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: ShotPage(picture: shot, page: shot)));
          expect(tester.takeException(), isNull, reason: 'reading at $dp, text x$text');
          await until(tester, find.text('Go on without it'));
          expect(tester.takeException(), isNull, reason: '$state at $dp, text x$text');
          bigEnough(tester, '$state at $dp, text x$text');
        }
      }
    }
  });
}

String photoPath(RailGarment g) => g.original ?? g.image;
