// Finding something to buy: wants, the stores Ambara may read, and how a find sits with the closet.
// Plain requests from the phone, one per store per search, each saying who it is. The website gets the same
// readers in web/components/closet/shop.ts; both are pinned by test/shop_cases.json (docs/shopping/TRD.md §3, §4).
// link.dart (a part of this file: same sending rules, same JSON helpers) reads one product's own page.
//
// ponytail: Want keeps the ids it showed, not a list of finds (TRD's `last`): the results are asked for again anyway.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute, Uint8List;
import 'package:http/http.dart' as http;

import 'closet_store.dart' show forgetSaved, keepAside, loadSaved, readSaved, savedNames, writeSaved;
import 'cutout.dart' show Classes, Mask, hasPerson, kColours, kPatterns, maskArea, maskBox;
import 'garment.dart';
import 'stylist.dart';
import 'taste.dart' show pieceWords;
import 'weather.dart' show DayWeather;

part 'link.dart';

/// Every store request says who it is, and nothing else about the phone.
const kShopAgent = 'Ambara/1.0 (personal wardrobe app)';
const kShopTimeout = Duration(seconds: 12);

/// Tier A: Shopify's own Storefront API, free and allowed.
const kRareRabbit = 'shopify:thehouseofrare.com';

/// The stores Ambara reads, tier A first. The tier B ones ([kTierB]) each have a switch, all on unless switched off.
const kReadStores = [
  kRareRabbit,
  'shopify:vahro.in',
  'shopify:www.bonkerscorner.com',
  'shopify:thebearhouse.com',
  'shopify:nobero.com',
  'shopify:www.powerlook.in',
  'shopify:levi.in',
  'shopify:spykar.com',
  'shopify:shop.timexindia.com',
  'shopify:www.gonoise.com',
  'shopify:heelium.in',
  'shopify:socksxpress.com',
  'shopify:www.mintandoak.in',
  'shopify:soxytoes.com',
  'shopify:www.jockey.in',
  'shopify:xyxxcrew.com',
  'shopify:bummer.in',
  'shopify:freecultr.com',
  'myntra',
  'hm',
  'uniqlo',
  'zara',
  'flipkart',
  'bewakoof',
  'souledstore',
  'mango',
  'snitch',
  'nike',
  'adidas',
  'underarmour',
  'bershka',
  'marksandspencer',
  'titan',
  'fastrack',
  'fossil',
  'casio',
];
const kTierB = {'myntra', 'hm', 'uniqlo', 'zara', 'flipkart'};

/// Brands whose own sites keep programs out, searched where they also sell: at Myntra, one request each, under its name
/// for them (its own brand filter's, 2 Dec 2026). Their switch is Myntra's, and so is a no (NOTES ADR-50).
const kAtMyntra = {
  'bewakoof': ['Bewakoof', 'Bewakoof Heavy Duty', 'Bewakoof Plus', 'Bewakoof AIR'],
  'souledstore': ['The Souled Store'],
  'mango': ['MANGO MAN', 'MANGO', 'MANGO MNG'],
  'snitch': ['Snitch'],
  'nike': ['Nike'],
  'adidas': ['ADIDAS', 'ADIDAS Originals'],
  'underarmour': ['UNDER ARMOUR'],
  'bershka': ['Bershka'],
  'marksandspencer': ['Marks & Spencer'],
  'titan': ['Titan'],
  'fastrack': ['Fastrack'],
  'fossil': ['Fossil'],
  'casio': ['CASIO'],
};

/// The store that answers for [store]: itself, or Myntra.
String servedBy(String store) => kAtMyntra.containsKey(store) ? 'myntra' : store;

/// "Zara", "Nike at Myntra": where a find of [store] is sold.
String soldAt(String store) => (kStoreNames[store] ?? store) + (kAtMyntra.containsKey(store) ? ' at Myntra' : '');

/// Whether the Settings switches let [store] be read ([on] null: all of them).
bool isOn(String store, Set<String>? on) => on == null || !kTierB.contains(servedBy(store)) || on.contains(servedBy(store));

/// Tier C: they refuse programs and sell nowhere Ambara may read. Picked like the others, they are a button on the results
/// that opens their own search page ([storeLink]): on the phone inside Ambara, read only on the owner's tap (ADR-57).
const kLinkStores = ['amazon', 'ajio', 'nykaa', 'tatacliq'];

/// What a shop sells, for the ones that don't sell everything: a want for a watch is never sent to a shirt shop, so a
/// search asks 8 Shopify shops at most. A store not listed here is asked for anything.
const kSells = {
  'shopify:vahro.in': {'clothes'},
  'shopify:www.bonkerscorner.com': {'clothes'},
  'shopify:thebearhouse.com': {'clothes'},
  'shopify:nobero.com': {'clothes'},
  'shopify:www.powerlook.in': {'clothes'},
  'shopify:levi.in': {'clothes'},
  'shopify:spykar.com': {'clothes'},
  'shopify:shop.timexindia.com': {'watch'},
  'shopify:www.gonoise.com': {'watch'},
  'shopify:heelium.in': {'socks'},
  'shopify:socksxpress.com': {'socks'},
  'shopify:www.mintandoak.in': {'socks'},
  'shopify:soxytoes.com': {'socks'},
  'shopify:www.jockey.in': {'innerwear', 'socks'},
  'shopify:xyxxcrew.com': {'innerwear'},
  'shopify:bummer.in': {'innerwear'},
  'shopify:freecultr.com': {'innerwear'},
  'bewakoof': {'clothes', 'shoes', 'innerwear'},
  'souledstore': {'clothes', 'shoes', 'socks', 'innerwear'},
  'mango': {'clothes', 'shoes'},
  'snitch': {'clothes', 'shoes'},
  'nike': {'clothes', 'shoes', 'socks'},
  'adidas': {'clothes', 'shoes', 'socks'},
  'underarmour': {'clothes', 'shoes', 'socks', 'innerwear'},
  'bershka': {'clothes', 'shoes'},
  'marksandspencer': {'clothes', 'shoes', 'socks', 'innerwear'},
  'titan': {'watch'},
  'fastrack': {'watch'},
  'fossil': {'watch'},
  'casio': {'watch'},
};

/// Men's shops: not asked for a want for women.
const kMensShops = {'shopify:vahro.in', 'shopify:thebearhouse.com', 'shopify:www.powerlook.in', 'shopify:xyxxcrew.com'};

const kStoreNames = {
  kRareRabbit: 'Rare Rabbit',
  'shopify:vahro.in': 'Vahro',
  'shopify:www.bonkerscorner.com': 'Bonkers Corner',
  'shopify:thebearhouse.com': 'The Bear House',
  'shopify:nobero.com': 'Nobero',
  'shopify:www.powerlook.in': 'Powerlook',
  'shopify:levi.in': 'Levi’s',
  'shopify:spykar.com': 'Spykar',
  'shopify:shop.timexindia.com': 'Timex',
  'shopify:www.gonoise.com': 'Noise',
  'shopify:heelium.in': 'Heelium',
  'shopify:socksxpress.com': 'SocksXpress',
  'shopify:www.mintandoak.in': 'Mint & Oak',
  'shopify:soxytoes.com': 'SoxyToes',
  'shopify:www.jockey.in': 'Jockey',
  'shopify:xyxxcrew.com': 'XYXX',
  'shopify:bummer.in': 'Bummer',
  'shopify:freecultr.com': 'Freecultr',
  'myntra': 'Myntra',
  'hm': 'H&M',
  'uniqlo': 'Uniqlo',
  'zara': 'Zara',
  'flipkart': 'Flipkart',
  'amazon': 'Amazon',
  'ajio': 'Ajio',
  'nykaa': 'Nykaa Fashion',
  'tatacliq': 'Tata CLiQ',
  'bewakoof': 'Bewakoof',
  'souledstore': 'The Souled Store',
  'mango': 'Mango',
  'snitch': 'Snitch',
  'nike': 'Nike',
  'adidas': 'Adidas',
  'underarmour': 'Under Armour',
  'bershka': 'Bershka',
  'marksandspencer': 'Marks & Spencer',
  'titan': 'Titan',
  'fastrack': 'Fastrack',
  'fossil': 'Fossil',
  'casio': 'Casio',
};

/// One store result, kept with its want until the next one ([aged], ADR-43). [image] is the store's own https link,
/// shown from there and never downloaded.
class Product {
  const Product({
    required this.store,
    required this.id,
    required this.name,
    required this.url,
    required this.price,
    this.brand,
    this.image,
    this.images = const [],
    this.mrp,
    this.sizes = const [],
    this.sizesInStock = false,
    this.colour,
    this.type,
    this.gender,
    this.rating,
    this.listed,
    this.buy = const {},
    this.seen,
  });

  final String store, id, name, url;
  final String? brand, image;

  /// Its other pictures, where the search says them and they are of this very colour (a Shopify product in one colour):
  /// for the model.
  final List<String> images;

  /// Rupees, what you pay now (0: no longer known, see [aged]); [mrp] is the struck-through price (null when there is none).
  final int price;
  final int? mrp;
  final List<String> sizes;

  /// false: [sizes] are the sizes offered, not the ones in stock (Uniqlo's search).
  final bool sizesInStock;

  /// The store's own words ("LIGHT OFFWHITE", "Shirts", "Men"); [readLook] turns them into Ambara's.
  final String? colour, type, gender;

  /// Out of 5, where the store says it (Myntra).
  final double? rating;

  /// When the shop put it up ("2026-02-12T06:15:07Z"), where it says so (the Shopify shops).
  final String? listed;

  /// Size → the Shopify variant to put in the shop's cart ([cartLink]); '' when the thing has no sizes.
  final Map<String, String> buy;

  /// A kept find whose price isn't from just now: when the store said it.
  final DateTime? seen;

  /// How a want remembers it: "myntra:32364224".
  String get key => '${servedBy(store)}:$id'; // a brand's find at Myntra is the same one as Myntra's own

  Map<String, Object?> toJson() => {
        'store': store,
        'id': id,
        'name': name,
        'url': url,
        if (brand != null) 'brand': brand,
        if (image != null) 'image': image,
        if (images.isNotEmpty) 'images': images,
        'price': price,
        if (mrp != null) 'mrp': mrp,
        'sizes': sizes,
        'sizesInStock': sizesInStock,
        if (colour != null) 'colour': colour,
        if (type != null) 'type': type,
        if (gender != null) 'gender': gender,
        if (rating != null) 'rating': rating,
        if (listed != null) 'listed': listed,
        if (buy.isNotEmpty) 'buy': buy,
      };

  /// The same find, under [store]'s name.
  Product of(String store) => Product(
        store: store,
        id: id,
        name: name,
        url: url,
        price: price,
        brand: brand,
        image: image,
        images: images,
        mrp: mrp,
        sizes: sizes,
        sizesInStock: sizesInStock,
        colour: colour,
        type: type,
        gender: gender,
        rating: rating,
        listed: listed,
        buy: buy,
        seen: seen,
      );

  /// null when [j] isn't a find (never a crash).
  static Product? fromJson(Object? j) {
    final m = _map(j), store = _str(m?['store']), id = _str(m?['id']), name = _str(m?['name']), url = _https(m?['url']), price = _int(m?['price']);
    if (m == null || store == null || id == null || name == null || url == null || price == null) return null;
    return Product(
      store: store,
      id: id,
      name: name,
      url: url,
      price: price,
      brand: _str(m['brand']),
      image: _https(m['image']),
      images: [for (final i in _list(m['images'])) if (_https(i) case final u?) u],
      mrp: _int(m['mrp']),
      sizes: [for (final s in _list(m['sizes'])) if (s is String) s],
      sizesInStock: m['sizesInStock'] == true,
      colour: _str(m['colour']),
      type: _str(m['type']),
      gender: _str(m['gender']),
      rating: switch (m['rating']) { final num n => n.toDouble(), _ => null },
      listed: _str(m['listed']),
      buy: {for (final e in (_map(m['buy']) ?? const {}).entries) if (e.value case final String v) e.key: v},
    );
  }

  /// A kept find once it isn't [isFresh] any more ([at]: when it came): its sizes are only the ones offered; at a Shopify
  /// shop the price and the cart numbers are gone, another store's price says when it was seen.
  Product aged(DateTime at) {
    final gone = store.startsWith('shopify:');
    return Product(
      store: store,
      id: id,
      name: name,
      url: url,
      price: gone ? 0 : price,
      brand: brand,
      image: image,
      images: images,
      mrp: gone ? null : mrp,
      sizes: sizes,
      colour: colour,
      type: type,
      gender: gender,
      rating: rating,
      listed: listed,
      seen: gone ? null : at,
    );
  }
}

/// Each find once: what Myntra's own search and a brand's both have stands under the brand.
List<Product> once(Iterable<Product> finds) {
  final brands = {for (final p in finds) if (kAtMyntra.containsKey(p.store)) p.key};
  return [for (final p in finds) if (p.store != 'myntra' || !brands.contains(p.key)) p];
}

/// The same search, typed again: the want there is opens, with its finds, instead of a second one like it.
bool sameAsk(Want a, Want b) {
  String ask(Want w) => jsonEncode([w.words.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' '), w.minPrice, w.maxPrice, w.size, w.forWhom, [...w.stores]..sort()]);
  return ask(a) == ask(b);
}

/// What a want keeps of each store: its last answer and when it came, never a history.
typedef Finds = Map<String, ({DateTime at, List<Product> products})>;

/// Still as the store had it: shown whole, and the store isn't asked again. Shopify's terms let a price stand for 10 minutes.
bool isFresh(DateTime at, DateTime now) => now.difference(at).abs() < const Duration(minutes: 10);

/// "₹1,299", "₹1,299 at 15:10", "₹1,299 on 2 Dec"; "" once it is no longer known.
String priceSeen(Product p, DateTime now) {
  final t = p.seen;
  if (p.price == 0 || t == null) return p.price == 0 ? '' : rupees(p.price);
  String two(int n) => '$n'.padLeft(2, '0');
  final today = (t.year, t.month, t.day) == (now.year, now.month, now.day);
  return '${rupees(p.price)} ${today ? 'at ${two(t.hour)}:${two(t.minute)}' : 'on ${t.day} ${'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' ')[t.month - 1]}'}';
}

String encodeFinds(Finds finds) => jsonEncode({
      for (final MapEntry(key: store, value: f) in finds.entries)
        store: {'at': f.at.toIso8601String(), 'products': [for (final p in f.products) p.toJson()]}
    });

/// What can be read of it; none of a broken file: the stores are asked again.
Finds decodeFinds(String? text) {
  try {
    return {
      for (final MapEntry(key: store, value: f) in (_map(jsonDecode(text ?? '{}')) ?? const {}).entries)
        if (DateTime.tryParse('${_map(f)?['at']}') case final at?)
          store: (at: at, products: [for (final p in _list(_map(f)?['products'])) if (Product.fromJson(p) case final p?) p]),
    };
  } on FormatException {
    return {};
  }
}

/// Something the owner wants: kept in wants.json until deleted (its finds in a file of their own, [Finds]).
class Want {
  Want(
      {required this.id,
      required this.words,
      this.minPrice,
      this.maxPrice,
      this.size,
      this.forWhom,
      Set<String>? stores,
      this.lastChecked,
      this.count = 0,
      this.shown,
      this.fresh = const {}})
      : stores = stores ?? {...kReadStores};

  final String id, words;
  final int? minPrice, maxPrice;
  final String? size;

  /// 'men' or 'women'; null = both.
  final String? forWhom;

  /// The stores this want is searched in (tier C and switched-off ones are skipped anyway).
  final Set<String> stores;
  final DateTime? lastChecked;

  /// How many results the last search found.
  final int count;

  /// "store:id" of the finds its results screen showed, the latest first and 300 at most; null: not known yet (a want
  /// of an earlier version), so its first re-check marks nothing new. [fresh]: found by a re-check and not shown since.
  final Set<String>? shown;
  final Set<String> fresh;

  Want _at(DateTime at, int found, Set<String>? shown, Set<String> fresh) => Want(
      id: id,
      words: words,
      minPrice: minPrice,
      maxPrice: maxPrice,
      size: size,
      forWhom: forWhom,
      stores: stores,
      lastChecked: at,
      count: found,
      shown: shown,
      fresh: fresh);

  /// Searched on its results screen, where the owner saw [ids] ("store:id"): nothing is new any more.
  Want checked(int found, DateTime at, [Iterable<String> ids = const []]) => _at(at, found, {...ids, ...?shown}.take(300).toSet(), const {});

  /// Searched again by itself ([answered]: the stores that did answer): what was never shown is new.
  Want rechecked(Iterable<String> ids, Set<String> answered, DateTime at) => shown == null
      ? _at(at, ids.length, ids.take(300).toSet(), const {})
      : _at(at, ids.length, shown, {
          // a store that didn't answer this time keeps what it had
          for (final k in fresh) if (!answered.any((s) => k.startsWith('$s:'))) k,
          for (final k in ids) if (!shown!.contains(k)) k,
        }.take(300).toSet());

  Map<String, Object?> toJson() => {
        'id': id,
        'words': words,
        if (minPrice != null) 'minPrice': minPrice,
        if (maxPrice != null) 'maxPrice': maxPrice,
        if (size != null) 'size': size,
        if (forWhom != null) 'forWhom': forWhom,
        'stores': [for (final s in [...kReadStores, ...kLinkStores]) if (stores.contains(s)) s],
        if (lastChecked != null) 'lastChecked': lastChecked!.toIso8601String(),
        'count': count,
        if (shown != null) 'shown': [...shown!],
        if (fresh.isNotEmpty) 'fresh': [...fresh],
      };

  // ponytail: a want from before the brands could be picked has them all if it had Myntra; take this out in 2027
  static Set<String>? _withBrands(Set<String>? stores, DateTime? at) {
    final added = {...kAtMyntra.keys, ...kLinkStores};
    return stores != null && stores.contains('myntra') && (at?.isBefore(DateTime(2026, 12, 4)) ?? false) && !stores.any(added.contains)
        ? {...stores, ...added}
        : stores;
  }

  /// null when [j] isn't a want (never a crash).
  static Want? fromJson(Object? j) {
    final m = _map(j), id = _str(m?['id']), words = _str(m?['words']);
    if (m == null || id == null || words == null) return null;
    final who = _str(m['forWhom']), at = DateTime.tryParse(_str(m['lastChecked']) ?? '');
    Set<String> ids(Object? o) => {for (final s in _list(o).take(300)) if (s is String) s};
    return Want(
      id: id,
      words: words,
      minPrice: _int(m['minPrice']),
      maxPrice: _int(m['maxPrice']),
      size: _str(m['size']),
      forWhom: who == 'men' || who == 'women' ? who : null,
      stores: _withBrands(m['stores'] is List ? {for (final s in m['stores'] as List) if (s is String) s} : null, at),
      lastChecked: at,
      count: _int(m['count']) ?? 0,
      shown: m['shown'] is List ? ids(m['shown']) : null,
      fresh: ids(m['fresh']),
    );
  }
}

/// A Zara category Ambara can ask for: [id] is the one to request (its "view all" when it has one).
typedef ZaraCat = ({int id, String section, String name, String parent});

/// What wants.json holds: the wants, the stores that said no (until when), Zara's weekly category list, the
/// Settings → Shopping switches, and the size last picked of each kind of thing.
/// [find] of the want [want], in [size] (null: not known): its shop was opened [at].
typedef Went = ({String want, Product find, String? size, DateTime at});

class ShopData {
  ShopData({List<Want>? wants, Map<String, DateTime>? blockedUntil, this.zara, this.on, this.shopping = true, Map<String, String>? sizes})
      : wants = wants ?? [],
        blockedUntil = blockedUntil ?? {},
        sizes = sizes ?? {};

  /// What to go on with when wants.json can't be read: who said no isn't known, so every store is left alone today.
  ShopData.unread(DateTime now) : this(blockedUntil: {for (final s in kReadStores) s: nextMidnight(now)});

  final List<Want> wants;
  final Map<String, DateTime> blockedUntil;

  /// [sizeGroup] → one of its [kSizes], where the form starts next time (the site keeps its own in localStorage).
  final Map<String, String> sizes;
  ({DateTime at, List<ZaraCat> list})? zara;

  /// The tier B stores switched on (null: all five, the owner's choice of 1 Dec 2026).
  Set<String>? on;

  /// Shopping switched off: no store is asked anything.
  bool shopping;

  /// The tier B stores whose terms were told at their first search (the site keeps its own in localStorage).
  final told = <String>{};

  /// Those among [stores] searched for the first time: told now, once.
  List<String> firstTime(Iterable<String> stores) => [for (final s in stores.map(servedBy).toSet()) if (kTierB.contains(s) && told.add(s)) s];

  /// The find whose shop was opened last, until the owner says whether it was bought (ADR-51; the site keeps its own in the
  /// tab). On the disk, as Android may close Ambara while the shop is open.
  Went? went;

  String encode() => jsonEncode({
        'wants': [for (final w in wants) w.toJson()],
        'blockedUntil': {for (final e in blockedUntil.entries) e.key: e.value.toIso8601String()},
        if (!shopping) 'shopping': false,
        if (on case final on?) 'on': [for (final s in kTierB) if (on.contains(s)) s],
        if (told.isNotEmpty) 'told': [...told],
        if (sizes.isNotEmpty) 'sizes': sizes,
        if (went case final w?) 'went': {'want': w.want, 'find': w.find.toJson(), 'size': w.size, 'at': w.at.toIso8601String()},
        if (zara case final z?)
          'zara': {
            'at': z.at.toIso8601String(),
            'list': [for (final c in z.list) {'id': c.id, 'section': c.section, 'name': c.name, 'parent': c.parent}],
          },
      });

  /// Nothing saved yet (null) reads as empty; text that can't be read throws, so nobody takes it for an empty list and
  /// writes that over it. A want or a time in it that isn't one is left out.
  static ShopData decode(String? text) {
    final m = _map(jsonDecode(text ?? '{}')) ?? (throw const FormatException('Not what Ambara saves'));
    final z = _map(m['zara']), at = DateTime.tryParse(_str(z?['at']) ?? '');
    final w = _map(m['went']), find = Product.fromJson(w?['find']), want = _str(w?['want']), since = DateTime.tryParse(_str(w?['at']) ?? '');
    return ShopData(
      wants: [for (final w in _list(m['wants'])) if (Want.fromJson(w) case final w?) w],
      blockedUntil: {
        for (final e in (_map(m['blockedUntil']) ?? const {}).entries)
          if (DateTime.tryParse('${e.value}') case final t?) e.key: t,
      },
      zara: at == null
          ? null
          : (
              at: at,
              list: [
                for (final c in _list(z?['list']))
                  if (_map(c) case final c? when _int(c['id']) != null)
                    (id: _int(c['id'])!, section: _str(c['section']) ?? '', name: _str(c['name']) ?? '', parent: _str(c['parent']) ?? ''),
              ]
            ),
      on: m['on'] is List ? {for (final s in m['on'] as List) if (kTierB.contains(s)) s as String} : null,
      shopping: m['shopping'] != false,
      sizes: {
        for (final e in (_map(m['sizes']) ?? const {}).entries)
          if (kSizes[e.key]?.contains(e.value) ?? false) e.key: e.value as String,
      },
    )
      ..went = find == null || want == null || since == null ? null : (want: want, find: find, size: _str(w?['size']), at: since)
      ..told.addAll([for (final s in _list(m['told'])) if (kTierB.contains(s)) s as String]);
  }
}

/// wants.json, or (it can't be read and is moved aside) no wants and no store asked today; [now]: what time it is.
Future<ShopData> loadShop([DateTime? now]) async {
  try {
    var whole = true; // a single want that can't be read would be gone with the next save
    final d = await loadSaved('wants.json', (text) {
      final d = ShopData.decode(text);
      whole = d.wants.length == _list(_map(jsonDecode(text))?['wants']).length;
      return d;
    });
    if (!whole) await keepAside('wants.json').then((_) => saveShop(d!));
    return d ?? ShopData();
  } catch (_) {
    final d = ShopData.unread(now ?? DateTime.now());
    await saveShop(d).catchError((Object _) {}); // or a restart would ask them all again
    return d;
  }
}
Future<void> saveShop(ShopData d) => writeSaved('wants.json', d.encode());

/// found: the store answered (maybe with nothing); refused: it said no, so it is left alone until midnight;
/// failed: no answer or an unreadable one; blocked: it said no earlier today; later: Zara's category list came
/// this time, its products come next time.
enum ShopOutcome { found, refused, failed, blocked, later }

class StoreAnswer {
  const StoreAnswer(this.store, this.outcome, [this.products = const []]);
  final String store;
  final ShopOutcome outcome;
  final List<Product> products;
}

/// One request to a store, as sent: the Ambara user agent and only the headers the store needs.
class ShopAsk {
  const ShopAsk(this.url, {this.headers = const {}, this.body});
  final Uri url;
  final Map<String, String> headers;
  final String? body;

  Map<String, String> get sent => {'User-Agent': kShopAgent, ...headers};

  /// Sends exactly [sent]. A moved page is followed here (5 times at most), only on the same host ([hosts]: or one of
  /// these) and never to a page robots.txt keeps bots from ([keptOut]): the client's own following goes anywhere, as
  /// "Dart/3.6 (dart:io)". [enough]: stop at such an address instead of asking for it (the answer is then its 3xx).
  Future<http.Response> send(http.Client c, {Set<String>? hosts, bool Function(Uri)? enough}) async {
    var at = url;
    for (var hops = 0;; hops++) {
      final r = http.Request(body == null ? 'GET' : 'POST', at)
        ..followRedirects = false
        ..headers.addAll(sent);
      if (body case final b?) r.body = b;
      final res = await http.Response.fromStream(await c.send(r));
      final to = res.headers['location'];
      if (body != null || to == null || res.statusCode < 301 || res.statusCode > 308 || hops == 5) return res;
      at = at.resolve(to);
      if (enough?.call(at) ?? false) return res;
      if (at.scheme != 'https' || !(hosts?.contains(at.host) ?? at.host == url.host) || keptOut(at)) {
        throw http.ClientException('Sent elsewhere', at);
      }
    }
  }

  Map<String, Object?> toJson() => {
        'method': body == null ? 'GET' : 'POST',
        'url': '$url',
        'headers': sent,
        if (body != null) 'body': jsonDecode(body!),
      };
}

/// The local midnight after [t]: how long a store that said no is left alone.
DateTime nextMidnight(DateTime t) => DateTime(t.year, t.month, t.day + 1);

final _kinds = RegExp(r'\b(?:(socks?|stockings?)|((?:smart)?watch(?:es)?)'
    r'|(innerwear|underwear|briefs?|boxers?|trunks?|vests?|bras?|panty|panties|thermals?)'
    r'|(shoes?|sneakers?|trainers?|loafers?|sandals?|slippers?|boots?|slides?))\b');

/// What [words] ask for, as [kSells] says it.
// ponytail: the first such word decides ("sweater vest" counts as innerwear); the stores that sell everything are asked anyway.
String kindOf(String words) {
  final m = _kinds.firstMatch(words.toLowerCase());
  return m == null ? 'clothes' : m[1] != null ? 'socks' : m[2] != null ? 'watch' : m[3] != null ? 'innerwear' : 'shoes';
}

/// Whether [store] sells what [w] asks for, to the people it is for.
bool sellsIt(String store, Want w) =>
    (kSells[store]?.contains(kindOf(w.words)) ?? true) && !(w.forWhom == 'women' && kMensShops.contains(store));

/// The stores [w] is searched in: its own that sell such a thing, never a tier C one, and a tier B one only while
/// switched [on] (null = all on, the owner's choice of 1 Dec 2026), nor one whose robots.txt keeps bots from the page
/// for these words ("zara" at Myntra).
List<String> storesFor(Want w, {Set<String>? on}) => [
      for (final s in kReadStores)
        if (w.stores.contains(s) && sellsIt(s, w) && isOn(s, on))
          if (askFor(s, w)?.url case final u when u == null || !keptOut(u)) s,
    ];

/// "Also look on": every store that sells it and isn't searched for [w] (switched off or left out of the want), then
/// the tier C ones.
List<String> alsoLookOn(Want w, {Set<String>? on}) {
  final read = storesFor(w, on: on);
  return [for (final s in [...kReadStores, ...kLinkStores]) if (!read.contains(s) && sellsIt(s, w)) s];
}

/// Runs wants against the stores. [save] defaults to wants.json, and the finds then have files too; with another [save]
/// they last as long as the engine. Tests pass their own [client] and [clock].
class ShopEngine {
  ShopEngine(this.data, {http.Client? client, DateTime Function()? clock, Future<void> Function(ShopData)? save})
      : client = client ?? http.Client(),
        now = clock ?? DateTime.now,
        _save = save ?? saveShop,
        _disk = save == null;

  final ShopData data;
  final http.Client client;

  /// Today's weather when it is known (main.dart), for what ChatGPT is told (chatgpt_sheet.dart); no store gets it.
  DayWeather? Function()? weather;

  /// A find was bought, in a size (null: not known), or is [owned] already: main.dart makes the piece and hangs it.
  /// Without it nobody asks.
  void Function(Product find, String? size, {bool owned})? bought;
  final DateTime Function() now;
  final Future<void> Function(ShopData) _save;
  final bool _disk;

  static Future<ShopEngine> open({http.Client? client, DateTime Function()? clock}) async {
    final e = ShopEngine(await loadShop(clock?.call()), client: client, clock: clock);
    e.tidyFinds().ignore();
    return e;
  }

  final _finds = <String, Future<Finds>>{};
  static String _file(String want) => 'finds-${Uri.encodeComponent(want)}.json';

  /// What the want [id] last found, store by store.
  Future<Finds> finds(String id) =>
      _finds[id] ??= _disk ? readSaved(_file(id)).then(decodeFinds, onError: (Object _) => decodeFinds(null)) : Future.value({});

  /// [answers] in place of what those stores had; a store that didn't answer keeps what it had. Never throws: what a full
  /// disk doesn't take is asked for again.
  Future<void> keepFinds(String id, Iterable<StoreAnswer> answers) async {
    final f = await finds(id);
    for (final a in answers) {
      if (a.outcome == ShopOutcome.found) f[a.store] = (at: now(), products: a.products);
    }
    if (_disk) await writeSaved(_file(id), encodeFinds(f)).catchError((Object _) {});
  }

  /// When the app opens: the finds of deleted wants go, and the prices that may not be kept any longer.
  // ponytail: every want's finds are read at the start, on the screen's own thread; in an isolate once there are dozens
  Future<void> tidyFinds() async {
    for (final name in await savedNames('finds-')) {
      final w = data.wants.where((w) => _file(w.id) == name).firstOrNull;
      if (w == null) {
        await forgetSaved(name);
        continue;
      }
      final f = await finds(w.id);
      await writeSaved(name, encodeFinds({
        for (final MapEntry(key: store, value: v) in f.entries)
          store: isFresh(v.at, now()) ? v : (at: v.at, products: [for (final p in v.products) p.aged(v.at)])
      }));
    }
  }

  /// Said no earlier today.
  bool blocked(String store) => data.blockedUntil[servedBy(store)]?.isAfter(now()) ?? false;

  /// Every store [w] is searched in, side by side; each answer comes as its store answers. [on] defaults to the
  /// saved switches; with Shopping off nothing is asked, and the stores in [skip] never are.
  Stream<StoreAnswer> search(Want w, {Set<String>? on, Set<String> skip = const {}}) =>
      Stream.fromFutures([if (data.shopping) for (final s in storesFor(w, on: on ?? data.on)) if (!skip.contains(s)) searchStore(s, w)]);

  /// Writes wants.json now (after a switch changes).
  Future<void> save() => _save(data);

  /// The last thing each store was asked: the next waits for it, so a no is seen before anything more is asked.
  final _asking = <String, Future<Object?>>{};

  /// [ask]s [store] after whatever is still under way there; [ask] never throws.
  Future<T> _turn<T>(String store, Future<T> Function() ask) {
    final before = _asking[store], mine = before == null ? ask() : before.then((_) => ask());
    _asking[store] = mine;
    return mine;
  }

  /// One request to [store] at most, after any still under way there. Never throws.
  Future<StoreAnswer> searchStore(String store, Want w) => _turn(servedBy(store), () => _ask(store, w));

  Future<StoreAnswer> _ask(String store, Want w) async {
    if (!kReadStores.contains(store)) return StoreAnswer(store, ShopOutcome.failed); // a link-only store is never read
    if (blocked(store)) return StoreAnswer(store, ShopOutcome.blocked);
    final z = data.zara, list = store == 'zara' && (z == null || now().difference(z.at) >= const Duration(days: 7));
    final ask = list ? zaraCategoriesAsk : askFor(store, w, zara: z?.list ?? const []);
    if (ask == null) return StoreAnswer(store, ShopOutcome.found); // no Zara category fits the words: nothing to ask
    final (outcome, body) = await _fetch(servedBy(store), ask);
    if (body == null) return StoreAnswer(store, outcome);
    try {
      // a store's page can be a megabyte: read off the screen's thread (a re-check runs while the owner scrolls)
      if (!list) return StoreAnswer(store, ShopOutcome.found, body.length < 100000 ? readResults(store, body, w) : await compute(_readOff, (store, body, w)));
      data.zara = (at: now(), list: readZaraCategories(body));
      await _save(data);
      return StoreAnswer(store, ShopOutcome.later);
    } catch (_) {
      return StoreAnswer(store, ShopOutcome.failed);
    }
  }

  /// Sends [ask] to [store], unless it said no today, and keeps a no. The body only when there is one to read.
  /// [page]: a product's own page, so 404 and 410 say it is gone, whatever words are on that page.
  Future<(ShopOutcome, String?)> _fetch(String store, ShopAsk ask, {bool page = false}) async {
    if (blocked(store)) return (ShopOutcome.blocked, null);
    if (keptOut(ask.url)) return (ShopOutcome.failed, null); // never asked: robots.txt
    final http.Response r;
    final String body;
    try {
      r = await ask.send(client).timeout(kShopTimeout);
      body = utf8.decode(r.bodyBytes, allowMalformed: true); // they all send UTF-8, not always saying so (H&M)
    } catch (_) {
      return (ShopOutcome.failed, null);
    }
    if (page && (r.statusCode == 404 || r.statusCode == 410)) return (ShopOutcome.failed, null);
    if (isRefusal(store, r.statusCode, body)) return (await _refused(store), null);
    return r.statusCode == 200 ? (ShopOutcome.found, body) : (ShopOutcome.failed, null);
  }

  /// [store] said no: on disk before anything else, so a restart keeps away too.
  Future<ShopOutcome> _refused(String store) async {
    data.blockedUntil[store] = nextMidnight(now());
    try {
      await _save(data);
    } catch (_) {}
    return ShopOutcome.refused;
  }

  bool _checking = false;
  final _tried = <String, DateTime>{};

  /// Searches again each want last checked 6 hours ago or more, one want after another (so one request per store at a
  /// time), and says [onNews] after each that was answered. Opening the app calls it, and coming back to it; a want no
  /// store answered waits an hour. What was found is kept ([keepFinds]). Never throws.
  Future<void> recheck({void Function()? onNews}) async {
    if (_checking || !data.shopping) return;
    _checking = true;
    try {
      for (final w in [...data.wants]) {
        bool within(DateTime? t, int hours) => t != null && now().difference(t) < Duration(hours: hours);
        if (within(w.lastChecked, 6) || within(_tried[w.id], 1)) continue;
        _tried[w.id] = now();
        // not the brands at Myntra, a request each: those only when the owner searches
        final found = [await for (final a in search(w, skip: kAtMyntra.keys.toSet())) if (a.outcome == ShopOutcome.found) a];
        await keepFinds(w.id, found);
        final at = data.wants.indexWhere((x) => x.id == w.id); // deleted meanwhile, or just opened: leave it
        if (found.isEmpty || at < 0 || !identical(data.wants[at], w)) continue;
        final next = w.rechecked([for (final a in found) for (final p in a.products) if (inSize(p, w)) p.key], {for (final a in found) a.store}, now());
        // the count is then the last search's at least
        data.wants[at] = w.stores.any(kAtMyntra.containsKey) ? next._at(next.lastChecked!, math.max(next.count, w.count), next.shown, next.fresh) : next;
        await _save(data).catchError((Object _) {});
        onNews?.call();
      }
    } finally {
      _checking = false;
    }
  }

  /// Keeps [w] (replacing the want with its id), newest first.
  Future<void> keep(Want w) {
    data.wants
      ..removeWhere((x) => x.id == w.id)
      ..insert(0, w);
    return _save(data);
  }

  Future<void> drop(String id) {
    data.wants.removeWhere((x) => x.id == id);
    return _save(data);
  }

  /// An import's wants join those there are, after them; the same one only once. Which came in: [dropAll] undoes it.
  /// Throws, with none of them in, when the disk doesn't take it.
  Future<Set<String>> addAll(List<Want> more) async {
    final came = [for (final w in more) if (!data.wants.any((x) => x.id == w.id || sameAsk(x, w))) w];
    final ids = {for (final w in came) w.id};
    data.wants.addAll(came);
    try {
      if (came.isNotEmpty) await _save(data);
    } catch (_) {
      data.wants.removeWhere((x) => ids.contains(x.id));
      rethrow;
    }
    return ids;
  }

  Future<void> dropAll(Set<String> ids) async {
    data.wants.removeWhere((x) => ids.contains(x.id));
    if (ids.isNotEmpty) await _save(data);
  }
}

// ---- requests -------------------------------------------------------------------------------------

/// A store that said no: 403, 429 or 430, or a page where its JSON should be (a page store: its page without the
/// results) that came as its answer (2xx) or reads as a challenge. Any other error page is a failure, not a no.
bool isRefusal(String store, int status, String body) {
  if (const {403, 429, 430}.contains(status)) return true;
  final page = _pages[store];
  final wrong = page == null ? body.trimLeft().startsWith('<') : !_marker(page).hasMatch(body);
  return wrong && ((status >= 200 && status < 300) || _challenge.hasMatch(body));
}

final _challenge = RegExp(r'just a moment|captcha|are you a human|access denied|verify you are human|unusual traffic', caseSensitive: false);

/// The stores whose search is a web page carrying its results as JSON in a script.
const _pages = {'myntra': 'window.__myx', 'flipkart': 'window.__INITIAL_STATE__'};
RegExp _marker(String name) => RegExp('${RegExp.escape(name)}\\s*=\\s*');

/// Rupees in Indian grouping: ₹999, ₹1,299, ₹12,999, ₹1,29,999.
String rupees(int n) {
  final s = '$n';
  if (s.length <= 3) return '₹$s';
  final head = s.substring(0, s.length - 3).replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+$)'), (m) => '${m[1]},');
  return '₹$head,${s.substring(s.length - 3)}';
}

/// "₹500–₹1,500", "from ₹500", "up to ₹1,500", "" without a price.
String priceLine(Want w) => switch ((w.minPrice, w.maxPrice)) {
      (final a?, final b?) => '${rupees(a)}–${rupees(b)}',
      (final a?, _) => 'from ${rupees(a)}',
      (_, final b?) => 'up to ${rupees(b)}',
      _ => '',
    };

/// What a store is asked for: the want's words, with "men" or "women" in front when it is for one of them.
String askWords(Want w) {
  final words = w.words.trim().replaceAll(RegExp(r'\s+'), ' '), who = w.forWhom;
  return who == null || _stems(words).contains(who) ? words : '$who $words';
}

String _slug(String q) => q.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');

// The search fields of a Shopify product (TRD §3). The words go in as a variable; the filters are written out.
const _shopifyQuery = 'query S(\$q: String!) @inContext(country: IN) { search(query: \$q, first: 20, types: PRODUCT, '
    'productFilters: [FILTERS], sortKey: RELEVANCE) { edges { node { ... on Product { id title handle vendor productType '
    'onlineStoreUrl publishedAt priceRange { minVariantPrice { amount currencyCode } } compareAtPriceRange { maxVariantPrice { amount } } '
    'featuredImage { url } images(first: 6) { nodes { url } } options { name optionValues { name } } variants(first: 40) { nodes { id title availableForSale image { url } '
    'price { amount } } } } } } } }';

/// Zara's category list, asked for at most once a week.
final zaraCategoriesAsk = ShopAsk(Uri.parse('https://www.zara.com/in/en/categories?ajax=true'), headers: const {'Accept': 'application/json'});

/// Myntra's price filter, '' without a price ("from 500" alone: up to a lakh).
String _myntraPrice(Want w) {
  final min = w.minPrice ?? 0, max = w.maxPrice;
  return min == 0 && max == null ? '' : '&rf=Price%3A$min.0_${max ?? 100000}.0_$min.0%20TO%20${max ?? 100000}.0';
}

/// The one request for [w] at [store] (null: nothing to ask, as when no Zara category fits). [zara] is Zara's
/// category list. Never a robots-disallowed path: no Flipkart /search?, no Zara search, no Uniqlo priceRanges.
ShopAsk? askFor(String store, Want w, {List<ZaraCat> zara = const []}) {
  final q = askWords(w), e = Uri.encodeComponent(q), min = w.minPrice, max = w.maxPrice;
  const json = {'Accept': 'application/json'}, page = {'Accept': 'text/html'};
  switch (store) {
    case final s when s.startsWith('shopify:'):
      // Rare Rabbit is the men's label of the house, Rareism the women's; the other shops go by the words.
      final house = s == kRareRabbit, vendor = !house ? null : switch (w.forWhom) { 'men' => 'RARE RABBIT', 'women' => 'RAREISM', _ => null };
      final price = [if (min != null) 'min: $min', if (max != null) 'max: $max'].join(', ');
      final filters = [if (price.isNotEmpty) '{price: {$price}}', if (vendor != null) '{productVendor: "$vendor"}'].join(', ');
      return ShopAsk(Uri.parse('https://${s.substring(8)}/api/2026-10/graphql.json'),
          headers: const {...json, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'query': _shopifyQuery.replaceFirst('FILTERS', filters),
            'variables': {'q': house ? w.words.trim() : q},
          }));
    case final s when kAtMyntra.containsKey(s):
      return ShopAsk(
          Uri.parse('https://www.myntra.com/${_slug(q)}?rawQuery=$e&f=${Uri.encodeComponent('Brand:${kAtMyntra[s]!.join(',')}')}${_myntraPrice(w)}'),
          headers: page);
    case 'myntra':
      return ShopAsk(Uri.parse('https://www.myntra.com/${_slug(q)}?rawQuery=$e${_myntraPrice(w)}'), headers: page);
    case 'hm':
      return ShopAsk(
          Uri.parse('https://api.hm.com/search-services/v1/en_in/search/resultpage?touchPoint=DESKTOP&query=$e&page=1'
              '&sort=${min == null ? 'PRICE_ASCENDING' : 'RELEVANCE'}&pageId=%2Fsearch&page-size=36'), // the cheapest 36 may all be under min
          headers: json);
    case 'uniqlo':
      // the web app's own public client id; never priceRanges (robots.txt)
      return ShopAsk(Uri.parse('https://www.uniqlo.com/in/api/commerce/v5/en/products?q=$e&offset=0&limit=36&sort=2'),
          headers: const {...json, 'x-fr-clientid': 'uq.in.web-spa'});
    case 'zara':
      final id = zaraCategoryFor(w, zara);
      return id == null ? null : ShopAsk(Uri.parse('https://www.zara.com/in/en/category/$id/products?ajax=true'), headers: json);
    case 'flipkart':
      return ShopAsk(Uri.parse('https://www.flipkart.com/q/${_slug(q)}'), headers: page); // the first 40 only: no paging
  }
  return null;
}

/// The store's own search page for [w], opened in the browser and never read by Ambara (tier C, switched-off
/// stores, and "Open {store}" when one didn't answer). The price goes in where the store's link takes it.
Uri storeLink(String store, Want w) {
  final q = askWords(w), e = Uri.encodeComponent(q), min = w.minPrice, max = w.maxPrice;
  final section = switch (w.forWhom) { 'men' => '&section=MAN', 'women' => '&section=WOMAN', _ => '' };
  return Uri.parse(switch (store) {
    final s when s.startsWith('shopify:') => 'https://${s.substring(8)}/search?q=$e&type=product',
    'myntra' => 'https://www.myntra.com/${_slug(q)}?rawQuery=$e${_myntraPrice(w)}',
    'hm' => 'https://www2.hm.com/en_in/search-results.html?q=$e',
    'uniqlo' => 'https://www.uniqlo.com/in/en/search?q=$e',
    'zara' => 'https://www.zara.com/in/en/search?searchTerm=$e$section',
    'flipkart' =>
      'https://www.flipkart.com/search?q=$e${min == null && max == null ? '' : '&p%5B%5D=facets.price_range.from%3D${min ?? 'Min'}&p%5B%5D=facets.price_range.to%3D${max ?? 'Max'}'}',
    'amazon' => 'https://www.amazon.in/s?k=$e&i=fashion${min == null ? '' : '&low-price=$min'}${max == null ? '' : '&high-price=$max'}',
    'ajio' => 'https://www.ajio.com/search/?text=$e',
    'nykaa' => 'https://www.nykaafashion.com/catalogsearch/result/?q=$e',
    'tatacliq' => 'https://www.tatacliq.com/search/?searchCategory=all&text=$e',
    'bewakoof' => 'https://www.bewakoof.com/search?q=$e',
    'souledstore' => 'https://www.thesouledstore.com/search?q=$e',
    'mango' => 'https://shop.mango.com/in/en/search/${w.forWhom ?? 'men'}/q/${Uri.encodeComponent(w.words.trim())}', // a section it must have
    'snitch' => 'https://www.snitch.com/search/$e',
    'nike' => 'https://www.nike.in/catalogsearch/result/?q=$e',
    'adidas' => 'https://www.adidas.co.in/search?q=$e',
    'underarmour' => 'https://www.underarmour.in/search?q=$e',
    'bershka' => 'https://www.bershka.com/in/en/q/$e',
    'marksandspencer' => 'https://www.marksandspencer.in/search?q=$e',
    'titan' => 'https://www.titan.co.in/search?q=$e',
    'fastrack' => 'https://www.fastrack.in/search?q=$e',
    'fossil' => 'https://www.fossil.in/search?q=$e',
    'casio' => 'https://www.casio.com/in/watches/', // it has no search address
    _ => 'https://www.google.com/search?q=$e',
  });
}

// ---- reading the answers --------------------------------------------------------------------------

/// [store]'s answer [body] as products for [w]: nothing outside its prices, of another colour or kind ([_asksFor]), or for
/// the other people, no repeats.
List<Product> readResults(String store, String body, Want w) => fitting(_read(store, body, w), w);

/// The [finds] for [w], as [readResults] says; one off a tier C store's page may be without a price (that page is read by
/// guesses).
List<Product> fitting(Iterable<Product> finds, Want w) {
  final seen = <String>{}, min = math.max(1, w.minPrice ?? 1), max = w.maxPrice, asked = _asksFor(w);
  return [
    for (final p in finds)
      if ((p.price >= min || p.price == 0 && kLinkStores.contains(p.store)) && (max == null || p.price <= max) && _forWhom(p.gender, w.forWhom) && asked(p) && seen.add(p.id)) p,
  ];
}

/// The shades a colour's plain name also asks for.
const _shades = {
  'Blue': {'Light blue', 'Navy'},
  'Green': {'Dark green', 'Olive', 'Sage'},
  'Grey': {'Light grey', 'Charcoal'},
  'Red': {'Maroon'},
  'Brown': {'Tan'},
  'Purple': {'Lilac', 'Plum'},
  'Yellow': {'Mustard'},
};

/// The colours [w]'s words name, with their shades; none: any. "Denim" and "steel" are what it is made of.
Set<String> _askedColours(Want w) =>
    {for (final c in _coloursIn(w.words.toLowerCase().replaceAll(RegExp(r'\b(denim|steel)\b'), ''))) ...{c, ...?_shades[c]}};

/// Whether a find is what [w]'s words ask for. Their colour, where they name one: the find must say it or a shade of it, in
/// its colour if the store gives one, else in its name or address. Never a thing for another place in the closet (jeans
/// for a shirt). The Shopify shops answer with whatever holds any one of the words: "pink shirt" brought white shirts,
/// "linen shirt" jeans (2 Dec 2026).
bool Function(Product) _asksFor(Want w) {
  final slot = slotOf(_typeIn(w.words)), colours = _askedColours(w);
  return (p) {
    final places = [_typeIn(p.type), _typeIn(p.name)].map(slotOf).nonNulls, its = _coloursIn(p.colour);
    return (slot == null || places.isEmpty || places.contains(slot)) &&
        (colours.isEmpty || (its.isEmpty ? _coloursIn('${p.name} ${p.id}') : its).any(colours.contains));
  };
}

List<Product> _readOff((String, String, Want) job) => readResults(job.$1, job.$2, job.$3);

List<Product> _read(String store, String body, Want w) => switch (store) {
      _ when store.startsWith('shopify:') => readShopify(store, store.substring(8), body, w),
      _ when kAtMyntra.containsKey(store) => [for (final p in readMyntra(body)) if (kAtMyntra[store]!.contains(p.brand)) p.of(store)],
      'myntra' => readMyntra(body),
      'hm' => readHm(body),
      'uniqlo' => readUniqlo(body, w),
      'zara' => readZara(body, w),
      'flipkart' => readFlipkart(body),
      _ => const [],
    };

/// Shopify's Storefront search: rupees as text, sizes from the variants that can be bought. Of a thing in several colours
/// the one [w] asks for, else the first in stock: the picture, the sizes and the cart are that one's.
List<Product> readShopify(String store, String domain, String body, Want w) {
  final asked = _askedColours(w);
  return _each(_list(_map(_map(_map(jsonDecode(body))?['data'])?['search'])?['edges']), (e) {
      final n = _map(e['node']), money = _map(_map(n?['priceRange'])?['minVariantPrice']);
      final title = _str(n?['title']), vendor = _str(n?['vendor']), handle = _str(n?['handle']), price = _int(money?['amount']);
      if (n == null || title == null || handle == null || price == null || money?['currencyCode'] != 'INR') return null;
      // The Bear House keeps a code ("PLOSH") as the title and the real name as the vendor
      final name = !title.contains(' ') && vendor != null && vendor.split(' ').length > 2 ? vendor : title;
      final options = [for (final o in _list(n['options'])) if (_map(o) case final o?) o];
      String? named(Map<String, dynamic> o) => _str(o['name'])?.toLowerCase();
      final sizeAt = options.indexWhere((o) => named(o) == 'size'), colourAt = options.indexWhere((o) => named(o) == 'color' || named(o) == 'colour');
      final first = colourAt < 0 ? null : _str(_map(_list(options[colourAt]['optionValues']).firstOrNull)?['name']);
      final stock = [
        for (final v in _list(_map(n['variants'])?['nodes']).map(_map))
          if (v?['availableForSale'] == true)
            if ((_str(v?['title']) ?? '').split(' / ') case final parts)
              (
                id: RegExp(r'/(\d+)$').firstMatch(_str(v?['id']) ?? '')?[1], // "gid://shopify/ProductVariant/43100000000001"
                image: _https(_map(v?['image'])?['url']),
                size: sizeAt < 0 ? '' : parts.elementAtOrNull(sizeAt),
                colour: colourAt < 0 ? null : parts.elementAtOrNull(colourAt),
              )
      ];
      // ponytail: the first 40 variants decide; asking the shop for what is in stock would change every request
      if (stock.isEmpty) return null; // sold out: nothing to buy
      final shown = stock.where((v) => _coloursIn(v.colour).any(asked.contains)).firstOrNull ?? stock.firstOrNull, colour = shown?.colour ?? first;
      final sizes = <String>[], buy = <String, String>{};
      for (final (:id, image: _, :size, colour: c) in stock) {
        if (c != shown?.colour) continue;
        if (size != null && size.isNotEmpty && !sizes.contains(size)) sizes.add(size);
        if (id != null && size != null) buy[size] ??= id;
      }
      // a set for two or a pack, with choices under other names: they are made on the shop's page
      if (sizeAt < 0 && stock.where((v) => v.colour == shown?.colour).length > 1) buy.remove('');
      final image = shown?.image ?? _https(_map(n['featuredImage'])?['url']);
      return Product(
        store: store,
        id: handle,
        name: name,
        url: '${_https(n['onlineStoreUrl']) ?? 'https://$domain/products/$handle'}${shown?.id != null && colour != first ? '?variant=${shown!.id}' : ''}',
        brand: store == kRareRabbit ? vendor : kStoreNames[store] ?? vendor, // the others' vendors are codes and companies
        image: image,
        images: [
          if (colourAt < 0 || _list(options[colourAt]['optionValues']).length < 2)
            for (final i in _list(_map(n['images'])?['nodes']))
              if (_https(_map(i)?['url']) case final u? when u != image) u
        ],
        price: price,
        mrp: _above(_int(_map(_map(n['compareAtPriceRange'])?['maxVariantPrice'])?['amount']), price),
        sizes: sizes,
        sizesInStock: true,
        colour: colour,
        type: _str(n['productType']),
        gender: _genderIn(name) ?? _genderIn(_str(n['productType'])),
        listed: _str(n['publishedAt']),
        buy: buy,
      );
    });
}

/// Myntra's search page: its results are the JSON in `window.__myx = {...}`.
List<Product> readMyntra(String body) =>
    _each(_list(_map(_map(_map(_cutJson(body, 'window.__myx'))?['searchData'])?['results'])?['products']), (p) {
      final id = _int(p['productId']), name = _str(p['productName']), price = _int(p['price']), path = _str(p['landingPageUrl']);
      if (id == null || name == null || price == null || path == null) return null;
      return Product(
        store: 'myntra',
        id: '$id',
        name: name,
        url: 'https://www.myntra.com/${path.replaceFirst(RegExp('^/+'), '')}',
        brand: _str(p['brand']),
        image: _https(p['searchImage']),
        price: price,
        mrp: _above(_int(p['mrp']), price),
        // ponytail: the listing's sizes are the ones Myntra shows as available; a product's page has the stock per size
        sizes: [for (final s in (_str(p['sizes']) ?? '').split(',')) if (s.trim().isNotEmpty) s.trim()],
        sizesInStock: true,
        colour: _str(p['primaryColour']),
        type: _str(_map(p['articleType'])?['typeName']) ?? _str(p['category']),
        gender: _str(p['gender']),
        rating: switch (p['rating']) { num r when r.isFinite && r > 0 => (r * 10).round() / 10, _ => null },
      );
    });

/// H&M's search API, cheapest first: the lower of the sale and the regular price; a size's stock 0 = sold out.
List<Product> readHm(String body) => _each(_list(_map(_map(jsonDecode(body))?['searchHits'])?['productList']), (p) {
      final prices = {for (final x in _list(p['prices'])) if (_map(x) case final m?) _str(m['priceType']): _int(m['price'])};
      final white = prices['whitePrice'], red = prices['redPrice'];
      final price = red != null && (white == null || red < white) ? red : white;
      final id = _str(p['id']), name = _str(p['productName']), path = _str(p['url']), cat = _str(p['mainCatCode']) ?? '';
      if (id == null || name == null || price == null || path == null || !path.startsWith('/')) return null;
      return Product(
        store: 'hm',
        id: id,
        name: name,
        url: 'https://www2.hm.com$path',
        brand: _str(p['brandName']),
        image: _https(p['productImage']) ?? _https(p['modelImage']),
        price: price,
        mrp: _above(white, price),
        sizes: [
          for (final s in _list(p['sizes']))
            if (_map(s) case final s? when _int(s['stock']) != 0)
              if (_str(s['label']) case final label?) label,
        ],
        sizesInStock: true,
        colour: _str(p['colorName']),
        gender: cat.startsWith('ladies') ? 'Women' : (cat.startsWith('men') ? 'Men' : (cat.startsWith('kids') ? 'Kids' : null)),
      );
    });

/// Uniqlo's commerce API, cheapest first. Its search also matches by meaning ("Storage Bag" for "shirt"), so only
/// names holding one of the words are kept. Sizes are those offered: stock needs a request per product.
List<Product> readUniqlo(String body, Want w) {
  final root = _map(jsonDecode(body)), words = _stems(w.words);
  if (root?['status'] == 'nok') throw const FormatException('Uniqlo said nok');
  return _each(_list(_map(root?['result'])?['items']), (p) {
    final prices = _map(p['prices']), base = _int(_map(prices?['base'])?['value']), price = _int(_map(prices?['promo'])?['value']) ?? base;
    final id = _str(p['productId']), name = _str(p['name']), group = _str(p['priceGroup']) ?? '00';
    if (id == null || name == null || price == null || !_stems(name).any(words.contains)) return null;
    final main = _map(_map(p['images'])?['main']) ?? const <String, dynamic>{}, rep = _str(p['representativeColorDisplayCode']);
    final code = main.containsKey(rep) ? rep : main.keys.firstOrNull;
    final colours = [for (final c in _list(p['colors'])) if (_map(c) case final c?) c];
    return Product(
      store: 'uniqlo',
      id: '$id/$group',
      name: name,
      url: 'https://www.uniqlo.com/in/en/products/$id/$group',
      image: _https(_map(main[code])?['image']),
      price: price,
      mrp: _above(base, price),
      sizes: [for (final s in _list(p['sizes'])) if (_str(_map(s)?['name']) case final n?) n],
      colour: _str(colours.where((c) => _str(c['displayCode']) == code).firstOrNull?['name']) ??
          _str(_map(_map(p['representative'])?['color'])?['name']),
      gender: _str(p['genderName']),
    );
  });
}

/// One Zara category's products (paise). No text search is allowed, so only the products that hold the most of
/// the want's words are kept ("white linen shirt": the white linen shirts of the linen shirts).
List<Product> readZara(String body, Want w) {
  final words = _stems(w.words);
  final found = _each(
      [
        for (final g in _list(_map(jsonDecode(body))?['productGroups']))
          for (final e in _list(_map(g)?['elements'])) ..._list(_map(e)?['commercialComponents']),
      ], (c) {
    final seo = _map(c['seo']), colour = _map(_list(_map(c['detail'])?['colors']).firstOrNull);
    final id = _int(c['id']), name = _str(c['name']), paise = _int(c['price']), slug = _str(seo?['keyword']), ref = _str(seo?['seoProductId']);
    if (id == null || name == null || paise == null || slug == null || ref == null || (c['type'] != null && c['type'] != 'Product')) return null;
    final media = [for (final m in _list(colour?['xmedia'])) if (_map(m) case final m?) m];
    final shot = media.where((m) => m['kind'] == 'plain').firstOrNull ?? media.firstOrNull;
    final old = _int(c['oldPrice']);
    final p = Product(
      store: 'zara',
      id: '$id',
      name: name,
      url: 'https://www.zara.com/in/en/$slug-p$ref.html?v1=${_int(seo?['discernProductId']) ?? id}',
      image: _https(_map(shot?['extraInfo'])?['deliveryUrl']) ?? _https(_str(shot?['url'])?.replaceAll('{width}', '750')),
      price: (paise / 100).round(),
      mrp: _above(old == null ? null : (old / 100).round(), (paise / 100).round()),
      colour: _str(colour?['name']),
      type: _str(c['familyName']),
      gender: _genderIn(_str(c['sectionName'])),
    );
    final has = _stems([name, c['familyName'], c['subfamilyName'], colour?['name']].whereType<String>().join(' '));
    return (p, words.where(has.contains).length);
  });
  final top = found.fold(0, (int a, f) => f.$2 > a ? f.$2 : a);
  return [for (final (p, n) in found) if (top > 0 && n == top) p];
}

/// Zara's category tree as the categories Ambara can ask for (product lists only).
List<ZaraCat> readZaraCategories(String body) {
  final out = <ZaraCat>[];
  void walk(Object? c, String parent, String section) {
    final m = _map(c);
    if (m == null) return;
    final name = _str(m['name']) ?? '', sec = _str(m['sectionName']) ?? section, id = _int(m['redirectCategoryId']) ?? _int(m['id']);
    if (id != null && name.isNotEmpty && m['layout'] == 'products-category-view' && m['irrelevant'] != true) {
      out.add((id: id, section: sec, name: name, parent: parent));
    }
    for (final s in _list(m['subcategories'])) {
      walk(s, name, sec);
    }
  }

  for (final c in _list(_map(jsonDecode(body))?['categories'])) {
    walk(c, '', '');
  }
  if (out.isEmpty) throw const FormatException('No Zara categories');
  return out;
}

/// The single Zara category that best fits [w]: a want's word in its own name counts 2, one more in its parent's
/// name 1, and each word of its name the want doesn't have costs 1 ("linen shirt" → MAN > SHIRTS > LINEN, not
/// DRESS SHIRTS). Only the man's or woman's section when the want is for one of them; the first of a tie. null: none.
int? zaraCategoryFor(Want w, List<ZaraCat> list) {
  final words = _stems(w.words);
  final sections = switch (w.forWhom) { 'men' => const {'MAN'}, 'women' => const {'WOMAN'}, _ => const {'MAN', 'WOMAN'} };
  int? best;
  var top = 0;
  for (final c in list) {
    if (!sections.contains(c.section)) continue;
    final own = _stems(c.name), up = _stems(c.parent).difference(own);
    final s = 2 * words.where(own.contains).length + words.where(up.contains).length - own.difference(words).length;
    if (s > top) (top, best) = (s, c.id);
  }
  return best;
}

/// Flipkart's /q/ page: the first 40 objects with titles and pricing in `window.__INITIAL_STATE__`.
List<Product> readFlipkart(String body) {
  final found = <Map<String, dynamic>>[];
  void walk(Object? o) {
    if (found.length >= 40) return;
    if (o is Map<String, dynamic> && o.containsKey('titles') && o.containsKey('pricing')) {
      found.add(o);
    } else if (o is Map<String, dynamic>) {
      o.values.forEach(walk);
    } else if (o is List) {
      o.forEach(walk);
    }
  }

  walk(_cutJson(body, 'window.__INITIAL_STATE__'));
  return _each(found, (p) {
    final titles = _map(p['titles']), prices = {
      for (final x in _list(_map(p['pricing'])?['prices'])) if (_map(x) case final m?) _str(m['priceType']): _int(m['value']),
    };
    final id = _str(p['id']), name = _str(titles?['title']), path = _str(p['baseUrl']), price = prices['SPECIAL_PRICE'] ?? prices['FSP'];
    if (id == null || name == null || price == null || path == null || !path.startsWith('/')) return null;
    final picture = _str(_map(_list(_map(p['media'])?['images']).firstOrNull)?['url']);
    return Product(
      store: 'flipkart',
      id: id,
      name: name,
      url: 'https://www.flipkart.com$path',
      brand: _str(titles?['superTitle']),
      image: _https(picture?.replaceAll('{@width}', '416').replaceAll('{@height}', '416').replaceAll('{@quality}', '70')),
      price: price,
      mrp: _above(prices['FSP'], price),
      gender: _genderIn(name) ?? _genderIn(_str(_map(p['analyticsData'])?['vertical'])),
    );
  });
}

// ---- sizes, the cart and the order of the finds -----------------------------------------------------

const _letters = ['XXS', 'XS', 'S', 'M', 'L', 'XL', 'XXL', '3XL', '4XL', '5XL', '6XL'];

/// Every size the form offers, by what is looked for ([sizeGroup]); a watch has none.
const kSizes = {
  'tops': [..._letters, '36', '38', '39', '40', '42', '44', '46', '48'],
  'bottoms': ['26', '28', '29', '30', '31', '32', '33', '34', '36', '38', '40', '42', '44', '46', ..._letters],
  'shoes': ['UK 3', 'UK 4', 'UK 5', 'UK 6', 'UK 6.5', 'UK 7', 'UK 7.5', 'UK 8', 'UK 8.5', 'UK 9', 'UK 9.5', 'UK 10', 'UK 10.5', 'UK 11', 'UK 12', 'UK 13'],
  'socks': ['Free size', 'S', 'M', 'L', 'XL'],
  'innerwear': [..._letters, '75', '80', '85', '90', '95', '100', '105', '110'],
  'watch': <String>[],
};

/// Which of [kSizes] [words] need; the last size of each is remembered.
String sizeGroup(String words) => switch (kindOf(words)) {
      'clothes' => slotOf(_typeIn(words)) == kBottom ? 'bottoms' : 'tops',
      final kind => kind,
    };

/// A size as shops write it, in its parts and made alike: "M-40" → m 40, "UK 8" → 8, "XXXL" → 3xl.
List<String> _sizeParts(String s) => [
      for (final p in s.trim().toLowerCase().replaceFirst(RegExp(r'^((uk|ind|india)[\s/.-]*)+(?=\d)'), '').split(RegExp(r'[-/\s()]+')))
        p.replaceFirstMapped(RegExp(r'^(x{2,6})([sl])$'), (m) => '${m[1]!.length}x${m[2]}'),
    ];

/// Whether a find's size is the want's: the same size ("M-40" is an M and a 40), or one that fits all.
bool fitsSize(String has, String size) {
  if (RegExp(r'^(free|one)[\s-]?(size)?$|^os$', caseSensitive: false).hasMatch(has.trim())) return true;
  final h = _sizeParts(has), w = _sizeParts(size).first;
  return h.first == w || (RegExp(r'^(\d?x)?[sml]$').hasMatch(h.first) && h.contains(w));
}

/// Men's tops by letter and by chest, as Rare Rabbit writes both ("M-40"); Myntra's shirts have the number alone.
const _chest = [
  ['xs', '36'],
  ['s', '38'],
  ['m', '40'],
  ['l', '42'],
  ['xl', '44'],
  ['2xl', '46'],
  ['3xl', '48'],
];

/// The sizes of a find that are the want's; every one when it has none.
List<String> mySizes(Product p, Want w) {
  final size = w.size;
  if (size == null) return p.sizes;
  final men = w.forWhom != 'women' && _genderIn(p.gender) != 'Women' && sizeGroup(w.words) == 'tops';
  final pair = men ? _chest.where((c) => c.contains(_sizeParts(size).first)).firstOrNull : null;
  return [
    for (final s in p.sizes)
      if (fitsSize(s, size) || (pair != null && _sizeParts(s).length == 1 && pair.contains(_sizeParts(s).first))) s
  ];
}

/// A find whose store doesn't say its sizes (Zara's and Flipkart's searches); a Shopify find without any has none to pick
/// (a cap).
bool noSizes(Product p) => p.sizes.isEmpty && !p.store.startsWith('shopify:');

/// A want with a size has only the finds that say they come in it, and what the owner brought from a tier C store's page
/// (the size is picked there; its card says so).
bool inSize(Product p, Want w) => w.size == null || mySizes(p, w).isNotEmpty || (p.sizes.isEmpty && (!noSizes(p) || kLinkStores.contains(p.store)));

/// The shop's own cart with [size] of [p] in it ('' for a thing without sizes), or with [now] its checkout: opened in
/// the owner's browser on their tap, where the owner pays or picks Cash on Delivery. Ambara sends and places nothing.
/// Only for the Shopify shops; null where there is no such link.
Uri? cartLink(Product p, String size, {bool now = false}) {
  final id = p.buy[size];
  if (id == null || !RegExp(r'^\d+$').hasMatch(id) || !p.store.startsWith('shopify:') || !kReadStores.contains(p.store)) return null;
  final shop = 'https://${p.store.substring(8)}/cart';
  return Uri.parse(now ? '$shop/$id:1' : '$shop/add?id=$id&quantity=1&return_to=/cart');
}

/// The Shopify shops whose own pages say they take Cash on Delivery, with what it costs or needs, as read on 2 Dec 2026
/// (docs/shopping/STORES.md). Vahro, Timex and Jockey don't plainly say.
const kCod = {
  kRareRabbit: '₹100 more under ₹3,000',
  'shopify:www.bonkerscorner.com': '₹90 shipping',
  'shopify:thebearhouse.com': '₹99 shipping',
  'shopify:nobero.com': 'about ₹100 more',
  'shopify:www.powerlook.in': '₹100–120 more',
  'shopify:levi.in': 'up to ₹2,000, signed in',
  'shopify:spykar.com': '₹99 delivery',
  'shopify:www.gonoise.com': 'up to ₹9,999',
  'shopify:heelium.in': 'over ₹499',
  'shopify:socksxpress.com': '₹50 more',
  'shopify:www.mintandoak.in': '',
  'shopify:soxytoes.com': '',
  'shopify:xyxxcrew.com': 'a charge shown at checkout',
  'shopify:bummer.in': '',
  'shopify:freecultr.com': '₹149 more, where offered',
};

/// The orders of a results screen, as its menu names them.
enum Sort {
  match('Best match'),
  low('Price: low to high'),
  high('Price: high to low'),
  off('Biggest discount'),
  rated('Top rated'),
  newest('Newest first'),
  goes('Goes with your closet');

  const Sort(this.label);
  final String label;
}

/// How much is off the struck-through price, in percent.
int percentOff(Product p) => p.mrp == null ? 0 : ((p.mrp! - p.price) * 100 / p.mrp!).round();

/// [finds] (each store's in its own order, the stores as asked) as the menus say: [store], [type], [colour]
/// (null = all), only those on [sale] or from a shop with [cod]. Best match: what a re-check found first, then the most of
/// the want's words (the kind of thing asked for counts as one: a T-shirt says "shirt" too); every other order falls back on that too, then the stores take turns. What a store doesn't say (a rating, a
/// date) comes last. [goes]: how many pieces of the closet a find goes with.
List<Product> sift(List<Product> finds, Want w,
    {Sort sort = Sort.match, String? store, String? type, String? colour, bool sale = false, bool cod = false, int Function(Product)? goes}) {
  final words = _stems(w.words), kind = _typeIn(w.words), ranks = <String, int>{};
  num key(Product p) => switch (sort) {
        Sort.match => w.fresh.contains(p.key) ? 0 : 1,
        Sort.low => p.price == 0 ? 1000000000 : p.price, // one no longer known comes last
        Sort.high => -p.price,
        Sort.off => -percentOff(p),
        Sort.rated => -(p.rating ?? 0),
        Sort.newest => -(_int((p.listed ?? '').split('T').first.replaceAll('-', '')) ?? 0),
        Sort.goes => -(goes?.call(p) ?? 0),
      };
  final rows = [
    for (final p in finds)
      if ((rank: ranks[p.store] = (ranks[p.store] ?? -1) + 1, store: ranks.keys.toList().indexOf(p.store)) case final r)
        if ((store == null || p.store == store) &&
            (type == null || readLook(p).type == type) &&
            (colour == null || readLook(p).colour == colour) &&
            (!sale || p.mrp != null) &&
            (!cod || kCod.containsKey(p.store)))
          (
            p: p,
            key: key(p),
            hits: words.intersection(_stems('${p.name} ${p.colour ?? ''} ${p.type ?? ''}')).length + (kind != null && readLook(p).type == kind ? 1 : 0),
            rank: r.rank,
            store: r.store
          ),
  ];
  rows.sort((a, b) => [a.key.compareTo(b.key), b.hits.compareTo(a.hits), a.rank.compareTo(b.rank), a.store.compareTo(b.store)]
      .firstWhere((c) => c != 0, orElse: () => 0));
  return [for (final r in rows) r.p];
}

// ---- the closet match -----------------------------------------------------------------------------

/// Type, colour and pattern in Ambara's words (kTypes, kColours, kPatterns); null where nothing says.
typedef PieceLook = ({String? type, String? colour, String? pattern});

/// For a [Product] or a [RailGarment]: the fields first (a store's type and colour, a piece's own), else the words of
/// its name, else (a piece) of its description. Built-in pieces have no fields, so their words are read.
PieceLook readLook(Object x) => switch (x) {
      Product p => _looks[p] ??= (
          type: _typeIn(p.type) ?? _typeIn(p.name),
          colour: _colourIn(p.colour) ?? _colourIn(p.name),
          pattern: _patternIn(p.colour) ?? _patternIn(p.name),
        ),
      RailGarment g => (
          type: _allTypes.contains(g.type) ? g.type : _typeIn(g.name) ?? _typeIn(pieceWords(g)),
          colour: kColours.containsKey(g.colour) ? g.colour : _colourIn(g.name) ?? _colourIn(pieceWords(g)),
          pattern: kPatterns.contains(g.pattern) ? g.pattern : _patternIn(g.name) ?? _patternIn(pieceWords(g)),
        ),
      _ => (type: null, colour: null, pattern: null),
    };
final _looks = Expando<PieceLook>();

/// The closet place a type belongs to (kTop, kBottom…), null for an unknown type.
String? slotOf(String? type) => kTypes.entries.where((e) => e.value.contains(type)).firstOrNull?.key;

/// [p] as a piece, so the outfit rules can read it.
RailGarment asPiece(Product p) {
  final look = readLook(p);
  return RailGarment(
      id: 'shop-${p.store}-${p.id}', name: p.name, image: p.image ?? '', description: p.brand, type: look.type, colour: look.colour, pattern: look.pattern);
}

// ponytail: "goes with" = the rules' pair score at least -0.5 (a calm pair a step apart in dressiness);
// tune it here if the count feels too generous or too strict.
const _goes = -0.5;

/// Pieces in the other places that sit well with [p] by the rules' own pair score ([] when its type is unknown).
List<RailGarment> goesWith(Product p, Closet closet) {
  final slot = slotOf(readLook(p).type);
  if (slot == null) return const [];
  final piece = asPiece(p);
  return [
    for (final s in kSlots)
      if (s != slot)
        for (final g in closet[s] ?? const <RailGarment>[])
          if (pairScore(piece, g) >= _goes) g,
  ];
}

/// A piece already owned with the same type, colour and pattern (no pattern word = plain), or null.
RailGarment? alreadyOwn(Product p, Closet closet) {
  final want = readLook(p), slot = slotOf(want.type);
  if (slot == null || want.colour == null) return null;
  for (final g in closet[slot] ?? const <RailGarment>[]) {
    final have = readLook(g);
    if (have.type == want.type && have.colour == want.colour && (have.pattern ?? 'Solid') == (want.pattern ?? 'Solid')) return g;
  }
  return null;
}

final _allTypes = {for (final l in kTypes.values) ...l};

// First match in this order wins, so the more telling kind stands first ("polo shirt" is a Polo).
final _types = <(String, RegExp)>[
  for (final (name, re) in const [
    ('Polo', r'polos?'),
    ('Henley', r'henleys?'),
    ('Hoodie', r'hoodies?|hooded'),
    ('Sweatshirt', r'sweatshirts?'),
    ('Sweater', r'sweaters?|jumpers?|cardigans?|pullovers?|knitwear'),
    ('Jacket', r'jackets?|blazers?|coats?|overshirts?|shackets?|gilets?|puffers?|parkas?|bombers?|windcheaters?'),
    ('Kurta', r'kurtas?|kurtis?'),
    ('T-shirt', r't[\s-]?shirts?|tees?|breton'),
    ('Shirt', r'shirts?'),
    ('Top', r'tops?|blouses?|tanks?|camisoles?|bodysuits?'),
    ('Shorts', r'shorts|bermudas?'),
    ('Joggers', r'joggers?|track[\s-]?pants|sweatpants'),
    ('Cargo pants', r'cargos?'),
    ('Jeans', r'jeans|denims?'),
    ('Chinos', r'chinos?'),
    ('Trousers', r'trousers?|pants|slacks'),
    ('Skirt', r'skirts?'),
    ('Pyjama', r'pyjamas?|pajamas?'),
    ('Wool socks', r'(wool|woollen|merino|hiking|thermal)[\s-]+socks?'),
    ('Ankle socks', r'(ankle|no[\s-]show|liner)[\s-]+socks?'),
    ('Crew socks', r'socks?'),
    ('Running shoes', r'running|runners?|sports?[\s-]shoes'),
    ('Sneakers', r'sneakers?|trainers?|casual[\s-]shoes'),
    ('Boots', r'boots?|chelsea'),
    ('Loafers', r'loafers?|moccasins?'),
    ('Sandals', r'sandals?|slides?|flip[\s-]flops?|slippers?'),
    ('Juttis', r'juttis?|mojaris?'),
    ('Formal shoes', r'formal[\s-]shoes|derbys?|derbies|brogues?|oxford[\s-]shoes|monk[\s-]straps?'),
    ('Smartwatch', r'smart[\s-]?watch(es)?|fitness[\s-]band'),
    ('Diver', r'divers?|dive[\s-]watch(es)?'),
    ('Dress watch', r'dress[\s-]watch(es)?'),
    ('Chronograph', r'chronographs?|chrono'),
    ('Analog watch', r'watch(es)?|analog(ue)?'),
  ])
    (name, RegExp('\\b($re)\\b')),
];

// The first colour word in the text wins (the longer at the same place: "light blue" over "blue").
final _colours = <(String, RegExp)>[
  for (final (name, re) in const [
    ('Black', r'black|onyx'),
    ('Charcoal', r'charcoal|dark[\s-]gr[ae]y|anthracite|graphite'),
    ('Light grey', r'light[\s-]gr[ae]y|silver'),
    ('Grey', r'gr[ae]y|heather|steel|ash|melange|slate'),
    ('White', r'white|off[\s-]?white|optic white'),
    ('Cream', r'cream|ivory|bone|ecru|vanilla'),
    ('Beige', r'beige|oat|oatmeal|sand|natural|nude|taupe|mole'),
    ('Khaki', r'khaki'),
    ('Tan', r'tan|camel|caramel'),
    ('Brown', r'brown|chocolate|coffee|toffee|mocha|cognac|walnut'),
    ('Maroon', r'maroon|burgundy|wine|oxblood'),
    ('Red', r'red|brick|crimson|cherry|scarlet'),
    ('Pink', r'pink|rose|blush|fuchsia|magenta|peach'),
    ('Orange', r'orange|rust|coral|tangerine|terracotta'),
    ('Mustard', r'mustard|musturd|ochre'),
    ('Yellow', r'yellow|lemon|volt|gold(en)?'),
    ('Olive', r'olive'),
    ('Dark green', r'dark[\s-]green|forest([\s-]green)?|bottle[\s-]green|hunter[\s-]green'),
    ('Sage', r'sage|mint|light[\s-]green|pistachio|pastel[\s-]green'),
    ('Green', r'green|emerald|lime'),
    ('Teal', r'teal|turquoise|aqua|petrol'),
    ('Light blue', r'light[\s-]blue|sky([\s-]blue)?|powder[\s-]blue|baby[\s-]blue|ice[\s-]blue|pale[\s-]blue|light[\s-]wash'),
    ('Navy', r'navy([\s-]blue)?|midnight|ink|indigo|dark[\s-]blue'),
    ('Blue', r'blue|cobalt|denim'),
    ('Purple', r'purple|violet'),
    ('Lilac', r'lilac|lavender|light[\s-]purple|mauve'),
    ('Plum', r'plum|aubergine'),
    ('Multicolour', r'multi|multi[\s-]?colou?r(ed)?'),
  ])
    (name, RegExp('\\b($re)\\b')),
];

final _patterns = <(String, RegExp)>[
  for (final (name, re) in const [
    ('Striped', r'pin[\s-]?stripe[ds]?|stripe[ds]?|breton'),
    ('Checked', r'checks?|checked|checkered|chequered|plaid|gingham|tartan|houndstooth|windowpane'),
    ('Printed', r'prints?|printed|graphic|floral|paisley|camo|camouflage|tie[\s-]?dye|patterned|abstract|tropical|polka'),
    ('Solid', r'solid|plain'),
  ])
    (name, RegExp('\\b($re)\\b')),
];

String? _typeIn(String? text) {
  final t = text?.toLowerCase();
  return t == null ? null : _types.where((e) => e.$2.hasMatch(t)).firstOrNull?.$1;
}

/// The names whose words come in [text], first to last (the longer match where two start together).
Iterable<String> _namesIn(String? text, List<(String, RegExp)> table) sync* {
  var t = text?.toLowerCase() ?? '';
  while (true) {
    String? best;
    int? at, len;
    for (final (name, re) in table) {
      final m = re.firstMatch(t);
      if (m != null && (at == null || m.start < at || (m.start == at && m.end - m.start > len!))) (best, at, len) = (name, m.start, m.end - m.start);
    }
    if (best == null) return;
    yield best;
    t = t.substring(at! + len!);
  }
}

Set<String> _coloursIn(String? text) => {..._namesIn(text, _colours)};
String? _colourIn(String? text) => _namesIn(text, _colours).firstOrNull;
String? _patternIn(String? text) => _namesIn(text, _patterns).firstOrNull;

/// Men, Women or Kids from words such as "Men's", "WOMAN", "Boys".
String? _genderIn(String? text) => switch (RegExp(r'\b(women|woman|ladies|men|man|boy|girl|kid|baby)s?\b').firstMatch(text?.toLowerCase() ?? '')?[1]) {
      'women' || 'woman' || 'ladies' => 'Women',
      'men' || 'man' => 'Men',
      null => null,
      _ => 'Kids',
    };

/// Whether a product for [gender] suits a want for [forWhom] (null = women and men). Never children's things;
/// unisex and unknown suit both.
bool _forWhom(String? gender, String? forWhom) {
  final g = _genderIn(gender);
  return g != 'Kids' && (forWhom == null || g == null || g.toLowerCase() == forWhom);
}

// ---- reading JSON without trusting it -------------------------------------------------------------

Map<String, dynamic>? _map(Object? o) => o is Map<String, dynamic> ? o : null;
List<Object?> _list(Object? o) => o is List ? o : const [];
String? _str(Object? o) => o is String && o.trim().isNotEmpty ? o.trim() : null;
int? _int(Object? o) => switch (o) { num n when n.isFinite => n.round(), String s => double.tryParse(s)?.round(), _ => null };
int? _above(int? mrp, int price) => mrp != null && mrp > price ? mrp : null;

/// An https link, or null (http is upgraded; anything else is dropped).
String? _https(Object? o) {
  final s = _str(o);
  if (s == null) return null;
  final u = s.startsWith('//') ? 'https:$s' : (s.startsWith('http://') ? 'https://${s.substring(7)}' : s);
  return u.startsWith('https://') ? u : null;
}

/// Each item that reads as a product; one that doesn't is skipped, never a crash.
List<T> _each<T extends Object>(Iterable<Object?> items, T? Function(Map<String, dynamic> m) one) {
  final out = <T>[];
  for (final i in items) {
    if (i is! Map<String, dynamic>) continue;
    try {
      if (one(i) case final T t) out.add(t);
    } catch (_) {}
  }
  return out;
}

/// The JSON a page assigns to [name] in a script (`name = {...}` up to the end of that script).
Object? _cutJson(String body, String name) {
  final m = _marker(name).firstMatch(body);
  if (m == null) return null;
  final end = body.indexOf('</script>', m.end);
  var text = body.substring(m.end, end < 0 ? body.length : end).trim();
  if (text.endsWith(';')) text = text.substring(0, text.length - 1);
  return jsonDecode(text);
}

String _stem(String w) => w.length > 3 && w.endsWith('s') && !w.endsWith('ss') ? w.substring(0, w.length - 1) : w;

/// The words of [text], lower case, plurals cut ("SHIRTS" → shirt): how [sift] ranks a best match.
Set<String> wordsOf(String text) => _stems(text);

Set<String> _stems(String text) => {for (final w in text.toLowerCase().split(RegExp(r'[^a-z0-9]+'))) if (w.isNotEmpty) _stem(w)};
