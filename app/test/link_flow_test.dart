// A piece from a product's link, in the app itself: Paste a link, "Which photo is which?", the review filled in, the
// back and side kept with one crop; a bought item and It's here; the duplicate question; what another app shares; and the
// wants under the rail. The stores are recorded answers, their pictures are drawn here, the models are not there.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:closet_rail/catalog.dart' show startingCloset;
import 'package:closet_rail/closet_store.dart' show storeDir;
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/link_flow.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/piece_detail.dart';
import 'package:closet_rail/rail.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/shop_results.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/taste.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'features_test.dart' show phone;
import 'layout_test.dart' show realFonts;
import 'link_test.dart' show flipkart, rare, recorded;
import 'shop_test.dart' show fixtures, now, read, storeOf;

/// A drawn product photo: a navy block on a pale floor, [box] of it.
Future<Uint8List> drawn(Rect box, {int w = 96, int h = 128}) async {
  final rgba = Uint8List.fromList([
    for (var k = 0; k < w * h; k++) ...box.contains(Offset(k % w + 0.5, k ~/ w + 0.5)) ? [30, 40, 80, 255] : [225, 218, 205, 255],
  ]);
  final made = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, made.complete);
  return (await (await made.future).toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

/// A front, a taller back, a narrower side, and one more.
Future<List<Uint8List>> drawnShots() async => [
      for (final r in const [Rect.fromLTRB(20, 24, 76, 104), Rect.fromLTRB(20, 18, 76, 110), Rect.fromLTRB(34, 24, 62, 104), Rect.fromLTRB(10, 10, 86, 60)])
        await drawn(r),
    ];

/// Product pages, searches and pictures as the recorded stores answer them; every address asked for lands in [asked].
MockClient shopNet(List<Uint8List> shots, List<String> asked) {
  var next = 0;
  return MockClient((r) async {
    asked.add('${r.url}');
    expect(r.headers['User-Agent'], kShopAgent);
    final u = r.url;
    if (u.host == 'cdn.shopify.com' || u.host.endsWith('flixcart.com')) return http.Response.bytes(shots[next++ % shots.length], 200);
    if (u.path.endsWith('.js') || u.path.contains('/p/itm')) return recorded(u);
    final s = storeOf(u);
    return s == null ? http.Response('', 404) : http.Response.bytes(utf8.encode(read(fixtures[s == 'zara' && u.path.endsWith('/categories') ? 'zara-categories' : servedBy(s)]!)), 200);
  });
}

void main() {
  late Directory tmp;
  setUpAll(realFonts); // (the tests' own letters are so wide that the pills shrink and a piece's header runs over)
  setUp(() => storeDir = tmp = Directory.systemTemp.createTempSync('ambara-link'));
  tearDown(() {
    storeDir = null;
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {} // a write still under way
  });

  /// The phone's clipboard and share menu: [copied] is on the first; what [share] returns waits in the second.
  void device(WidgetTester tester, {String? copied, Map<String, Object?>? Function()? share, List<MethodCall>? files}) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (c) async => c.method == 'Clipboard.getData' && copied != null ? {'text': copied} : null);
    messenger.setMockMethodCallHandler(const MethodChannel('closet/files'), (c) async {
      files?.add(c);
      return c.method == 'shared' ? share?.call() : true;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      messenger.setMockMethodCallHandler(const MethodChannel('closet/files'), null);
    });
  }

  /// Files, pictures and cut-outs are off the fake clock: real time and frames in turns.
  Future<void> until(WidgetTester tester, Finder there) async {
    for (var i = 0; i < 160 && there.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(there, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600)); // the page it is on has come in
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(f);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  /// "Which photo is which?": the second is the back, the third the side. Then the review, saved.
  Future<void> strip(WidgetTester tester) async {
    await until(tester, find.text('Which photo is which?'));
    expect(find.bySemanticsLabel('Photo 1: Front'), findsOneWidget, reason: 'the guess');
    expect(find.bySemanticsLabel('Photo 2: Skip'), findsOneWidget, reason: 'no model here, so no guess: the owner says');
    await tap(tester, find.bySemanticsLabel('Photo 2: Skip'));
    await tap(tester, find.bySemanticsLabel('Photo 3: Skip'));
    expect(find.bySemanticsLabel('Photo 2: Back'), findsOneWidget);
    expect(find.bySemanticsLabel('Photo 3: Side'), findsOneWidget);
    final drawn = find.byWidgetPredicate((w) => w is RawImage && w.image != null);
    for (var i = 0; i < 40 && drawn.evaluate().length < kStorePictures; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(drawn, findsNWidgets(kStorePictures), reason: 'the photos themselves show');
    await tap(tester, find.text('Use these'));
  }

  Future<void> save(WidgetTester tester) async {
    await tester.drag(find.byType(ListView), const Offset(0, 3000));
    await until(tester, find.text('Its side is cut out too, for the 360°.'));
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pump();
    await tap(tester, find.text('Save to wardrobe'));
    await until(tester, find.byType(ClothingRail));
  }

  List<RailGarment> hung(WidgetTester tester) => tester.widget<ClothingRail>(find.byType(ClothingRail, skipOffstage: false)).items; // (also under a piece's page)

  testWidgets('Paste a link: the copied link is read, the photos named, the review filled in, all three views kept', (tester) async {
    phone(tester);
    final shots = (await tester.runAsync(drawnShots))!, asked = <String>[];
    device(tester, copied: 'Look at this $rare?utm_source=share');
    final shop = ShopEngine(ShopData(), client: shopNet(shots, asked), clock: () => now, save: (_) async {});
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: shop));
    await tester.pumpAndSettle();
    await tap(tester, find.bySemanticsLabel('Add a piece'));
    await tap(tester, find.text('Add a piece'));
    await tap(tester, find.text('Paste a link'));
    await strip(tester);
    expect(asked, hasLength(1 + kStorePictures), reason: 'its page and six pictures');

    await until(tester, find.text('Which size?'));
    await tap(tester, find.text('M-40'));
    await until(tester, find.text('Review piece'));
    await until(tester, find.text('Its back is cut out too, for the 360°.'));
    for (final words in ['Shirt', 'Green', 'Printed', 'Regular', 'Size M-40', 'Paid ₹1,847 at Rare Rabbit']) {
      await tester.scrollUntilVisible(find.text(words), 120, scrollable: find.byType(Scrollable).first);
      expect(find.text(words), findsOneWidget, reason: words);
    }
    await save(tester);

    final g = hung(tester).last;
    expect(g.name, startsWith('Men’s Paintt Green'.replaceAll('’', "'")));
    expect(g.description, 'From Rare Rabbit');
    expect(g.details, ['Size M-40', 'Paid ₹1,847 at Rare Rabbit']);
    expect([g.link, g.type, g.colour, g.pattern, g.fit, g.status, g.cutout], [rare, 'Shirt', 'Green', 'Printed', 'Regular', null, true]);
    String folder(String? p) => File(p!).parent.path.split(RegExp(r'[/\\]')).last;
    expect([for (final p in [g.image, g.backImage, g.sideImage, g.original]) folder(p)], ['cutouts', 'cutouts', 'cutouts', 'store']);
    final sizes = (await tester.runAsync(() async => {
          for (final p in [g.image, g.backImage, g.sideImage])
            await ui.ImageDescriptor.encoded(await ui.ImmutableBuffer.fromUint8List(File(p!).readAsBytesSync())).then((d) => Size(d.width.toDouble(), d.height.toDouble())),
        }))!;
    expect(sizes, hasLength(1), reason: 'one shared crop, so the 360° turns one size: $sizes');

    // the same link again: "You added this on …"; No more is asked of the store before the answer
    final sent = asked.length;
    await tester.pump(const Duration(seconds: 5)); // the last message has gone
    await tap(tester, find.bySemanticsLabel('Add a piece'));
    await tap(tester, find.text('Add a piece'));
    await tap(tester, find.text('Paste a link'));
    expect(find.text('You added this on ${addedOn(g)}.'), findsOneWidget);
    expect(find.text('Add another?'), findsOneWidget);
    await tap(tester, find.text('Open it'));
    await tester.pumpAndSettle();
    expect(tester.widget<PieceDetail>(find.byType(PieceDetail)).items[tester.widget<PieceDetail>(find.byType(PieceDetail)).index].id, g.id);
    expect(find.text('View on store'), findsOneWidget);
    expect(asked, hasLength(sent));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a store Ambara doesn’t read: nothing is sent, and a screenshot is offered', (tester) async {
    phone(tester);
    final asked = <String>[];
    final shop = ShopEngine(ShopData()..on = {}, client: shopNet(const [], asked), clock: () => now, save: (_) async {});
    for (final (link, says) in const [
      ('https://www.ajio.com/some-shirt/p/4600', 'Ambara can’t read Ajio.'),
      ('https://www2.hm.com/en_in/productpage.1234567001.html', 'Ambara can’t read H&M.'),
      ('https://shop.example.com/a', 'Ambara can’t read shop.example.com.'),
      (flipkart, 'Flipkart is switched off in Settings.'),
      ('https://www.myntra.com/linen-shirt', 'Ambara can’t read this Myntra link.'),
    ]) {
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: LinkPage(engine: shop, link: Uri.parse(link))));
      await tester.pumpAndSettle();
      expect(find.text(says), findsOneWidget);
      expect(find.text('Share a screenshot of the product instead.'), findsOneWidget);
      expect(find.text('Choose a screenshot'), findsOneWidget);
    }
    expect(asked, isEmpty);
  });

  testWidgets('a Shopify shop that is searched only: a bought item is built from what is known, not after a no today; a pasted link gets the screenshot', (tester) async {
    phone(tester);
    final shots = (await tester.runAsync(drawnShots))!, asked = <String>[], data = ShopData();
    final shop = ShopEngine(data, client: shopNet(shots, asked), clock: () => now, save: (_) async {});
    const bear = 'shopify:thebearhouse.com', url = 'https://thebearhouse.com/products/plosh', picture = 'https://cdn.shopify.com/s/files/1/a.jpg';
    const found = Product(store: bear, id: 'plosh', name: 'Yellow Casual Shirt', url: url, price: 1497, image: picture, sizes: ['M'], sizesInStock: true);
    LinkPick? pick;
    Future<void> open(Product? bought) async {
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: Builder(
              builder: (context) => TextButton(
                  onPressed: () async => pick = await Navigator.of(context).push<LinkPick>(MaterialPageRoute(builder: (_) => LinkPage(engine: shop, link: Uri.parse(url), bought: bought))),
                  child: const Text('go')))));
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    await open(found);
    for (var i = 0; i < 160 && pick == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect((pick!.auto, pick!.got!.name, pick!.front.contains('store')), (true, 'Yellow Casual Shirt', true), reason: 'nobody had to say which photo it is');
    expect(asked, ['$picture?height=1024'], reason: 'its one picture; never its page');

    await open(null);
    await tester.pumpAndSettle();
    expect(find.text('Ambara can’t read The Bear House.'), findsOneWidget);
    expect(find.text('Choose a screenshot'), findsOneWidget);

    data.blockedUntil[bear] = nextMidnight(now);
    await open(found);
    await tester.pumpAndSettle();
    expect(find.text('The Bear House didn’t want to be read today. Ambara leaves it alone until tomorrow.'), findsOneWidget);
    expect(find.text('Choose a screenshot'), findsOneWidget);
    expect(asked, hasLength(1), reason: 'nothing more is asked');
  });

  testWidgets('a find that was bought: asked once, on the way back from its shop; made and hung by itself, On its way (never styled), then It’s here', (tester) async {
    phone(tester, dp: const Size(400, 900));
    final shots = (await tester.runAsync(drawnShots))!, asked = <String>[], opened = <MethodCall>[], saves = <String>[];
    device(tester, files: opened);
    const shirt = Product(store: kRareRabbit, id: 'x', name: 'A shirt', url: rare, price: 1999, sizes: ['M-40', 'L-42'], sizesInStock: true, buy: {'M-40': '1', 'L-42': '2'});
    final want = Want(id: 'w', words: 'shirt', size: 'M', stores: {kRareRabbit}, lastChecked: now);
    final shop = ShopEngine(ShopData(wants: [want]), client: shopNet(shots, asked), clock: () => now, save: (d) async => saves.add(d.encode()));
    await shop.keepFinds('w', const [StoreAnswer(kRareRabbit, ShopOutcome.found, [shirt])]);
    Future<void> start() async {
      await tester.pumpWidget(ClosetApp(
          key: UniqueKey(), day: DayModel(stored: false), taste: TasteModel(stored: false), shop: shop, saved: {for (final c in startingCloset().keys) c: [if (c == kTop) startingCloset()[kTop]!.first]}));
      await tester.pumpAndSettle();
    }

    Future<void> back() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> results() async {
      openShopResults(tester.element(find.byType(ClothingRail)), engine: shop, closet: startingCloset(), want: want, openLink: (u) => opened.add(MethodCall('$u')));
      for (var i = 0; i < 40 && find.text('View on store').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await start();
    await results();
    expect(find.text('Did you buy it?'), findsNothing);
    await back();
    expect(find.text('Did you buy it?'), findsNothing, reason: 'no shop was opened');
    await tap(tester, find.text('View on store'));
    expect(find.text('Did you buy it?'), findsNothing, reason: 'not before the way back');
    final went = ShopData.decode(saves.last).went!;
    expect((went.want, went.find.url, went.size), ('w', rare, 'M-40'), reason: 'on the disk: Android may close Ambara meanwhile');
    await back();
    expect(find.text('Did you buy it?'), findsOneWidget);
    expect(find.text('A shirt · M-40'), findsOneWidget);
    await tap(tester, find.text('Not yet'));
    await back();
    expect(find.text('Did you buy it?'), findsNothing, reason: 'asked once');
    expect(ShopData.decode(saves.last).went, isNull);

    await tap(tester, find.text('Order now · COD'));
    await start(); // closed meanwhile: the page is gone, what was kept isn't
    await results();
    asked.clear();
    await tap(tester, find.text('Yes, hang it'));
    for (var i = 0; i < 300 && find.textContaining('On its way, and on your rail.').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.byType(ShopResults), findsNothing);
    expect(find.text('Undo'), findsOneWidget);
    expect(asked, hasLength(1 + kStorePictures), reason: 'its page and six pictures, once');

    var g = hung(tester).last;
    expect((hung(tester).length, g.status, g.cutout, g.link), (2, 'arriving', true, rare));
    expect(g.details, ['Size M-40', 'Paid ₹1,999 at Rare Rabbit']);
    expect(offered(g), isFalse, reason: 'not here yet: no look has it');
    final piece = find.bySemanticsLabel(RegExp('^${RegExp.escape(g.name)}'));
    for (var i = 0; i < 160 && piece.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25))); // its picture comes off the fake clock
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 2 && find.byType(PieceDetail).evaluate().isEmpty; i++) {
      await tester.tap(piece.first); // (the name under the rail carries the same label) one tap turns it, the next opens it
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('On its way'), findsOneWidget);
    await tap(tester, find.text('It’s here'));
    expect(find.text('It’s here'), findsNothing);
    expect(find.text('Available'), findsOneWidget, reason: 'the usual places a piece can be');
    g = hung(tester).last;
    expect(g.status, 'available');
    expect(offered(g), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Already owned on a find: made and hung by itself, here already and with no price; Undo takes it off', (tester) async {
    phone(tester, dp: const Size(400, 900));
    final shots = (await tester.runAsync(drawnShots))!, asked = <String>[];
    device(tester);
    const shirt = Product(store: kRareRabbit, id: 'x', name: 'A shirt', url: rare, price: 1999, sizes: ['M-40'], sizesInStock: true, buy: {'M-40': '1'});
    final want = Want(id: 'w', words: 'shirt', size: 'M', stores: {kRareRabbit}, lastChecked: now);
    final shop = ShopEngine(ShopData(wants: [want]), client: shopNet(shots, asked), clock: () => now, save: (_) async {});
    await shop.keepFinds('w', const [StoreAnswer(kRareRabbit, ShopOutcome.found, [shirt])]);
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: shop, saved: {for (final c in startingCloset().keys) c: []}));
    await tester.pumpAndSettle();
    openShopResults(tester.element(find.byType(ClothingRail)), engine: shop, closet: startingCloset(), want: want, openLink: (_) => fail('no shop is opened'));
    for (var i = 0; i < 40 && find.text('Already owned').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    asked.clear();
    await tap(tester, find.text('Already owned'));
    for (var i = 0; i < 300 && find.text('Added to your wardrobe').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.byType(ShopResults), findsNothing);
    expect(asked, hasLength(1 + kStorePictures), reason: 'as a bought one: its page and six pictures, once');
    final g = hung(tester).single;
    expect((g.available, g.cutout, g.link), (true, true, rare));
    expect(g.details, ['Size M-40'], reason: 'today’s price is not what was paid');
    expect(offered(g), isTrue, reason: 'looks can have it at once');
    await tap(tester, find.text('Undo'));
    expect(hung(tester), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what another app shares is taken at the start and on the way back; the menu follows the Shopping switch', (tester) async {
    phone(tester);
    final shots = (await tester.runAsync(drawnShots))!, asked = <String>[], files = <MethodCall>[];
    Map<String, Object?>? waiting = {'text': 'Look: https://www.ajio.com/some-shirt/p/4600'};
    device(tester, files: files, share: () {
      final item = waiting;
      waiting = null; // given once
      return item;
    });
    final shop = ShopEngine(ShopData(), client: shopNet(shots, asked), clock: () => now, save: (_) async {});
    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: shop));
    await tester.pumpAndSettle();
    expect(find.text('Ambara can’t read Ajio.'), findsOneWidget, reason: 'a link: the same reading page');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    Future<void> back() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    }

    waiting = {'text': 'just words'};
    await back();
    await tester.pumpAndSettle();
    expect(find.text('No link or picture in what was shared.'), findsOneWidget);
    waiting = {'picture': shots.first};
    await back();
    await until(tester, find.text('Review piece'));
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    await back(); // nothing waits
    await tester.pumpAndSettle();
    expect(find.byType(ClothingRail), findsOneWidget);

    files.clear();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    final shopping = find.widgetWithText(SwitchListTile, 'Shopping');
    await tester.ensureVisible(shopping);
    await tester.pumpAndSettle();
    await tester.tap(shopping);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect([for (final c in files) if (c.method == 'shareIn') (c.arguments as Map)['on']], [false]);
    expect(asked, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what a re-check found is marked New and comes first; looking at it makes it old', (tester) async {
    phone(tester, dp: const Size(400, 9000));
    final data = ShopData(wants: [
      Want(id: 'w', words: 'linen shirt', stores: {kRareRabbit}, lastChecked: now, shown: {'x'}, fresh: {'$kRareRabbit:mink-mens-shirt-dark-grey'}),
    ]);
    final shop = ShopEngine(data, client: shopNet(const [], []), clock: () => now, save: (_) async {});
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: ShopResults(engine: shop, closet: const {}, want: data.wants.single, openLink: (_) {}))));
    await tester.pumpAndSettle();
    expect(find.text('New'), findsOneWidget);
    double top(String id) => tester.getTopLeft(find.byKey(ValueKey('$kRareRabbit:$id'))).dy;
    expect(top('mink-mens-shirt-dark-grey'), lessThan(top('lots-mens-shirt-white')), reason: 'the new one is the first card');
    expect(data.wants.single.fresh, isEmpty);
    expect(data.wants.single.shown, contains('$kRareRabbit:mink-mens-shirt-dark-grey'));
    expect(find.text('New'), findsOneWidget, reason: 'still marked while its results are open');
  });

  testWidgets('All has the wants under the rail: the same rows as the pill, or only the button; the rail stays as it was', (tester) async {
    phone(tester);
    device(tester);
    Future<Rect> rail(List<Want> wants, {bool shopping = true}) async {
      final shop = ShopEngine(ShopData(wants: wants, shopping: shopping), client: MockClient((_) async => http.Response('', 500)), clock: () => now, save: (_) async {});
      await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: DayModel(stored: false), taste: TasteModel(stored: false), shop: shop));
      await tester.pumpAndSettle();
      return tester.getRect(find.byType(ClothingRail));
    }

    final off = await rail(const [], shopping: false);
    expect(find.text('Find something to buy'), findsNothing, reason: 'Shopping off, and no wants');
    expect(await rail(const []), off);
    expect(find.text('Find something to buy'), findsOneWidget);
    expect(find.text('Nothing on your list'), findsNothing, reason: 'that page is the pill’s');
    final wants = [
      Want(id: 'a', words: 'linen shirt', maxPrice: 1500, size: 'M', lastChecked: now.subtract(const Duration(hours: 2)), count: 23, shown: {'hm:1'}, fresh: {'hm:2', 'hm:3'}),
      Want(id: 'b', words: 'rain boots', lastChecked: now, count: 4),
    ];
    expect(await rail(wants), off, reason: 'no wants, two wants: the same rail in the same place');
    expect(find.text('linen shirt · up to ₹1,500 · M'), findsOneWidget);
    expect(find.text('23 last time · 2 new · checked 2 h ago'), findsOneWidget);
    final button = find.ancestor(of: find.text('Find something to buy'), matching: find.bySubtype<OutlinedButton>());
    expect(tester.getSize(button).width, lessThan(260), reason: 'as wide as its words');
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));

    // a swipe along the rail still turns the rail, and one up brings the last of the wants clear of the bar
    await tester.drag(find.byType(ClothingRail), const Offset(-90, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(ClothingRail)), off, reason: 'a sideways swipe scrolls nothing');
    await tester.drag(find.byType(ClothingRail), const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(tester.getRect(button).bottom, lessThan(tester.getRect(find.bySemanticsLabel('Add a piece')).top), reason: 'clear of the bar');
    await tester.tap(find.byTooltip('Delete rain boots'));
    await tester.pumpAndSettle();
    expect(find.text('rain boots'), findsNothing);
    await tester.tap(find.textContaining('linen shirt'));
    await tester.pumpAndSettle();
    expect(find.byType(ShopResults), findsOneWidget, reason: 'searched again');
    expect(tester.takeException(), isNull);
  });
}
