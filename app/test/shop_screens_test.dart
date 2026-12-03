// The shopping screens on their own: the want form, results as each store answers (order and chips), a store
// that says no, links, the Wants list and the Shopping switches. A fake network answers like the recorded stores
// (test/shop_fixtures); docs/shopping/WIRING.md says where the screens sit in the app.
import 'dart:async';
import 'dart:convert';

import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/shop_results.dart';
import 'package:closet_rail/shop_settings.dart';
import 'package:closet_rail/shop_sheet.dart';
import 'package:closet_rail/wants_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'shop_test.dart' show allowed, fixtures, now, read, storeOf;

/// Answers like the recorded stores; [say] gives a store another status and body, [hold] keeps it waiting.
MockClient net(List<http.Request> asked, {Map<String, (int, String)> say = const {}, Map<String, Completer<void>> hold = const {}}) =>
    MockClient((r) async {
      asked.add(r);
      final s = storeOf(r.url);
      if (s == null) return http.Response('', 404);
      await hold[s]?.future;
      if (say[s] case (final status, final body)) return http.Response(body, status);
      return http.Response.bytes(utf8.encode(read(fixtures[s == 'zara' && r.url.path.endsWith('/categories') ? 'zara-categories' : servedBy(s)]!)), 200);
    });

/// An engine on the fake network whose saves land in [saves] (wants.json's text), at the cases' own time.
ShopEngine shopWith(
        {ShopData? data,
        List<http.Request>? asked,
        List<String>? saves,
        Map<String, (int, String)> say = const {},
        Map<String, Completer<void>> hold = const {}}) =>
    ShopEngine(data ?? ShopData(), client: net(asked ?? [], say: say, hold: hold), clock: () => now, save: (d) async => saves?.add(d.encode()));

/// Data with Zara's category list from this morning, so Zara answers with products.
ShopData withZara() => ShopData()..zara = (at: now, list: readZaraCategories(read(fixtures['zara-categories']!)));

Widget app(Widget child) => MaterialApp(home: Scaffold(body: child));

void phone(WidgetTester tester, {Size dp = const Size(360, 800)}) {
  tester.view.physicalSize = dp * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

final linen = Want(id: 'w', words: 'linen shirt', maxPrice: 2000, size: 'M', forWhom: 'men');

/// The Shopify shops a shirt for men is searched in.
final shirtShops = {for (final s in storesFor(linen)) if (s.startsWith('shopify:')) s};

/// The brands searched at Myntra that have shirts.
final brands = {for (final s in storesFor(linen)) if (kAtMyntra.containsKey(s)) s};

void main() {
  testWidgets('the want form: words, price, size, for whom and stores; Search shows the results and keeps the want', (tester) async {
    phone(tester, dp: const Size(400, 9000)); // the results' last line built too
    final asked = <http.Request>[], saved = <Want>[], saves = <String>[], links = <Uri>[], shop = shopWith(asked: asked, saves: saves);
    await tester.pumpWidget(app(Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () => openFindSheet(context, engine: shop, closet: startingCloset(), openLink: links.add, onSaved: saved.add, forWhom: 'men'),
          child: const Text('go'),
        ),
      ),
    )));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Find something to buy'), findsOneWidget);
    for (final s in ['Rare Rabbit', 'Vahro', 'Bonkers Corner', 'Myntra', 'H&M', 'Uniqlo', 'Zara', 'Flipkart']) {
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, s)).selected, isTrue, reason: s);
    }
    const others = ['Amazon', 'Ajio', 'Nykaa Fashion', 'Tata CLiQ', 'Bewakoof', 'The Souled Store', 'Mango', 'Snitch', 'Nike', 'Adidas', 'Under Armour', 'Bershka', 'Marks & Spencer'];
    for (final s in others) {
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, s)).selected, isTrue, reason: 'picked like Zara: $s');
    }
    expect(find.widgetWithIcon(OutlinedButton, Icons.north_east_rounded), findsNothing, reason: 'nothing is left to open in the browser');
    await tester.enterText(find.widgetWithText(TextField, 'e.g. white linen shirt'), 'black watch');
    await tester.pump();
    expect(find.widgetWithText(FilterChip, 'Timex'), findsOneWidget, reason: 'the stores follow the words');
    expect(find.widgetWithText(FilterChip, 'Vahro'), findsNothing, reason: 'a shirt shop sells no watch');
    for (final s in ['Titan', 'Fastrack', 'Fossil', 'Casio']) {
      expect(find.widgetWithText(FilterChip, s), findsOneWidget, reason: s);
    }
    expect(find.text('Any size'), findsNothing, reason: 'a watch has no size');
    await tester.enterText(find.widgetWithText(TextField, 'e.g. white linen shirt'), 'running shoes');
    await tester.pump();
    await tester.tap(find.text('Any size'));
    await tester.pumpAndSettle();
    expect(find.text('UK 13'), findsOneWidget, reason: 'every shoe size');
    await tester.tap(find.text('UK 9'));
    await tester.pumpAndSettle();
    expect(find.text('UK 9'), findsOneWidget, reason: 'picked, and the menu is closed');
    await tester.enterText(find.widgetWithText(TextField, 'e.g. white linen shirt'), '');
    await tester.pump();
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Men')).selected, isTrue, reason: 'the quiz said men');
    await tester.tap(find.text('Search'));
    await tester.pump();
    expect(find.text('Type what you want first'), findsOneWidget, reason: 'nothing to search for yet: it says so instead of being greyed out');
    expect(asked, isEmpty);
    expect(find.text('Your words and price go to these stores. Nothing about your closet does.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'e.g. white linen shirt'), 'linen shirt');
    await tester.pump();
    expect(find.text('Any size'), findsOneWidget, reason: 'a shirt has its own');
    await tester.tap(find.text('Any size'));
    await tester.pumpAndSettle();
    for (final s in kSizes['tops']!) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    await tester.tap(find.text('M'));
    await tester.pumpAndSettle();
    expect(ShopData.decode(saves.last).sizes, {'shoes': 'UK 9', 'tops': 'M'}, reason: 'the last of each kind is remembered');
    await tester.enterText(find.widgetWithText(TextField, '500'), '2000'); // the wrong way round: turned
    await tester.enterText(find.widgetWithText(TextField, '1500'), '500');
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Flipkart')); // the stores are one row to swipe
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Flipkart'));
    await tester.pump();
    expect(find.text('Type what you want first'), findsNothing);
    expect(find.widgetWithText(FilterChip, 'Titan'), findsNothing, reason: 'it has no shirts');
    await tester.ensureVisible(find.widgetWithText(FilterChip, 'Ajio'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilterChip, 'Ajio'));
    expect(asked, isEmpty, reason: 'nothing is asked before Search');

    await tester.tap(find.text('Search'));
    await tester.pump();
    expect(find.text('linen shirt · ₹500–₹2,000'), findsOneWidget, reason: 'the sheet turns into the results');
    await tester.pumpAndSettle();
    expect({for (final r in asked) storeOf(r.url)}, {...shirtShops, ...brands, 'myntra', 'hm', 'uniqlo', 'zara'});
    expect(find.text('On their own page, with your words:'), findsOneWidget);
    final ajio = find.widgetWithText(OutlinedButton, 'Ajio', skipOffstage: false), amazon = find.widgetWithText(OutlinedButton, 'Amazon');
    await tester.tap(amazon);
    expect(links.single, storeLink('amazon', shop.data.wants.single));
    expect(tester.getTopLeft(ajio).dy, greaterThan(tester.getBottomLeft(find.text('Also look on'.toUpperCase())).dy), reason: 'left out: among the rest');
    for (final r in asked) {
      allowed(r);
    }
    final w = saved.first;
    expect((w.words, w.minPrice, w.maxPrice, w.size, w.forWhom), ('linen shirt', 500, 2000, 'M', 'men'));
    expect(w.stores, isNot(contains('flipkart')));
    expect(shop.data.wants.single.lastChecked, now, reason: 'kept, and marked checked once every store answered');
    expect(shop.data.wants.single.count, greaterThan(5));
    expect(find.text('View on store'), findsWidgets);
    expect(find.text('Zara next time. Open Zara', skipOffstage: false), findsOneWidget, reason: 'its weekly list came this time');
    final count = shop.data.wants.single.count;
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(shop.data.wants, isEmpty);
    expect(find.text('Not in Wants ·'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((shop.data.wants.single.lastChecked, shop.data.wants.single.count), (now, count), reason: 'saved again as it was checked');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a store’s terms are told at its first search, and never again', (tester) async {
    phone(tester, dp: const Size(400, 9000));
    final saves = <String>[];
    Future<void> look(ShopData d) async {
      await tester.pumpWidget(app(ShopResults(key: UniqueKey(), engine: shopWith(data: d, saves: saves), closet: const {}, want: linen, openLink: (_) {})));
      await tester.pumpAndSettle();
    }

    await look(withZara());
    expect(find.textContaining('First search at'), findsOneWidget);
    final kept = ShopData.decode(saves.last);
    expect(kept.told, kTierB, reason: 'on the disk');
    await look(kept);
    expect(find.textContaining('First search at'), findsNothing);
  });

  testWidgets('results come as each store answers; best match first, or as the menus and chips say', (tester) async {
    phone(tester, dp: const Size(400, 9000)); // every card built at once
    final myntra = Completer<void>(), shop = shopWith(data: withZara(), hold: {'myntra': myntra});
    final every = once([for (final a in (await tester.runAsync(() => shopWith(data: withZara()).search(linen).toList()))!) ...a.products]);
    final products = {for (final p in every) if (inSize(p, linen)) '${p.store}:${p.id}': p};
    await tester.pumpWidget(app(ShopResults(engine: shop, closet: startingCloset(), want: linen, openLink: (_) {})));
    await tester.pumpAndSettle();
    List<Product> cards() {
      final keys = [
        for (final k in products.keys)
          if (find.byKey(ValueKey(k)).evaluate().isNotEmpty) k
      ]..sort((a, b) => tester.getTopLeft(find.byKey(ValueKey(a))).dy.compareTo(tester.getTopLeft(find.byKey(ValueKey(b))).dy));
      return [for (final k in keys) products[k]!];
    }

    expect(cards().where((p) => p.store == 'myntra'), isEmpty, reason: 'Myntra has not answered yet');
    expect(cards(), isNotEmpty, reason: 'the others show meanwhile');
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    myntra.complete();
    await tester.pumpAndSettle();
    expect(cards().where((p) => p.store == 'myntra'), isNotEmpty);
    expect(every.where((p) => p.store == 'hm'), isNotEmpty);
    expect(cards().where((p) => p.store == 'hm'), isEmpty, reason: 'its cheapest linen shirts are left in L and up only');
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(cards().length, products.length);
    expect(find.text('${products.length} found in size M'), findsOneWidget);
    expect(products.length, lessThan(every.length));
    expect(every.where((p) => find.byKey(ValueKey('${p.store}:${p.id}')).evaluate().isNotEmpty).every((p) => mySizes(p, linen).isNotEmpty), isTrue,
        reason: 'nothing in another size');
    expect(find.text('40 (M) in stock'), findsWidgets, reason: 'Myntra’s shirts are by chest');
    final silent = {for (final p in every) if (noSizes(p)) storeName(p.store)};
    expect(silent, isNotEmpty);
    for (final s in silent) {
      expect(find.text('$s doesn’t say its sizes. Open $s'), findsOneWidget, reason: 'so none of its finds, and a way to it');
    }
    expect(shop.data.wants.single.count, products.length, reason: 'Wants counts the same ones');

    int hits(Product p) => wordsOf('linen shirt').intersection(wordsOf('${p.name} ${p.colour ?? ''} ${p.type ?? ''}')).length;
    final best = cards().map(hits).toList();
    expect(best, [...best]..sort((a, b) => b - a), reason: 'the finds with more of the words first');
    expect(cards().take(2).map((p) => p.store).toSet(), hasLength(2), reason: 'among the best, the stores take turns');

    Future<void> pick(String now, String next) async {
      await tester.tap(find.text(now));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(MenuItemButton, next));
      await tester.pumpAndSettle();
      expect(find.text(next), findsOneWidget, reason: 'the button says it, the menu is closed');
    }

    await tester.tap(find.text('Best match'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(MenuItemButton, 'Newest first'), findsNothing, reason: 'no find here says its date');
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await pick('Best match', 'Price: low to high');
    final prices = cards().map((p) => p.price).toList();
    expect(prices, [...prices]..sort());
    await pick('Price: low to high', 'Price: high to low');
    expect(cards().map((p) => p.price), [...prices]..sort((a, b) => b - a));
    await pick('Price: high to low', 'Biggest discount');
    final off = cards().map(percentOff).toList();
    expect(off, [...off]..sort((a, b) => b - a));
    await pick('Biggest discount', 'Top rated');
    expect(cards().first.rating, isNotNull);
    expect(find.textContaining('★\u00a0${cards().first.rating}'), findsWidgets);
    expect(cards().every((p) => p.price <= 2000), isTrue);

    await pick('All stores', 'Myntra');
    expect({for (final p in cards()) p.store}, {'myntra'});
    expect(find.text('${cards().length} of ${products.length} found in size M'), findsOneWidget);
    await pick('Myntra', 'All stores');
    await pick('Any colour', 'White');
    expect({for (final p in cards()) readLook(p).colour}, {'White'});
    await pick('White', 'Any colour');
    await tester.tap(find.widgetWithText(FilterChip, 'On sale'));
    await tester.pumpAndSettle();
    expect(cards().every((p) => p.mrp != null), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add to cart and Order now open the shop’s own page with the size picked; Ambara asks the shop nothing for it', (tester) async {
    phone(tester, dp: const Size(360, 9000));
    final links = <Uri>[], asked = <http.Request>[], had = <(String, String?, bool)>[];
    final shop = shopWith(asked: asked, say: {kRareRabbit: (200, read('shop_fixtures/rarerabbit_cart.json'))})
      ..bought = (p, size, {owned = false}) => had.add((p.id, size, owned));
    final want = Want(id: 'w', words: 'linen shirt', size: 'M', stores: {kRareRabbit, 'myntra'});
    await tester.pumpWidget(app(ShopResults(engine: shop, closet: startingCloset(), want: want, openLink: links.add)));
    await tester.pumpAndSettle();
    final before = asked.length;
    Finder inCard(String id, String text) => find.descendant(of: find.byKey(ValueKey('$kRareRabbit:$id')), matching: find.text(text));
    const eamon = 'eamon-s26-mens-shirt-light-yellow';
    expect(inCard(eamon, 'Cash on Delivery: ₹100 more under ₹3,000'), findsOneWidget, reason: 'only what the shop itself says');
    await tester.tap(inCard(eamon, 'Add to cart'));
    expect('${links.last}', 'https://thehouseofrare.com/cart/add?id=42355839991879&quantity=1&return_to=/cart', reason: 'M-40: the want’s size');
    await tester.tap(inCard(eamon, 'Order now · COD'));
    expect('${links.last}', 'https://thehouseofrare.com/cart/42355839991879:1');
    final sizes = find.descendant(of: find.byKey(const ValueKey('$kRareRabbit:$eamon')), matching: find.byType(ChoiceChip));
    expect([for (final c in tester.widgetList<ChoiceChip>(sizes)) c.selected], [true], reason: 'only M-40, picked');
    Rect at(String text) => tester.getRect(find.ancestor(of: inCard(eamon, text), matching: find.byType(OutlinedButton)));
    final add = at('Add to cart'), order = at('Order now · COD'), view = at('View on store');
    final note = tester.getRect(inCard(eamon, 'Cash on Delivery: ₹100 more under ₹3,000'));
    expect((note.top >= order.bottom, note.left >= order.left, note.right <= order.right), (true, true, true), reason: 'right under the button it is about');
    expect((view.left, view.right, view.top > add.bottom), (add.left, add.right, true));
    expect((add.left + order.right) / 2, 180, reason: 'in the middle of the 360 dp page');
    final owned = at('Already owned');
    expect((owned.left, owned.right, owned.top > view.bottom && owned.top > note.bottom), (add.left, order.right, true), reason: 'across, under the COD line');
    await tester.tap(inCard(eamon, 'Already owned'));
    expect(had, [(eamon, 'M-40', true)]);
    final other = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('myntra:')).first;
    Rect there(String text) => tester.getRect(find.descendant(of: other, matching: find.widgetWithText(OutlinedButton, text)));
    expect((there('Already owned').top, there('Already owned').left > there('View on store').right), (there('View on store').top, true), reason: 'beside it');
    expect(asked.length, before, reason: 'a link for the owner’s browser, nothing sent by Ambara');
    expect(find.text('Add to cart'), findsNWidgets(3), reason: 'Myntra’s finds have only View on store');
    await tester.tap(find.widgetWithText(FilterChip, 'Cash on Delivery'));
    await tester.pump();
    expect(find.text('View on store'), findsNWidgets(3), reason: 'Myntra’s are left out');

    // no size known: it asks for one, and opens nothing
    links.clear();
    await tester.pumpWidget(app(ShopResults(
        key: UniqueKey(), engine: shop, closet: startingCloset(), want: Want(id: 'n', words: 'linen shirt', stores: {kRareRabbit}), openLink: links.add)));
    await tester.pumpAndSettle();
    await tester.tap(inCard(eamon, 'Add to cart'));
    await tester.pump();
    expect(links, isEmpty);
    expect(find.text('Pick a size first.'), findsOneWidget);
    await tester.tap(inCard(eamon, 'S-38'));
    await tester.pump();
    await tester.tap(inCard(eamon, 'Order now · COD'));
    expect('${links.last}', 'https://thehouseofrare.com/cart/42355839959111:1');

    // nothing in the want's size: it says how many others there were
    await tester.pumpWidget(app(ShopResults(
        key: UniqueKey(), engine: shop, closet: startingCloset(), want: Want(id: 'x', words: 'linen shirt', size: '50', stores: {kRareRabbit}), openLink: links.add)));
    await tester.pumpAndSettle();
    expect(find.text('None of the 3 finds says it comes in size 50. For another size, search again from +.'), findsOneWidget);
    expect(find.text('View on store'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('“Saved to Wants” is said once it is on the disk, never before', (tester) async {
    phone(tester, dp: const Size(400, 900));
    final disk = Completer<void>();
    var full = false;
    final shop = ShopEngine(ShopData(), client: net([]), clock: () => now, save: (_) => full ? Future.error('full') : disk.future);
    await tester.pumpWidget(app(ShopResults(engine: shop, closet: startingCloset(), want: linen, openLink: (_) {})));
    await tester.pump();
    expect(find.text('Saving to Wants…'), findsOneWidget);
    expect(find.textContaining('Saved to Wants'), findsNothing);
    disk.complete();
    await tester.pumpAndSettle();
    expect(find.text('Saved to Wants ·'), findsOneWidget);
    full = true;
    await tester.pumpWidget(app(ShopResults(key: UniqueKey(), engine: shop, closet: startingCloset(), want: linen, openLink: (_) {})));
    await tester.pumpAndSettle();
    expect(find.text('Not in Wants ·'), findsOneWidget, reason: 'a full disk: it says so');
    expect(find.text('View on store'), findsWidgets, reason: 'and the search goes on');
  });

  testWidgets('a store that says no: one line with its link, left alone for the day', (tester) async {
    phone(tester, dp: const Size(400, 9000));
    final asked = <http.Request>[], saves = <String>[], links = <Uri>[];
    final shop = shopWith(data: withZara(), asked: asked, saves: saves, say: {'hm': (403, ''), 'flipkart': (200, '<html>Just a moment...</html>')});
    await tester.pumpWidget(app(ShopResults(engine: shop, closet: startingCloset(), want: linen, openLink: links.add)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('H&M didn’t answer. Open H&M'));
    expect(links.single, storeLink('hm', linen));
    expect(find.text('Flipkart didn’t answer. Open Flipkart'), findsOneWidget, reason: 'a challenge page is a no too');
    expect(shop.data.blockedUntil, {'hm': DateTime(2026, 12, 2), 'flipkart': DateTime(2026, 12, 2)});
    expect(saves.where((s) => (jsonDecode(s) as Map)['blockedUntil'].containsKey('hm')), isNotEmpty, reason: 'on disk');

    asked.clear();
    await tester.pumpWidget(app(ShopResults(key: UniqueKey(), engine: shop, closet: startingCloset(), want: linen, openLink: links.add)));
    await tester.pumpAndSettle();
    expect({for (final r in asked) storeOf(r.url)}, isNot(anyOf(contains('hm'), contains('flipkart'))), reason: 'not asked again today');
    expect(find.text('H&M didn’t answer. Open H&M'), findsOneWidget);

    // no connection at all: the want is kept, and it says so
    final off = ShopEngine(ShopData(), client: MockClient((_) async => throw http.ClientException('offline')), clock: () => now, save: (_) async {});
    await tester.pumpWidget(app(ShopResults(key: UniqueKey(), engine: off, closet: startingCloset(), want: linen, openLink: links.add)));
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection.'), findsOneWidget);
    expect(off.data.wants.single.id, 'w');
    expect(off.data.wants.single.lastChecked, isNull, reason: 'no store answered: nothing was checked');
    expect(tester.takeException(), isNull);
  });

  testWidgets('links open the store: View on store, a closet line, and Also look on', (tester) async {
    phone(tester, dp: const Size(400, 9000));
    final links = <Uri>[], shop = shopWith(data: withZara()..on = {'hm', 'uniqlo', 'zara'});
    await tester.pumpWidget(app(ShopResults(engine: shop, closet: startingCloset(), want: linen, openLink: links.add)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View on store').first);
    expect(links.last.scheme, 'https');
    expect(links.last.host, isNot('www.google.com'));
    for (final (store, label) in const [('myntra', 'Myntra'), ('flipkart', 'Flipkart'), ('amazon', 'Amazon'), ('snitch', 'Snitch')]) {
      await tester.tap(find.widgetWithText(OutlinedButton, label));
      expect(links.last, storeLink(store, linen), reason: 'switched off or tier C: a link, $label');
    }
    expect(find.widgetWithText(OutlinedButton, 'H&M'), findsNothing, reason: 'searched, so not offered as a link');
    final goes = find.textContaining(RegExp(r'^Goes with \d+ of your pieces ›$'));
    expect(goes, findsWidgets, reason: 'shirts go with the closet’s bottoms, shoes…');
    await tester.tap(goes.first);
    await tester.pump();
    expect(find.textContaining(RegExp(r'^Goes with \d+ of your pieces ‹$')), findsOneWidget, reason: 'the line opens to show the pieces');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wants: each want with its price, size and last check; tap to search again; delete', (tester) async {
    phone(tester);
    final asked = <http.Request>[], saves = <String>[];
    var finds = 0, changes = 0;
    final shop = shopWith(asked: asked, saves: saves, data: ShopData(wants: [
      Want(id: 'a', words: 'linen shirt', maxPrice: 1500, size: 'M', lastChecked: now.subtract(const Duration(hours: 2)), count: 23),
      Want(id: 'b', words: 'rain boots'),
    ]));
    Widget view() => app(SingleChildScrollView(
        child: WantsView(engine: shop, closet: startingCloset(), openLink: (_) {}, onFind: () => finds++, onChanged: () => changes++)));
    await tester.pumpWidget(view());
    expect(find.text('2 wants'), findsOneWidget);
    expect(find.text('linen shirt · up to ₹1,500 · M'), findsOneWidget);
    expect(find.text('23 last time · checked 2 h ago'), findsOneWidget);
    expect(find.text('Not searched yet'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete rain boots'));
    await tester.pump();
    expect(find.text('rain boots'), findsNothing);
    expect([for (final w in shop.data.wants) w.id], ['a']);
    expect(ShopData.decode(saves.last).wants.map((w) => w.id), ['a'], reason: 'gone from wants.json too');
    expect(changes, 1);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(find.text('rain boots'), findsOneWidget);
    expect(ShopData.decode(saves.last).wants, hasLength(2), reason: 'kept again');
    await tester.tap(find.byTooltip('Delete rain boots'));
    await tester.pump();
    changes = 1;

    await tester.tap(find.textContaining('linen shirt'));
    await tester.pumpAndSettle();
    expect(find.byType(ShopResults), findsOneWidget);
    expect(asked, isNotEmpty, reason: 'searched again');
    Navigator.of(tester.element(find.byType(ShopResults))).pop();
    await tester.pumpAndSettle();
    expect(find.textContaining('checked just now'), findsOneWidget);
    expect(changes, 2);

    await tester.tap(find.byTooltip('Delete linen shirt'));
    await tester.pump();
    expect(find.text('Nothing on your list'), findsOneWidget);
    await tester.tap(find.text('Find something to buy'));
    expect(finds, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Shopping switches: all five on at first, each kept in wants.json, and the engine follows them', (tester) async {
    phone(tester, dp: const Size(400, 2000));
    final asked = <http.Request>[], saves = <String>[], shop = shopWith(asked: asked, saves: saves);
    await tester.pumpWidget(app(SingleChildScrollView(child: ShopSettingsSection(engine: shop))));
    for (final s in ['Myntra', 'H&M', 'Uniqlo', 'Zara', 'Flipkart']) {
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, s)).value, isTrue, reason: s);
      expect(find.textContaining(termsNote(s)), findsOneWidget);
    }
    expect(find.textContaining('Only when you open their page: Amazon, Ajio, Nykaa Fashion, Tata CLiQ'), findsOneWidget);
    expect(find.textContaining('Rare Rabbit, Vahro, Bonkers Corner'), findsOneWidget, reason: 'the ones always read');

    await tester.tap(find.widgetWithText(SwitchListTile, 'Myntra'));
    await tester.pump();
    expect(ShopData.decode(saves.last).on, {'hm', 'uniqlo', 'zara', 'flipkart'});
    await tester.runAsync(() => shop.search(Want(id: 'x', words: 'linen shirt')).toList());
    expect({for (final r in asked) storeOf(r.url)}, {...shirtShops, 'hm', 'uniqlo', 'zara', 'flipkart'}, reason: 'Myntra is never asked, nor for its brands');

    await tester.tap(find.widgetWithText(SwitchListTile, 'Shopping'));
    await tester.pump();
    expect(ShopData.decode(saves.last).shopping, isFalse);
    expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Zara')).onChanged, isNull, reason: 'stores wait while Shopping is off');
    asked.clear();
    expect(await tester.runAsync(() => shop.search(Want(id: 'x', words: 'linen shirt')).toList()), isEmpty);
    expect(asked, isEmpty, reason: 'Shopping off: no store is asked anything');

    await tester.pumpWidget(app(FindSheet(engine: shop, closet: startingCloset(), openLink: (_) {})));
    expect(find.byType(FilterChip), findsNothing);
    expect(find.textContaining('Shopping is off in Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the round + offers Add a piece and Find something to buy', (tester) async {
    phone(tester);
    final went = <String>[];
    await tester.pumpWidget(app(Builder(
      builder: (context) => Center(
        child: TextButton(onPressed: () => openPlus(context, onAdd: () => went.add('add'), onFind: () => went.add('find')), child: const Text('+')),
      ),
    )));
    for (final (choice, said) in const [('Add a piece', 'add'), ('Find something to buy', 'find')]) {
      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      final pill = find.widgetWithText(OutlinedButton, choice), icon = tester.element(find.descendant(of: pill, matching: find.byType(Icon)));
      expect(IconTheme.of(icon).color, isNot(tester.widget<OutlinedButton>(pill).style!.backgroundColor?.resolve({})), reason: 'its icon can be seen on it');
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(went.last, said);
      expect(find.text(choice), findsNothing, reason: 'the sheet closes');
    }
  });

  test('prices in rupees, Indian style', () {
    expect([999, 1299, 12999, 129999, 1234567].map(rupees), ['₹999', '₹1,299', '₹12,999', '₹1,29,999', '₹12,34,567']);
    expect(checkedAgo(null, now), 'Not searched yet');
    expect(checkedAgo(now.subtract(const Duration(minutes: 5)), now), 'checked 5 min ago');
    expect(checkedAgo(now.subtract(const Duration(hours: 30)), now), 'checked yesterday');
  });

  testWidgets('left before the last store answered: what the others found is kept, and the want says so', (tester) async {
    phone(tester, dp: const Size(400, 9000));
    final slow = Completer<void>(), asked = <http.Request>[], shop = shopWith(asked: asked, hold: {kRareRabbit: slow});
    final w = Want(id: 'w', words: 'linen shirt', forWhom: 'men', stores: {kRareRabbit, 'myntra'});
    await tester.pumpWidget(app(ShopResults(engine: shop, closet: const {}, want: w, openLink: (_) {})));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    final found = tester.widgetList(find.text('View on store')).length;
    expect((found > 0, asked.length), (true, 2));
    await tester.pumpWidget(app(const SizedBox()));
    await tester.pump(const Duration(seconds: 1));
    expect((await shop.finds('w')).keys, ['myntra']);
    expect(shop.data.wants.single.count, found);
    slow.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a want’s finds are there at once the next time: whole for 10 minutes, then the stores are asked again', (tester) async {
    phone(tester, dp: const Size(400, 9000));
    final asked = <http.Request>[], say = <String, (int, String)>{};
    var clock = now;
    final shop = ShopEngine(ShopData(), client: net(asked, say: say), clock: () => clock, save: (_) async {});
    final w = Want(id: 'w', words: 'linen shirt', forWhom: 'men', stores: {kRareRabbit, 'myntra'});
    Future<int> open() async {
      await tester.pumpWidget(app(ShopResults(key: UniqueKey(), engine: shop, closet: const {}, want: w, openLink: (_) {})));
      await tester.pumpAndSettle();
      return tester.widgetList(find.text('View on store')).length;
    }

    final found = await open();
    expect((found > 5, asked.length), (true, 2));
    final carts = tester.widgetList(find.text('Add to cart')).length;
    clock = now.add(const Duration(minutes: 9));
    expect((await open(), asked.length), (found, 2), reason: 'no store asked again');
    expect(tester.widgetList(find.text('Add to cart')).length, carts, reason: 'and the cart links too');

    // later, and neither store answers: the finds stay, with no Shopify price and with when Myntra’s was seen
    clock = now.add(const Duration(hours: 2));
    say.addAll({kRareRabbit: (500, ''), 'myntra': (500, '')});
    expect((await open(), asked.length), (found, 4));
    expect(find.text('Add to cart'), findsNothing);
    expect(find.textContaining('price at the shop', findRichText: true), findsWidgets);
    expect(find.textContaining(' at 10:00', findRichText: true), findsWidgets);
    expect(find.textContaining('in stock'), findsNothing);
    expect(find.text('No connection: these are the finds from last time.'), findsOneWidget);

    // one answers again: its finds are from now
    say.remove(kRareRabbit);
    expect(await open(), found);
    expect(find.text('Add to cart').evaluate().length, carts);
    expect(find.textContaining('price at the shop', findRichText: true), findsNothing);
    expect(find.textContaining(' at 10:00', findRichText: true), findsWidgets);
  });
}
