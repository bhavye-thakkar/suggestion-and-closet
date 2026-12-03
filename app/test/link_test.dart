// Product links (lib/link.dart) against recorded product pages and a fake network, and the wants' re-check. What is in
// link_cases.json the website's twin must give too. UPDATE_CASES=1 rewrites its answers; read the diff.
import 'dart:convert';
import 'dart:io';

import 'package:closet_rail/shop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'shop_test.dart' show allowed, now, pin, read, update;

final file = File('test/link_cases.json');
final cases = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
List<Map<String, dynamic>> section(String name) => (cases[name] as List).cast<Map<String, dynamic>>();

const rare = 'https://thehouseofrare.com/products/paintt-mens-shirt-green';
const myntra = 'https://www.myntra.com/32364224';
const flipkart = 'https://www.flipkart.com/houseofcommon-men-solid-casual-black-shirt/p/itm6bdefb3e91ec8?pid=SHTHRJQH4CFYEAJX';

/// Every request a link makes: Ambara by name, https, no other header, followed by nobody, never a robots path.
void honest(http.BaseRequest r) {
  expect(r.url.scheme, 'https');
  expect(r.followRedirects, isFalse);
  expect(r.headers['User-Agent'], kShopAgent);
  expect({for (final k in r.headers.keys) k.toLowerCase()}.difference(const {'user-agent', 'accept', 'x-fr-clientid'}), isEmpty, reason: '${r.url}');
  expect(keptOut(r.url), isFalse, reason: '${r.url}');
}

/// An engine on a network that answers with [say]; every request it makes is checked and kept in [asked].
ShopEngine engine(List<String> asked, http.Response Function(Uri u) say, {ShopData? data, List<String>? saves, DateTime Function()? clock}) => ShopEngine(
      data ?? ShopData(),
      client: MockClient((r) async {
        honest(r);
        asked.add('${r.url}');
        return say(r.url);
      }),
      clock: clock ?? () => now,
      save: (d) async => saves?.add(d.encode()),
    );

http.Response page(String fixture) => http.Response.bytes(utf8.encode(read('shop_fixtures/$fixture')), 200);

/// What the recorded stores answer a product's page with.
http.Response recorded(Uri u) => switch (u.host) {
      'thehouseofrare.com' => page('link_rarerabbit.json'),
      'www.myntra.com' => page('link_myntra.html'),
      'www.uniqlo.com' => page(u.path.endsWith('/l2s') ? 'link_uniqlo_l2s.json' : 'link_uniqlo.json'),
      'www.flipkart.com' => page('link_flipkart.html'),
      _ => http.Response('', 404),
    };

void main() {
  tearDownAll(() {
    if (update) file.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(cases)}\n');
  });

  test('a link is found in what was copied or shared, and says which product it is', () {
    for (final c in section('find')) {
      pin(c, 'link', findLink(c['text'] as String?)?.toString());
    }
    for (final c in section('links')) {
      final to = linkTo(Uri.parse(c['url'] as String));
      pin(c, 'to', to.toJson());
      if (to.ask case final ask?) {
        expect(kPageStores, contains(to.store), reason: 'only these are read: ${c['url']}');
        expect(keptOut(ask.url), isFalse, reason: '${c['url']}');
      }
      if (to.link case final l?) expect(linkTo(Uri.parse(l)).key, to.key, reason: 'the link a piece keeps is still the same product: $l');
    }
    for (final c in section('fits')) {
      pin(c, 'fit', fitIn(c['text'] as String?));
    }
  });

  test('each store’s recorded product page reads as a piece; another product’s page doesn’t', () {
    for (final c in section('pages')) {
      Object? got;
      try {
        final p = readProduct(linkTo(Uri.parse(c['url'] as String)), read((c['page'] as String).substring(5)),
            stock: c['stock'] == null ? null : read((c['stock'] as String).substring(5)));
        expect(p.link, startsWith('https://'));
        expect(p.images, isNotEmpty);
        got = p.toJson();
      } on FormatException {
        got = null;
      }
      pin(c, 'got', got);
    }
    for (final c in section('bought')) {
      final p = c['product'] as Map<String, dynamic>, page = c['page'] as Map<String, dynamic>?;
      List<String> list(String k) => (page![k] as List).cast();
      pin(
          c,
          'got',
          importedFrom(Product(
            store: p['store'] as String,
            id: p['id'] as String,
            name: p['name'] as String,
            url: p['url'] as String,
            price: p['price'] as int,
            brand: p['brand'] as String?,
            image: p['image'] as String?,
            images: ((p['images'] ?? const <String>[]) as List).cast(),
            sizes: (p['sizes'] as List).cast(),
            sizesInStock: p['sizesInStock'] as bool,
            colour: p['colour'] as String?,
            type: p['type'] as String?,
          ), page == null ? null : Imported(
            store: page['store'] as String,
            name: page['name'] as String,
            link: page['link'] as String,
            brand: page['brand'] as String?,
            type: page['type'] as String?,
            colour: page['colour'] as String?,
            pattern: page['pattern'] as String?,
            fit: page['fit'] as String?,
            occasions: list('occasions'),
            price: page['price'] as int?,
            sizes: list('sizes'),
            inStock: list('inStock'),
            images: list('images'),
          )).toJson());
    }
  });

  test('which photo is which: a guess from what the clothes model sees', () {
    for (final c in section('views')) {
      final shots = [
        for (final s in (c['shots'] as List).cast<Map<String, dynamic>>())
          (
            face: (s['face'] as num).toDouble(),
            hair: (s['hair'] as num).toDouble(),
            clothes: (s['clothes'] as num).toDouble(),
            wide: (s['wide'] as num).toDouble(),
            legs: (s['legs'] as num?)?.toDouble(),
          ),
      ];
      pin(c, 'views', guessViews(shots));
    }
  });

  test('one request a link (Uniqlo two), as Ambara; every other store none at all', () async {
    final asked = <String>[], shop = engine(asked, recorded);
    for (final (url, requests) in const [(rare, 1), (myntra, 1), (flipkart, 1), ('https://www.uniqlo.com/in/en/products/E476857-000/00', 2)]) {
      asked.clear();
      final a = await shop.readLink(Uri.parse(url));
      expect(a.outcome, ShopOutcome.found, reason: url);
      expect(a.got!.images, isNotEmpty, reason: url);
      expect(asked, hasLength(requests), reason: url);
    }
    asked.clear();
    for (final c in section('links')) {
      final u = Uri.parse(c['url'] as String);
      if (linkTo(u).ask != null) continue;
      final a = await shop.readLink(u);
      expect((a.outcome, a.got), (null, null), reason: '$u');
    }
    expect(asked, isEmpty, reason: 'H&M, Zara, Amazon, Ajio, Nykaa, Snitch, unknown stores: nothing is sent');
    // switched off: not asked; Rare Rabbit has no switch, but Shopping itself has
    final off = engine(asked, recorded, data: ShopData()..on = {});
    expect((await off.readLink(Uri.parse(myntra))).outcome, isNull);
    expect((await off.readLink(Uri.parse(rare))).outcome, ShopOutcome.found);
    final none = engine(asked..clear(), recorded, data: ShopData(shopping: false));
    expect((await none.readLink(Uri.parse(rare))).outcome, isNull);
    expect(asked, isEmpty);
  });

  test('a no is on disk first and shuts the store for the day, search and pictures too; a page that is gone is no such no', () async {
    final asked = <String>[], saves = <String>[];
    for (final (status, body) in const [(403, ''), (429, ''), (200, '<html>Just a moment...</html>')]) {
      asked.clear();
      saves.clear();
      final shop = engine(asked, (_) => http.Response(body, status), saves: saves);
      final a = await shop.readLink(Uri.parse(myntra));
      expect((a.outcome, a.got), (ShopOutcome.refused, null), reason: '$status');
      expect(ShopData.decode(saves.single).blockedUntil['myntra'], nextMidnight(now));
      expect((await shop.readLink(Uri.parse(myntra))).outcome, ShopOutcome.blocked);
      expect((await shop.searchStore('myntra', Want(id: 'w', words: 'shirt'))).outcome, ShopOutcome.blocked);
      expect(await shop.picture('myntra', 'https://assets.myntassets.com/a.jpg'), isNull);
      expect(asked, hasLength(1), reason: 'never again that day');
    }
    for (final status in const [404, 410]) {
      final shop = engine(asked, (_) => http.Response('Are you a human lost here?', status));
      final a = await shop.readLink(Uri.parse(myntra));
      expect((a.outcome, shop.blocked('myntra')), (ShopOutcome.failed, false), reason: '$status');
    }
    // a picture that is refused is the store's no as well
    final shop = engine(asked..clear(), (_) => http.Response('', 403), saves: saves..clear());
    expect(await shop.picture('myntra', 'https://assets.myntassets.com/a.jpg'), isNull);
    expect(shop.blocked('myntra'), isTrue);
    expect(saves, hasLength(1));
    expect(await shop.picture('myntra', 'https://assets.myntassets.com/b.jpg'), isNull);
    expect(asked, hasLength(1));
  });

  test('a Flipkart short link is followed on Flipkart’s own hosts, to a page with its pid', () async {
    final asked = <String>[];
    http.Response to(String url) => http.Response('', 302, headers: {'location': url});
    Future<LinkAnswer> follow(Map<String, String> moves) =>
        engine(asked..clear(), (u) => moves['$u'] == null ? recorded(u) : to(moves['$u']!)).readLink(Uri.parse('https://fktr.in/ab12CD'));

    final a = await follow({'https://fktr.in/ab12CD': 'https://dl.flipkart.com/s/x', 'https://dl.flipkart.com/s/x': '$flipkart&lid=LST1&cmpid=share'});
    expect(a.got?.name, isNotEmpty);
    expect(a.to.key, 'flipkart:SHTHRJQH4CFYEAJX');
    expect(asked, ['https://fktr.in/ab12CD', 'https://dl.flipkart.com/s/x', flipkart], reason: 'the page without the trackers');

    final bare = await follow({'https://fktr.in/ab12CD': flipkart.split('?').first});
    expect((bare.outcome, bare.got), (null, null), reason: 'no pid: another seller’s product');
    expect(asked, hasLength(1));
    for (final away in const ['https://evil.example.com/x', 'https://www.flipkart.com/search?q=shirt', 'http://dl.flipkart.com/s/x']) {
      final b = await follow({'https://fktr.in/ab12CD': away});
      expect(b.got, isNull, reason: away);
      expect(asked, hasLength(1), reason: 'not followed: $away');
    }
  });

  test('wants last checked 6 hours ago are searched again: what is new is counted by id, and no price is kept', () async {
    final asked = <String>[], saves = <String>[];
    var clock = now, news = 0;
    Want w(String id, int hours) => Want(id: id, words: 'linen shirt', stores: {kRareRabbit, 'myntra'}, lastChecked: now.subtract(Duration(hours: hours)), count: 3);
    var body = page('rarerabbit.json');
    final data = ShopData(wants: [w('old', 6), w('late', 5)]);
    final shop = ShopEngine(data,
        client: MockClient((r) async {
          allowed(r);
          asked.add('${r.url}');
          return r.url.host == 'www.myntra.com' ? http.Response('', 403) : body;
        }),
        clock: () => clock,
        save: (d) async => saves.add(d.encode()));
    Want old() => data.wants.firstWhere((x) => x.id == 'old');

    await shop.recheck(onNews: () => news++);
    expect(asked, hasLength(2), reason: 'one request a store, for the one want that is 6 hours old');
    expect(news, 1);
    expect(old().lastChecked, now);
    expect(old().shown, isNotEmpty);
    expect(old().fresh, isEmpty, reason: 'the first answer is what the next ones are measured by');
    expect(old().count, old().shown!.length);

    await shop.recheck(onNews: () => news++);
    expect(asked, hasLength(2), reason: 'not again within 6 hours');

    // 6 hours on, the same day: one product is new to it; Myntra is left alone
    data.wants[data.wants.indexWhere((x) => x.id == 'old')] = Want(
        id: 'old', words: 'linen shirt', stores: {kRareRabbit, 'myntra'}, lastChecked: now, count: 3, shown: old().shown!.skip(1).toSet());
    data.wants.removeWhere((x) => x.id == 'late');
    clock = now.add(const Duration(hours: 6));
    await shop.recheck(onNews: () => news++);
    expect(asked.where((u) => u.contains('myntra')), hasLength(1), reason: 'it said no today');
    expect(old().fresh, hasLength(1), reason: '1 new');
    final text = saves.last;
    expect(text, isNot(contains('price"')));
    expect(text, isNot(contains('http')), reason: 'ids only: no prices, names, links or pictures');
    final back = ShopData.decode(text).wants.single;
    expect([back.shown, back.fresh], [old().shown, old().fresh], reason: 'it reads back');

    // looked at: nothing is new any more
    expect(old().checked(5, clock, [...old().fresh]).fresh, isEmpty);

    // no store answers: the want stays as it was, and is let be for an hour
    body = http.Response('', 500);
    clock = now.add(const Duration(hours: 13));
    final before = old(), sent = asked.length;
    await shop.recheck();
    expect(old(), same(before));
    clock = clock.add(const Duration(minutes: 30));
    await shop.recheck();
    expect(asked, hasLength(sent + 1));
    data.shopping = false;
    clock = clock.add(const Duration(hours: 9));
    await shop.recheck();
    expect(asked, hasLength(sent + 1), reason: 'Shopping off: nothing is asked');
  });
}
