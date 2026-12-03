// The shop engine against recorded store answers (test/shop_fixtures, see its README) and a fake network.
// Everything pinned in shop_cases.json is read by web/scripts/check-shop.mts too, so the twins can't drift apart:
// UPDATE_CASES=1 rewrites the answers (never the refusal rule's own "refused" column, which is written by hand).
import 'dart:convert';
import 'dart:io';

import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/closet_store.dart' show loadCloset, savedNames, storeDir;
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/main.dart' show AsAmbara;
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/stylist.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final update = Platform.environment['UPDATE_CASES'] == '1';
final file = File('test/shop_cases.json');
final cases = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
final now = DateTime.parse(cases['now'] as String);
final fixtures = (cases['fixtures'] as Map).cast<String, String>();

String read(String path) => File('test/$path').readAsStringSync();
List<Map<String, dynamic>> section(String name) => (cases[name] as List).cast<Map<String, dynamic>>();
Want want(Object? j) => Want.fromJson(j)!;
String nameOf(Map<String, dynamic> c) => '${c['name'] ?? c['store'] ?? jsonEncode(c['want'])}';

/// Checks [got] against [key] of the case, or writes it there when updating.
void pin(Map<String, dynamic> c, String key, Object? got) {
  final plain = jsonDecode(jsonEncode(got));
  if (update) {
    c[key] = plain;
  } else {
    expect(plain, c[key], reason: nameOf(c));
  }
}

Map<String, Object?> lookJson(PieceLook l) => {'type': l.type, 'colour': l.colour, 'pattern': l.pattern};

Product product(Map<String, dynamic> j) => Product(
      store: j['store'] as String,
      id: j['id'] as String,
      name: j['name'] as String,
      url: j['url'] as String,
      price: j['price'] as int,
      colour: j['colour'] as String?,
      type: j['type'] as String?,
      mrp: j['mrp'] as int?,
      sizes: (j['sizes'] as List? ?? const []).cast(),
      rating: j['rating'] as double?,
      listed: j['listed'] as String?,
      buy: (j['buy'] as Map? ?? const {}).cast(),
    );

RailGarment piece(Map<String, dynamic> j) => RailGarment(
      id: j['id'] as String,
      name: j['name'] as String,
      image: j['image'] as String,
      description: j['description'] as String?,
      type: j['type'] as String?,
      colour: j['colour'] as String?,
      pattern: j['pattern'] as String?,
    );

/// The built-in closet with the cases' own pieces added in their places.
Closet closetWithPieces() {
  final c = startingCloset();
  for (final p in section('pieces')) {
    c[p['slot'] as String]!.add(piece(p));
  }
  return c;
}

/// Which store a request went to (null: not one Ambara may read).
String? storeOf(Uri u) => switch (u.host) {
      'www.myntra.com' when u.queryParameters['f'] != null =>
        kAtMyntra.keys.where((s) => u.queryParameters['f'] == 'Brand:${kAtMyntra[s]!.join(',')}').firstOrNull,
      'thehouseofrare.com' => kRareRabbit,
      'www.myntra.com' => 'myntra',
      'api.hm.com' => 'hm',
      'www.uniqlo.com' => 'uniqlo',
      'www.zara.com' => 'zara',
      'www.flipkart.com' => 'flipkart',
      _ => kReadStores.where((s) => s == 'shopify:${u.host}').firstOrNull,
    };

/// What every request must be: to a store Ambara reads, saying who it is and nothing that passes for a browser,
/// and never on a path robots.txt keeps bots from.
void allowed(http.BaseRequest r) {
  final u = r.url, store = storeOf(u);
  expect(store, isNotNull, reason: 'only stores Ambara reads: $u');
  expect(u.scheme, 'https');
  expect(r.headers['User-Agent'], kShopAgent, reason: '$u');
  expect({for (final k in r.headers.keys) k.toLowerCase()}.difference(const {'user-agent', 'accept', 'content-type', 'x-fr-clientid'}), isEmpty,
      reason: 'no other headers: $u');
  switch (servedBy(store!)) {
    case 'flipkart':
      expect(u.path, startsWith('/q/'), reason: 'never /search');
      expect(u.query, isEmpty, reason: 'no paging, sorting or price facets');
    case 'zara':
      expect(u.path, matches(RegExp(r'^/in/en/(categories|category/\d+/products)$')), reason: 'never the search API');
      expect(u.queryParameters, {'ajax': 'true'});
    case 'uniqlo':
      expect(u.queryParameters.keys, isNot(contains('priceRanges')));
      expect(r.headers['x-fr-clientid'], 'uq.in.web-spa');
    case 'myntra':
      expect(u.path, isNot(startsWith('/gateway')));
  }
}

/// A fake network that answers like the recorded stores, unless the case says otherwise; it remembers every request.
MockClient stores(List<http.Request> asked, Map<String, dynamic> answers) => MockClient((r) async {
      asked.add(r);
      final store = storeOf(r.url);
      if (store == null) return http.Response('', 404);
      final a = answers[store] as Map<String, dynamic>?;
      final body = a == null
          ? read(fixtures[store == 'zara' && r.url.path.endsWith('/categories') ? 'zara-categories' : servedBy(store)]!)
          : a['fixture'] != null
              ? read(a['fixture'] as String)
              : a['body'] as String;
      return http.Response.bytes(utf8.encode(body), a?['status'] as int? ?? 200);
    });

String said(StoreAnswer a) => a.outcome == ShopOutcome.found ? 'found ${a.products.length}' : a.outcome.name;

void main() {
  tearDownAll(() {
    if (update) file.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(cases)}\n');
  });

  test('each store: the request as sent, and its recorded answer as products', () {
    final zara = readZaraCategories(read(fixtures['zara-categories']!));
    for (final c in section('stores')) {
      final store = c['store'] as String, w = want(c['want']);
      final ask = askFor(store, w, zara: zara);
      pin(c, 'ask', ask?.toJson());
      if (ask != null) allowed(http.Request(ask.body == null ? 'GET' : 'POST', ask.url)..headers.addAll(ask.sent));
      final body = c['fixture'] != null ? read(c['fixture'] as String) : c['body'] as String;
      Object found;
      try {
        found = [for (final p in readResults(store, body, w)) p.toJson()];
      } catch (_) {
        found = 'unreadable';
      }
      pin(c, 'products', found);
      if (found is List) {
        for (final p in found.cast<Map<String, dynamic>>()) {
          expect(p['url'] as String, startsWith('https://'), reason: nameOf(c));
          if (p['image'] != null) expect(p['image'] as String, startsWith('https://'), reason: 'pictures by https only, ${nameOf(c)}');
          if (w.maxPrice != null) expect(p['price'] as int, lessThanOrEqualTo(w.maxPrice!), reason: nameOf(c));
          if (w.minPrice != null) expect(p['price'] as int, greaterThanOrEqualTo(w.minPrice!), reason: nameOf(c));
          if (store == 'uniqlo') expect(p['sizesInStock'], isFalse, reason: 'Uniqlo shows sizes offered, not stock');
        }
      }
    }
  });

  test("Zara: the one category that fits best, from its weekly list", () {
    final list = readZaraCategories(read(fixtures['zara-categories']!));
    for (final c in section('zaraCategories')) {
      final id = zaraCategoryFor(want(c['want']), list);
      final cat = list.where((x) => x.id == id).firstOrNull;
      pin(c, 'category', cat == null ? null : '${cat.id} ${cat.section} > ${cat.parent} > ${cat.name}');
    }
    expect(() => readZaraCategories('{"categories": []}'), throwsFormatException, reason: 'an empty list is no list');
  });

  test('refusals: 403, 429, 430, or a page where the answer should be', () {
    for (final c in section('refusals')) {
      final body = c['fixture'] != null ? read(c['fixture'] as String) : c['body'] as String;
      expect(isRefusal(c['store'] as String, c['status'] as int, body), c['refused'], reason: nameOf(c));
    }
  });

  test('searches against a fake network: who is asked, what each says, who is kept away', () async {
    for (final c in section('runs')) {
      final asked = <http.Request>[];
      final data = ShopData.decode(c['data'] == null ? null : jsonEncode(c['data']));
      if (c['zaraListAt'] case final String at) {
        data.zara = (at: DateTime.parse(at), list: readZaraCategories(read(fixtures['zara-categories']!)));
      }
      var saves = 0;
      final engine = ShopEngine(data, client: stores(asked, (c['answers'] as Map? ?? const {}).cast()), clock: () => now, save: (_) async => saves++);
      final w = want(c['want']), on = (c['on'] as List?)?.cast<String>().toSet();
      final answers = <Map<String, String>>[];
      for (var i = 0; i < (c['searches'] as int? ?? 1); i++) {
        final before = asked.length;
        answers.add({for (final a in await engine.search(w, on: on).toList()) a.store: said(a)});
        final hosts = [for (final r in asked.skip(before)) storeOf(r.url)];
        expect(hosts.toSet().length, hosts.length, reason: 'one request per store per search: ${nameOf(c)}');
      }
      for (final r in asked) {
        allowed(r);
      }
      for (final s in storesFor(w, on: on)) {
        expect(answers.first.keys, contains(s), reason: 'every store searched answers: ${nameOf(c)}');
      }
      for (final s in kLinkStores) {
        expect(answers.first.keys, isNot(contains(s)), reason: 'tier C is never searched: ${nameOf(c)}');
      }
      final refused = answers.expand((a) => a.values).where((v) => v == 'refused').length;
      expect(saves, greaterThanOrEqualTo(refused), reason: 'every refusal is saved: ${nameOf(c)}');
      pin(c, 'expect', {
        'asked': [for (final r in asked) '${r.method} ${r.url}']..sort(),
        'answers': answers,
        'blockedUntil': {for (final e in data.blockedUntil.entries) e.key: e.value.toIso8601String()},
        'zaraCategories': data.zara?.list.length,
      });
    }
  });

  test('a refusal is on disk before the answer comes back, and still keeps the store away after a restart', () async {
    final dir = Directory.systemTemp.createTempSync('shop');
    addTearDown(() => dir.deleteSync(recursive: true));
    storeDir = dir;
    final asked = <http.Request>[];
    final client = stores(asked, {
      'hm': {'status': 403, 'body': ''}
    });
    final w = Want(id: 'w', words: 'linen shirt', stores: {'hm'});
    final first = await ShopEngine.open(client: client, clock: () => now);
    final answer = await first.searchStore('hm', w);
    expect(answer.outcome, ShopOutcome.refused);
    // the answer is only handed back once wants.json says so
    final saved = jsonDecode(File('${dir.path}/wants.json').readAsStringSync()) as Map<String, dynamic>;
    expect(saved['blockedUntil'], {'hm': '2026-12-02T00:00:00.000'});
    expect(dir.listSync().where((e) => e.path.endsWith('.tmp')), isEmpty, reason: 'written whole, then renamed');

    final restarted = await ShopEngine.open(client: client, clock: () => now.add(const Duration(hours: 13)));
    expect((await restarted.searchStore('hm', w)).outcome, ShopOutcome.blocked, reason: '23:00 the same day');
    expect(asked, hasLength(1), reason: 'never asked again that day, with these headers or any others');

    final tomorrow = await ShopEngine.open(client: client, clock: () => DateTime(2026, 12, 2, 0, 1));
    expect((await tomorrow.searchStore('hm', w)).outcome, ShopOutcome.refused, reason: 'tried again after midnight');
    expect(asked, hasLength(2));
  });

  test('two searches at once: the second waits, so a store that says no to the first is not asked again', () async {
    final asked = <http.Request>[];
    final engine = ShopEngine(ShopData(), client: stores(asked, {'hm': {'status': 429, 'body': ''}}), clock: () => now, save: (_) async {});
    final w = Want(id: 'w', words: 'linen shirt', stores: {'hm', 'myntra'});
    final both = await Future.wait([engine.search(w).toList(), engine.search(w).toList()]);
    expect([for (final a in both) {for (final x in a) x.store: x.outcome}['hm']], [ShopOutcome.refused, ShopOutcome.blocked]);
    expect([for (final r in asked) storeOf(r.url)]..sort(), ['hm', 'myntra', 'myntra']);
  });

  test('brands at Myntra: its switch and its no, one after another there, each find once, never in a re-check', () async {
    final page = read(fixtures['myntra']!), names = kAtMyntra['bewakoof']!;
    final w = Want(id: 'w', words: 'linen shirt', stores: {'myntra', 'bewakoof', 'nike', 'amazon'}, lastChecked: now.subtract(const Duration(hours: 7)), count: 99);
    expect(storesFor(w), ['myntra', 'bewakoof', 'nike']);
    expect(storesFor(w, on: {'hm'}), isEmpty);
    expect(storesFor(Want(id: 'w', words: 'watch', stores: w.stores)), ['myntra']);
    final all = readResults('myntra', page, w), theirs = readResults('bewakoof', page, w), each = once([...all, ...theirs]);
    expect(theirs, isNotEmpty);
    expect(theirs.length, lessThan(all.length));
    expect(theirs.every((p) => p.store == 'bewakoof' && names.contains(p.brand)), isTrue, reason: 'only the brand’s own');
    expect([each.length, {for (final p in each) p.key}.length, each.where((p) => p.store == 'bewakoof').length], [all.length, all.length, theirs.length]);

    final asked = <http.Request>[];
    var under = 0, most = 0;
    final data = ShopData()..wants.add(w);
    final open = ShopEngine(data, clock: () => now, save: (_) async {}, client: MockClient((r) async {
      asked.add(r);
      if (++under > most) most = under;
      await Future<void>.delayed(const Duration(milliseconds: 2));
      under--;
      return http.Response.bytes(utf8.encode(page), 200);
    }));
    await open.recheck();
    expect([for (final r in asked) storeOf(r.url)], ['myntra']);
    expect(data.wants.single.count, 99, reason: 'the last search’s count at least');
    await open.search(w).toList();
    expect([for (final r in asked.skip(1)) storeOf(r.url)], ['myntra', 'bewakoof', 'nike']);
    expect(most, 1);

    final no = ShopEngine(ShopData(), client: stores(asked, {'myntra': {'status': 429, 'body': ''}}), clock: () => now, save: (_) async {});
    expect({for (final a in await no.search(w).toList()) a.store: a.outcome}, {'myntra': ShopOutcome.refused, 'bewakoof': ShopOutcome.blocked, 'nike': ShopOutcome.blocked});
    expect(asked, hasLength(5));
    expect(no.data.blockedUntil.keys, ['myntra']);

    // a want from before they could be picked has them all; one the owner has since picked stores for keeps its own
    int had(List<String> stores, [String? at]) => Want.fromJson({'id': 'w', 'words': 'x', 'stores': stores, 'lastChecked': at})!.stores.length;
    expect([
      had(['myntra'], '2026-12-02T18:00:00'),
      had(['hm'], '2026-12-02T18:00:00'),
      had(['myntra', 'nike'], '2026-12-02T18:00:00'),
      had(['myntra'], '2026-12-05T18:00:00'),
      had(['myntra']),
    ], [1 + kAtMyntra.length + kLinkStores.length, 1, 2, 1, 1]);
  });

  test('a moved page is followed only on the same host, never to a search page, and always as Ambara', () async {
    final asked = <http.Request>[];
    Future<StoreAnswer> moved(String store, String to, {int status = 301}) {
      asked.clear();
      final client = MockClient((r) async {
        asked.add(r);
        expect(r.followRedirects, isFalse, reason: 'the client never follows by itself');
        return asked.length == 1 ? http.Response('', status, headers: {'location': to}) : http.Response.bytes(utf8.encode(read(fixtures[store]!)), 200);
      });
      return ShopEngine(ShopData(), client: client, clock: () => now, save: (_) async {}).searchStore(store, Want(id: 'w', words: 'linen shirt'));
    }

    final there = await moved('myntra', '/linen-shirts?rawQuery=linen%20shirt');
    expect(there.products, isNotEmpty);
    expect(asked, hasLength(2));
    asked.forEach(allowed);
    for (final (store, to) in const [
      ('myntra', 'https://www.ajio.com/linen'), // another store
      ('myntra', 'http://www.myntra.com/linen-shirt'), // not https
      ('flipkart', '/search?q=linen+shirt'), // robots.txt
    ]) {
      expect((await moved(store, to, status: 302)).outcome, ShopOutcome.failed, reason: to);
      expect(asked, hasLength(1), reason: to);
    }
  });

  test('every other request (the stores’ pictures, the weather) says Ambara too', () async {
    final agents = <String>[], server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) {
      agents.add(r.headers['user-agent']!.join(' | '));
      r.response.close();
    });
    await HttpOverrides.runWithHttpOverrides(() async {
      // as Image.network asks: Flutter's own client, no headers of its own
      final r = await (await HttpClient().getUrl(Uri.parse('http://127.0.0.1:${server.port}/shirt.jpg'))).close();
      await r.drain<void>();
      final c = http.Client();
      await c.get(Uri.parse('http://127.0.0.1:${server.port}/'), headers: const {'User-Agent': kShopAgent});
      c.close();
    }, AsAmbara());
    expect(agents, [kShopAgent, kShopAgent]);
  });

  test('wants are kept in wants.json, newest first, and deleted', () async {
    final dir = Directory.systemTemp.createTempSync('shop');
    addTearDown(() => dir.deleteSync(recursive: true));
    storeDir = dir;
    final shop = await ShopEngine.open(client: MockClient((_) async => fail('no requests')), clock: () => now);
    await shop.keep(Want(id: 'a', words: 'linen shirt', maxPrice: 1500, size: 'M', forWhom: 'men'));
    await shop.keep(Want(id: 'b', words: 'rain boots', stores: {'myntra', 'amazon'}));
    await shop.keep(shop.data.wants.last.checked(7, now));
    var back = await loadShop();
    expect([for (final w in back.wants) w.id], ['a', 'b']);
    expect(back.wants.first.count, 7);
    expect(back.wants.first.lastChecked, now);
    expect(back.wants.first.size, 'M');
    expect(back.wants.last.stores, {'myntra', 'amazon'});
    expect(File('${dir.path}/wants.json').readAsStringSync(), isNot(contains('price"')), reason: 'no prices saved, only the limit');
    await shop.drop('a');
    back = await loadShop();
    expect([for (final w in back.wants) w.id], ['b']);
  });

  test('a saved file that can’t be read is moved aside, never written over; no store is asked that day', () async {
    final dir = Directory.systemTemp.createTempSync('shop');
    addTearDown(() => dir.deleteSync(recursive: true));
    storeDir = dir;
    List<File> aside() => [for (final f in dir.listSync()) if (f is File && f.path.contains('unreadable-')) f];
    final saved = File('${dir.path}/wants.json');
    for (final broken in [utf8.encode('{"wants": [{"id": "a", "words": "linen shi'), utf8.encode('[]'), const [0xff, 0xfe, 0x80]]) {
      saved.writeAsBytesSync(broken);
      final shop = await ShopEngine.open(client: MockClient((_) async => fail('no requests')), clock: () => now);
      expect(shop.data.wants, isEmpty, reason: 'no crash');
      expect((await shop.search(Want(id: 'w', words: 'linen shirt')).toList()).map((a) => a.outcome).toSet(), {ShopOutcome.blocked},
          reason: 'who said no is not known');
      await shop.keep(Want(id: 'b', words: 'rain boots'));
      expect((await loadShop(now)).wants.single.id, 'b', reason: 'and goes on');
      expect(aside().single.readAsBytesSync(), broken, reason: 'the old one is still there to be read');
      aside().single.deleteSync();
    }
    // one want that can't be read: the others stay, and the file with all of them is kept
    const two = '{"wants": [{"id": "a", "words": "linen shirt"}, {"id": "b", "words": 7}]}';
    saved.writeAsStringSync(two);
    final some = await ShopEngine.open(client: MockClient((_) async => fail('no requests')), clock: () => now);
    expect(some.data.wants.single.id, 'a');
    expect(aside().single.readAsStringSync(), two);
    aside().single.deleteSync();
    expect((await loadShop(now)).wants.single.id, 'a', reason: 'saved again without it');
    expect(aside(), isEmpty, reason: 'and not moved aside twice');
    // the closet too: the built-in one was shown, and the next change wrote it over the owner's pieces
    File('${dir.path}/closet.json').writeAsStringSync('{"upper-wear": [{"id": "mi');
    await expectLater(loadCloset(), throwsFormatException);
    expect(await loadCloset(), isNull);
    expect(aside().single.readAsStringSync(), '{"upper-wear": [{"id": "mi');
  });

  test('a want keeps what it last found: per store, across a restart, no Shopify price for long, gone with the want', () async {
    final dir = storeDir = Directory.systemTemp.createTempSync('finds');
    addTearDown(() {
      storeDir = null;
      dir.deleteSync(recursive: true);
    });
    var clock = now;
    final finds = {for (final j in section('finds')) j['id'] as String: product(j)}, a = finds['a']!, d = finds['d']!, c = finds['c']!;
    final wants = [Want(id: 'w/1', words: 'shirt'), Want(id: '..', words: 'jeans')];
    ShopEngine engine() => ShopEngine(ShopData(wants: [...wants]), clock: () => clock);
    List<Object?> plain(Finds f) => [for (final e in f.entries) [e.key, e.value.at, for (final p in e.value.products) p.toJson()]];

    final first = engine();
    await first.keepFinds('w/1', [StoreAnswer(a.store, ShopOutcome.found, [a]), StoreAnswer('myntra', ShopOutcome.found, [d])]);
    await first.keepFinds('..', [StoreAnswer(c.store, ShopOutcome.found, [c])]);
    expect(dir.listSync().length, 2, reason: 'in the app’s own folder, whatever the id');
    clock = now.add(const Duration(minutes: 5));
    await first.keepFinds('w/1', [StoreAnswer(a.store, ShopOutcome.failed), StoreAnswer('myntra', ShopOutcome.found, [finds['e']!])]);
    final back = await engine().finds('w/1');
    expect(plain(back), plain(await first.finds('w/1')), reason: 'a restart');
    expect(back[a.store]!.products.single.buy, a.buy, reason: 'no answer: what it had stays');
    expect(back['myntra']!.products.single.id, 'e', reason: 'the last answer, not a history');

    wants.removeLast();
    clock = now.add(const Duration(minutes: 11));
    await engine().tidyFinds();
    expect(await savedNames('finds-'), hasLength(1), reason: 'the deleted want’s went');
    final text = File('${dir.path}/${(await savedNames('finds-')).single}').readAsStringSync();
    expect((await engine().finds('w/1'))[a.store]!.products.single.price, 0);
    expect(text, isNot(contains('${a.price}')), reason: 'a Shopify price is not on the disk past its 10 minutes');
    expect(text, isNot(contains(a.buy.values.first)));
    expect(text, contains('${finds['e']!.price}'), reason: 'Myntra’s price is 6 minutes old');

    File('${dir.path}/${(await savedNames('finds-')).single}').writeAsStringSync('{"myntra": {"at": "2026');
    expect(await engine().finds('w/1'), isEmpty, reason: 'broken: asked again');
  });

  test('wants.json: what a messy, broken or missing file reads as', () {
    for (final c in section('files')) {
      Object reads;
      try {
        reads = jsonDecode(ShopData.decode(c['text'] as String?).encode()) as Object;
      } on FormatException {
        reads = 'unreadable';
      }
      pin(c, 'reads', reads);
    }
  });

  test('prices, sizes, the cart links and the order of the finds', () {
    void pinAll(String name, Object value) {
      if (update) cases[name] = value;
      expect(cases[name], value, reason: name);
    }

    pinAll('sizeLists', kSizes);
    pinAll('cod', kCod);
    pinAll('sorts', {for (final s in Sort.values) s.name: s.label});
    for (final c in section('prices')) {
      pin(c, 'line', priceLine(want(c['want'])));
    }
    for (final c in section('sizeGroups')) {
      pin(c, 'group', sizeGroup(c['words'] as String));
      expect(kSizes, contains(c['group']));
    }
    for (final c in section('fits')) {
      pin(c, 'fits', fitsSize(c['has'] as String, c['size'] as String));
    }
    final finds = {for (final j in section('finds')) j['id'] as String: product(j)};
    const byChest = Product(store: 'myntra', id: 'n', name: 'Shirt', url: 'https://example.com/n', price: 999, sizes: ['38', '40', '42', '44', '46']);
    for (final c in section('mine')) {
      final p = finds[c['find']] ?? byChest, w = want(c['want']);
      pin(c, 'mine', mySizes(p, w));
      pin(c, 'in', inSize(p, w));
    }
    final zara = Product(store: 'zara', id: 'z', name: 'Shirt', url: 'https://example.com/z', price: 999);
    expect((noSizes(zara), inSize(zara, Want(id: 'w', words: 'x', size: 'M')), inSize(zara, Want(id: 'w', words: 'x'))), (true, false, true));
    final shirts = read(fixtures[kRareRabbit]!), all = readShopify(kRareRabbit, 'thehouseofrare.com', shirts, Want(id: 'w', words: 'shirt'));
    expect(all, isNotEmpty);
    expect(readShopify(kRareRabbit, 'thehouseofrare.com', shirts.replaceAll(RegExp(r'"availableForSale":\s*true'), '"availableForSale": false'), Want(id: 'w', words: 'shirt')), isEmpty,
        reason: 'sold out: nothing to buy');
    for (final (named, carts) in const [('Size', 3), ('Trunk', 0)]) {
      final set = readShopify(kRareRabbit, 'thehouseofrare.com', read('shop_fixtures/rarerabbit_cart.json').replaceAll('"name":"Size"', '"name":"$named"'), Want(id: 'w', words: 'shirt'));
      expect((set.length, set.where((p) => p.buy.isNotEmpty).length), (3, carts), reason: 'a choice that isn’t called Size: nothing goes in the cart unasked');
    }
    for (final c in section('carts')) {
      final p = finds[c['find']]!, size = c['size'] as String, cart = cartLink(p, size), now = cartLink(p, size, now: true);
      pin(c, 'links', [cart?.toString(), now?.toString()]);
      for (final u in [cart, now].nonNulls) {
        expect(('shopify:${u.host}', u.scheme), (p.store, 'https'), reason: 'the shop’s own page, nowhere else');
      }
    }
    for (final c in section('kept')) {
      final p = finds[c['find']]!, at = DateTime.parse(c['at'] as String), old = p.aged(at);
      pin(c, 'fresh', isFresh(at, now));
      pin(c, 'left', [old.price, old.mrp, old.sizes, old.sizesInStock, old.buy]);
      pin(c, 'line', priceSeen(old, now));
      expect(priceSeen(p, now), rupees(p.price));
      expect(sift([old, finds['c']!], Want(id: 'w', words: 'shirt'), sort: Sort.low).first.id, old.price == 0 ? 'c' : 'd', reason: 'no price: last');
    }
    expect(sameAsk(Want(id: 'a', words: 'Blue  jeans ', count: 4, lastChecked: now), Want(id: 'b', words: 'blue jeans')), isTrue);
    expect(sameAsk(Want(id: 'a', words: 'blue jeans', maxPrice: 900), Want(id: 'b', words: 'blue jeans')), isFalse);
    expect(Want(id: 'w', words: 'x').toJson().keys, isNot(contains('buy')));
    for (final c in section('sifts')) {
      final by = c['by'] as Map<String, dynamic>;
      pin(c, 'order', [
        for (final p in sift([...finds.values], want(c['want']),
            sort: Sort.values.byName(by['sort'] as String? ?? 'match'),
            store: by['store'] as String?,
            type: by['type'] as String?,
            colour: by['colour'] as String?,
            sale: by['sale'] == true,
            cod: by['cod'] == true,
            goes: (p) => 'defabc'.indexOf(p.id))) // any made-up count
          p.id
      ]);
    }
  });

  test('store links: the store\'s own search page, the price where its link takes it', () {
    for (final c in section('links')) {
      final store = c['store'] as String, url = storeLink(store, want(c['want']));
      expect(url.scheme, 'https');
      pin(c, 'url', '$url');
    }
    for (final s in [...kReadStores, ...kLinkStores]) {
      expect(kStoreNames[s], isNotNull, reason: s);
      expect(storeLink(s, Want(id: 'x', words: 'shirt')).host, isNot('www.google.com'), reason: 'every store has its own link: $s');
    }
    for (final c in section('asks')) {
      final w = want(c['want']), to = storesFor(w);
      pin(c, 'stores', to);
      expect(to.where((s) => s.startsWith('shopify:')).length, lessThanOrEqualTo(8), reason: 'a search asks 8 Shopify shops at most');
    }
    for (final c in section('alsoLookOn')) {
      pin(c, 'stores', alsoLookOn(want(c['want']), on: (c['on'] as List?)?.cast<String>().toSet()));
    }
  });

  test('closet match: the look of built-in pieces, own pieces and store products', () {
    final closet = closetWithPieces();
    final looks = <String, Object?>{for (final g in closet.values.expand((l) => l)) g.id: lookJson(readLook(g))};
    if (update) {
      cases['builtInLooks'] = looks;
    } else {
      expect(looks, cases['builtInLooks']);
    }
    for (final g in startingCloset().values.expand((l) => l)) {
      final l = readLook(g);
      expect(l.type, isNotNull, reason: 'every built-in piece reads as a type: ${g.id}');
      expect(l.colour, isNotNull, reason: 'and a colour: ${g.id}');
      expect(slotOf(l.type), closet.entries.firstWhere((e) => e.value.contains(g)).key, reason: 'in its own place: ${g.id}');
    }
    expect(readLook('not a piece'), (type: null, colour: null, pattern: null));
    for (final c in section('matches')) {
      final p = product(c['product'] as Map<String, dynamic>);
      final goes = goesWith(p, closet);
      expect(goes.map((g) => slotOf(readLook(g).type)), isNot(contains(slotOf(readLook(p).type))), reason: 'only the other places');
      pin(c, 'look', lookJson(readLook(p)));
      pin(c, 'goesWith', [for (final g in goes) g.id]);
      pin(c, 'alreadyOwn', alreadyOwn(p, closet)?.id);
    }
  });
}
