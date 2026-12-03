// Store accounts (S19): what Ambara takes from a page after the owner's tap, checked again here; the section in Settings,
// the note, the ticks; and the native part's hard rules, read from its source. Every page is made up. The script in the
// page has its own check: node test/store_reader_check.cjs. No store is asked for anything.
import 'dart:convert';
import 'dart:io';

import 'package:closet_rail/account.dart';
import 'package:closet_rail/account_flow.dart';
import 'package:closet_rail/closet_store.dart' show storeDir;
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/rail.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/shop_results.dart';
import 'package:closet_rail/taste.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'features_test.dart' show phone;
import 'layout_test.dart' show realFonts, sizes;
import 'link_flow_test.dart' show drawn;
import 'shop_layout_test.dart' show bigEnough;
import 'shop_test.dart' show now;

final myntra = kStoreAccounts.first;
const shirt = 'https://www.myntra.com/shirts/lane/lane-men-blue-shirt/12345678/buy', jeans = 'https://www.myntra.com/jeans/lane/lane-men-jeans/22345678/buy';
const picture = 'https://assets.myntassets.com/a.jpg';
Map<String, Object?> item(String link, [Map<String, Object?> more = const {}]) => {'link': link, 'picture': picture, 'name': 'Men Blue Shirt', 'brand': 'Lane', 'price': 1099, 'size': '40', ...more};
final two = jsonEncode([
  item(shirt, {'status': 'delivered', 'date': '12 Nov'}),
  item(jeans, {'name': 'Men Straight Fit Jeans', 'size': '32', 'price': 1499, 'status': 'arriving'}),
]);

void main() {
  late Directory tmp;
  setUpAll(realFonts);
  setUp(() => storeDir = tmp = Directory.systemTemp.createTempSync('ambara-account'));
  tearDown(() {
    storeDir = null;
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('the table’s product links are the ones link.dart reads; an order’s or account’s page is none', () {
    for (final a in kStoreAccounts) {
      expect([...kReadStores, ...kLinkStores], contains(a.store));
      expect(a.hosts.any(Uri.parse(a.start).host.endsWith), isTrue);
      expect(RegExp(kNeverRead).hasMatch(Uri.parse(a.start).path), isFalse, reason: 'its orders can be read');
    }
    final product = RegExp(myntra.product, caseSensitive: false);
    for (final path in ['/shirts/lane/lane-men-blue-shirt/12345678/buy', '/12345678', '/12345678/buy/', '/shirts', '/shirts/lane/123/buy', '/a/b/c']) {
      expect(product.hasMatch(path), linkTo(Uri.parse('https://www.myntra.com$path')).ask != null, reason: path);
      expect(product.firstMatch(path)?[1], product.hasMatch(path) ? '12345678' : null);
    }
    for (final path in ['/my/orders/123456789', '/my/order/123456789', '/order/123456789', '/user/123456789', '/checkout/123456789']) {
      expect(product.hasMatch(path), isFalse, reason: path);
    }
  });

  test('Amazon, Ajio, Nykaa Fashion and Tata CLiQ: their product links, their search pages, and never a request for a link', () {
    expect({for (final a in kStoreAccounts.skip(1)) a.store}, {...kLinkStores});
    final never = RegExp(kNeverRead, caseSensitive: false), want = Want(id: 'w', words: 'navy blue t-shirt', forWhom: 'men');
    for (final (store, link, key, picture) in [
      ('amazon', 'https://www.amazon.in/Lane-Regular-T-Shirt/dp/B0ABCD1234/ref=sr_1_1', 'amazon:B0ABCD1234', 'https://m.media-amazon.com/images/I/61abc._AC_UL320_.jpg'),
      ('ajio', 'https://www.ajio.com/lane-men-crew-neck-t-shirt/p/443068886_navy', 'ajio:443068886_navy', 'https://assets.ajio.com/a.jpg'),
      ('nykaa', 'https://www.nykaafashion.com/lane-men-navy-t-shirt/p/7550205', 'nykaa:7550205', 'https://adn-static1.nykaa.com/a.jpg'),
      ('tatacliq', 'https://www.tatacliq.com/lane-navy-t-shirt/p-mp000000028542445', 'tatacliq:mp000000028542445', 'https://img.tatacliq.com/a.jpg'),
    ]) {
      final a = kStoreAccounts.firstWhere((a) => a.store == store), search = storeLink(store, want);
      expect(a.hosts.any((h) => search.host.endsWith(h)), isTrue, reason: store);
      expect(never.hasMatch('${search.path}?${search.query}'), isFalse, reason: '$store: its results can be read');
      expect(RegExp(a.product).hasMatch(search.path), isFalse);
      final p = itemsFrom(a, jsonEncode([item(link, {'picture': picture})])).single.product;
      expect((p.store, p.key, p.image), (store, key, picture));
      expect(linkTo(Uri.parse(p.url)).ask, isNull, reason: 'Ambara never asks $store for it');
      expect(importedFrom(p).images, hasLength(1), reason: '$store: its picture can be fetched once it was bought');
      expect(itemsFrom(a, jsonEncode([item(shirt)])), isEmpty, reason: 'another store’s');
      expect(a.toJson()['agent'], store == 'amazon' ? 'Ambara/1.0 (personal wardrobe app) Agent/Ambara' : kShopAgent);
    }
  });

  test('no script runs on pages for signing in, the account’s security, addresses or paying', () {
    final never = RegExp(kNeverRead, caseSensitive: false);
    for (final s in ['/login', '/otplogin', '/Sign-In?x=1', '/forgot-password', '/reset_password', '/my/address', '/my/addresses', '/my/cards', '/checkout/payment', '/my/profile', '/verify-phone', '/register', '/my/personal-data-consent', '/wallet']) {
      expect(never.hasMatch(s), isTrue, reason: s);
    }
    for (final s in ['/my/orders', '/my/orders?page=2#x', '/wishlist', '/shirts/x/cartoon-print-shirt/12345678/buy', '/hotpants', '/my/order/details/1']) {
      expect(never.hasMatch(s), isFalse, reason: s);
    }
  });

  test('the items of a page: the fields kept, everything checked', () {
    final l = itemsFrom(myntra, two);
    expect([for (final i in l) (i.product.key, i.product.url, i.product.name, i.product.brand, i.product.price, i.product.image, i.size, i.arriving, i.date)], [
      ('myntra:12345678', shirt, 'Men Blue Shirt', 'Lane', 1099, picture, '40', false, '12 Nov'),
      ('myntra:22345678', jeans, 'Men Straight Fit Jeans', 'Lane', 1499, picture, '32', true, null),
    ]);
    for (final no in [null, '', 'null', '{}', '[1,"a",null,[]]', 'not json', '"${'x' * 100001}"', '[${List.filled(3, '{}').join(',')}]']) {
      expect(itemsFrom(myntra, no), isEmpty, reason: no == null || no.length > 40 ? null : no);
    }
    // only the store's own https product links
    for (final link in [
      'http://www.myntra.com/12345678', 'https://myntra.com.evil.example/12345678', 'https://evilmyntra.com/12345678', 'https://a:b@www.myntra.com/12345678', //
      'https://www.myntra.com:8443/12345678', 'javascript:alert(1)', 'https://www.myntra.com/my/orders/123456789', 'https://www.myntra.com/shirts', 'https://www.myntra.com/${'a' * 400}/12345678', //
    ]) {
      expect(itemsFrom(myntra, jsonEncode([item(link)])), isEmpty, reason: link);
    }
    // a wrong or a private field goes, the item stays; with no name left, the words of its address
    StoreItem one(Map<String, Object?> more) => itemsFrom(myntra, jsonEncode([item(shirt, more)])).single;
    for (final no in ['Asha, 12 Rose Society', '9876543210', 'asha@example.com', 'Paid via UPI', 'x' * 200, '', 5, null, ['a']]) {
      expect((one({'name': no}).product.name, one({'brand': no}).product.brand, one({'size': no}).size), ('lane men blue shirt', null, null), reason: '$no');
    }
    expect(one({'name': 'Men\u202e  Blue\n\tShirt\u0007'}).product.name, 'Men Blue Shirt');
    for (final no in ['https://evil.example/a.jpg', 'http://assets.myntassets.com/a.jpg', 'file:///data/a.jpg', 7]) {
      expect(one({'picture': no}).product.image, isNull);
    }
    for (final no in ['1099', -5, 0, 1e9, 10.5, null]) {
      expect((one({'price': no}).priced, one({'price': no}).product.price), (false, 0));
    }
    expect((one({'status': 'hacked'}).status, one({'date': 'tomorrow'}).date), (null, null));
    // 50 at most, the same product once
    expect(itemsFrom(myntra, jsonEncode([for (var i = 0; i < 80; i++) item('https://www.myntra.com/${10000000 + i}')])), hasLength(50));
    expect(itemsFrom(myntra, jsonEncode([item(shirt), item('$shirt?x=1')])), hasLength(1));
  });

  test('a wished-for item as a want', () {
    final w = wantFrom(itemsFrom(myntra, two).first, 'w1');
    expect((w.id, w.words, w.maxPrice, w.stores.single), ('w1', 'Lane Men Blue Shirt', 1099, 'myntra'));
    expect(wantFrom(itemsFrom(myntra, jsonEncode([item(shirt, {'name': 'Lane Men Shirt', 'price': null})])).single, 'w').words, 'Lane Men Shirt');
    expect(Want.fromJson(jsonDecode(jsonEncode(w.toJson())))?.words, w.words, reason: 'the kept type takes it');
  });

  test('the native part keeps its rules', () {
    String read(String f) => File('android/app/src/main/$f').readAsStringSync();
    final browser = read('kotlin/com/closet/closet_rail/StoreBrowserActivity.kt'), manifest = read('AndroidManifest.xml');
    expect('evaluateJavascript('.allMatches(browser), hasLength(1), reason: 'one look, in addFromHere');
    expect(browser, contains('if (asking || !canRead(url)) return'));
    for (final no in ['addJavascriptInterface', 'setDownloadListener(', 'loadUrl("javascript', 'onReceivedHttpAuthRequest', 'postMessage', 'performClick', 'scrollTo', 'saveFormData', 'autofill(', 'Log.']) {
      expect(browser, isNot(contains(no)));
    }
    for (final yes in [
      'setWebContentsDebuggingEnabled(false)', 'allowFileAccess = false', 'allowContentAccess = false', 'MIXED_CONTENT_NEVER_ALLOW', 'safeBrowsingEnabled = true', //
      'userAgentString = "\$userAgentString \${intent.getStringExtra("agent")}"', //
    ]) {
      expect(browser, contains(yes));
    }
    expect(myntra.toJson()['agent'], 'Ambara/1.0 (personal wardrobe app)');
    expect(RegExp(r'android:name="\.StoreBrowserActivity"[^>]*android:exported="false"').hasMatch(manifest), isTrue);
    expect(manifest, allOf(contains('fullBackupContent="@xml/backup_rules"'), contains('dataExtractionRules="@xml/data_extraction_rules"')));
    expect('path="app_webview"'.allMatches(read('res/xml/data_extraction_rules.xml')), hasLength(2), reason: 'neither the backup nor a new phone');
    expect(read('res/xml/backup_rules.xml'), allOf(contains('path="app_webview"'), contains('path="stores.xml"')));
  });

  // ---- on the screen -------------------------------------------------------------------------------

  /// The phone's store browser: [boxes] are there, and each opening gives the next of [pages] (then: closed).
  List<MethodCall> browser(WidgetTester tester, {Set<String>? boxes, List<(String, String)> pages = const []}) {
    const channel = MethodChannel('closet/stores');
    final messenger = tester.binding.defaultBinaryMessenger, calls = <MethodCall>[], there = boxes ?? <String>{}, next = [...pages];
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(c);
      if (c.method == 'boxes') return [...there];
      there.add((c.arguments as Map)['store'] as String);
      if (next.isEmpty) return null;
      final (items, url) = next.removeAt(0);
      return {'items': items, 'url': url};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return calls;
  }

  ShopEngine engine(ShopData data, [http.Client? client]) =>
      ShopEngine(data, client: client ?? MockClient((r) async => fail('asked ${r.url}')), clock: () => now, save: (_) async {});

  Future<void> section(WidgetTester tester, ShopEngine e, Future<bool> Function(StoreItem) add) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: ListView(children: [StoreAccounts(engine: e, onAdd: add)])))), child: const Text('in'))))));
    await tester.tap(find.text('in'));
    await tester.pumpAndSettle();
  }

  testWidgets('the note comes first; then the store, what was on its page, ticks, and pieces one after another', (tester) async {
    phone(tester);
    final calls = browser(tester, pages: [(two, 'https://www.myntra.com/my/orders?p=2'), (two, myntra.start)]), added = <StoreItem>[];
    await section(tester, engine(ShopData()), (i) async {
      added.add(i);
      return true;
    });
    await tester.tap(find.text('Sign in').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('forbid automatic reading'), findsOneWidget);
    expect(find.textContaining('Google sign-in doesn’t work'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'open'), isEmpty, reason: 'nothing opens without a yes');

    await tester.tap(find.text('Sign in').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Found 2 items'), findsOneWidget);
    expect(find.textContaining('Lane · Size 32 · ₹1,499 · On its way'), findsOneWidget);
    expect([for (final b in tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile))) b.value], [false, false], reason: 'the owner ticks');
    await tester.tap(find.text('Add pieces'));
    expect(added, isEmpty);

    await tester.tap(find.text('Back to Myntra'));
    await tester.pumpAndSettle();
    expect([for (final c in calls) if (c.method == 'open') (c.arguments as Map)['start']], [myntra.start, 'https://www.myntra.com/my/orders?p=2'], reason: 'where they were');
    for (final t in ['Men Blue Shirt', 'Men Straight Fit Jeans']) {
      await tester.tap(find.text(t));
      await tester.pump();
    }
    await tester.tap(find.text('Add 2 pieces'));
    await tester.pumpAndSettle();
    expect([for (final i in added) (i.product.id, i.arriving)], [('12345678', false), ('22345678', true)]);
    expect(find.text('in'), findsOneWidget, reason: 'home again');
  });

  testWidgets('leaving one piece keeps the rest ticked; a wishlist’s become wants; signed in once, no note', (tester) async {
    phone(tester);
    final data = ShopData(), calls = browser(tester, boxes: {'myntra'}, pages: [(two, 'https://www.myntra.com/wishlist')]);
    await section(tester, engine(data), (i) async => false);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Found 2 items'), findsOneWidget);
    expect(calls.where((c) => c.method == 'open'), hasLength(1));
    await tester.tap(find.text('Men Blue Shirt'));
    await tester.pump();
    await tester.tap(find.text('Add 1 piece'));
    await tester.pumpAndSettle();
    expect(find.text('Add 1 piece'), findsOneWidget, reason: 'it was left, so it is still there');
    expect(find.ancestor(of: find.text('Add to Wants'), matching: find.byType(FilledButton)), findsOneWidget);
    await tester.tap(find.text('Add to Wants'));
    await tester.pumpAndSettle();
    expect(data.wants.single.words, 'Lane Men Blue Shirt');
    expect(find.byType(CheckboxListTile), findsOneWidget);
    expect(find.text('Added to your wants'), findsOneWidget);
  });

  testWidgets('a want’s results: Ajio opens inside Ambara with its words, and what is shown from there is asked about and hung like the rest', (tester) async {
    phone(tester, dp: const Size(400, 1600));
    final ajio = [
      for (final (id, name, price) in const [('443068886_navy', 'Men Navy Crew-Neck T-shirt', 499), ('443068887_red', 'Men Red T-shirt', 399), ('443068888_navy', 'Men Navy Jeans', 899)])
        item('https://www.ajio.com/lane-$id/p/$id', {'name': name, 'price': price, 'picture': null, 'size': null}),
    ];
    final calls = browser(tester, boxes: {}, pages: [(jsonEncode(ajio), 'https://www.ajio.com/search/?text=x')]), links = <Uri>[];
    final e = engine(ShopData(), MockClient((r) async => http.Response('', 500)))..bought = (_, __, {owned = false}) {};
    final want = Want(id: 'w', words: 'navy t-shirt', size: 'M', forWhom: 'men', stores: {'ajio', 'amazon'});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ShopResults(engine: e, closet: const {}, want: want, openLink: links.add))));
    await tester.pumpAndSettle();
    expect(find.text('Open one, then tap Show these in Ambara:'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Ajio'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You don’t need to sign in'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final open = calls.singleWhere((c) => c.method == 'open').arguments as Map;
    expect((open['start'], open['browse']), ('${storeLink('ajio', want)}', true));
    expect(find.text('1 of the 3 from Ajio added below'), findsOneWidget, reason: 'a colour asked for is a colour shown');
    expect(find.text('Men Navy Crew-Neck T-shirt'), findsOneWidget);
    expect(find.text('Pick size M at Ajio'), findsOneWidget, reason: 'the page’s cards don’t say it');
    expect((await e.finds('w'))['ajio']!.products.single.price, 499, reason: 'kept with the want');
    await tester.tap(find.text('View on store'));
    await tester.pumpAndSettle();
    expect(links.single, Uri.parse('https://www.ajio.com/lane-443068886_navy/p/443068886_navy'));
    expect(e.data.went?.find.key, 'ajio:443068886_navy', reason: 'Did you buy it? on the way back');

    // Shopping off: the buttons go to the browser, as before
    links.clear();
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: Scaffold(body: ShopResults(engine: engine(ShopData()..shopping = false), closet: const {}, want: want, openLink: links.add))));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Ajio'));
    await tester.pumpAndSettle();
    expect(links.single, storeLink('ajio', want));
    expect(calls.where((c) => c.method == 'open'), hasLength(1));
  });

  testWidgets('not on this device: no section', (tester) async {
    phone(tester);
    await section(tester, engine(ShopData()), (_) async => true);
    expect(find.text('Your store accounts'), findsNothing);
  });

  testWidgets('in the app: Settings → Myntra → a delivered shirt, built as a pasted link; its page isn’t asked for while Myntra is off', (tester) async {
    phone(tester, dp: const Size(400, 1600));
    final shot = (await tester.runAsync(() => drawn(const Rect.fromLTRB(20, 24, 76, 104))))!, asked = <String>[];
    browser(tester, boxes: {'myntra'}, pages: [(two, myntra.start)]);
    final net = MockClient((r) async {
      asked.add('${r.url}');
      return http.Response.bytes(r.url.host.endsWith('myntassets.com') ? shot : Uint8List(0), r.url.host.endsWith('myntassets.com') ? 200 : 500);
    });
    Future<void> until(Finder there) async {
      for (var i = 0; i < 160 && there.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(there, findsWidgets); // a message is on every page that is open
      await tester.pump(const Duration(milliseconds: 600));
    }

    await tester.pumpWidget(ClosetApp(day: DayModel(stored: false), taste: TasteModel(stored: false), shop: engine(ShopData()..on = {}, net)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.bySemanticsLabel('Open Myntra'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Open Myntra'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Men Blue Shirt'));
    await tester.pump();
    await tester.tap(find.text('Add 1 piece'));
    // no question and no other tap: it is cut out and hung (ADR-51)
    await until(find.text('Added to your wardrobe'));
    expect(asked, [picture], reason: 'the picture the page showed, and nothing of Myntra’s');
    await until(find.byType(ClothingRail));
    final RailGarment g = tester.widget<ClothingRail>(find.byType(ClothingRail)).items.last;
    expect((g.name, g.link, g.status ?? 'available', g.description), ('Men Blue Shirt', shirt, 'available', 'Lane, from Myntra'));
    expect(g.details, ['Size 40', 'Paid ₹1,099 at Myntra'], reason: 'the order said it');
    expect(tester.takeException(), isNull);
  });

  testWidgets('its screens fit every screen and text size', (tester) async {
    browser(tester, boxes: {});
    final e = engine(ShopData());
    final long = itemsFrom(myntra, jsonEncode([item(shirt, {'name': 'Men Navy Blue Slim Fit Striped Cotton Casual Shirt With A Very Long Name', 'status': 'out for delivery', 'date': '12 November 2026'}), item(jeans)]));
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        phone(tester, dp: dp, text: text);
        for (final (name, page) in [
          ('section', Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: StoreAccounts(engine: e, onAdd: (_) async => true)))),
          ('note', const Scaffold(body: SafeArea(child: StoreNote(store: 'Myntra')))),
          ('note for a search', const Scaffold(body: SafeArea(child: StoreNote(store: 'Nykaa Fashion', browse: true)))),
          ('items', StoreItemsPage(account: myntra, items: long, url: myntra.start, engine: e, onAdd: (_) async => true)),
          ('none', StoreItemsPage(account: myntra, items: const [], url: myntra.start, engine: e, onAdd: (_) async => true)),
        ]) {
          await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
          await tester.pumpAndSettle();
          if (name == 'items') {
            await tester.tap(find.byType(CheckboxListTile).first);
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull, reason: '$name at $dp, text x$text');
          bigEnough(tester, '$name at $dp, text x$text');
        }
      }
    }
  });
}
