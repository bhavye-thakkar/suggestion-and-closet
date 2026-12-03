// The stores whose account the owner can open in Ambara's own browser (docs/shopping S19), one row each, and what is
// taken from a page of one after a tap on "Add from this page" (a want's search there: "Show these in Ambara", ADR-57): the
// items store_reader.js found, checked again here. What
// a page says is never trusted: 50 items at most, short lines, https, the store's own product links and picture hosts.
import 'dart:convert';

import 'shop.dart';
import 'shot.dart' show isPrivate, kPrivate;

class StoreAccount {
  const StoreAccount({required this.store, required this.start, required this.hosts, required this.pictures, required this.product, this.agent = kShopAgent});

  /// As the search knows it ("myntra"); its words are in kStoreNames.
  final String store;

  /// The page that opens first from Settings: its orders (it asks to sign in by itself), or its home page.
  final String start;

  /// Where its pages may be, and its pictures: these hosts and those under them.
  final List<String> hosts, pictures;

  /// The path of a product's page, its number first caught: as link.dart's linkTo reads the store (account_test.dart).
  final String product;

  /// What the browser's user agent ends with (Amazon's terms for agents name their own form).
  final String agent;

  String get name => kStoreNames[store]!;

  /// What the browser needs to know (StoreBrowserActivity.kt).
  Map<String, Object?> toJson() =>
      {'store': store, 'name': name, 'hosts': hosts, 'product': product, 'never': kNeverRead, 'hidden': kPrivate, 'agent': agent};
}

/// Another store is another row (and its case in link.dart's linkTo, its picture hosts in link.dart and link.ts).
// ponytail: the tier C stores' orders pages are not known, so Settings opens their home pages; the picture hosts are from
// memory, and no page of theirs was opened to write this: the owner's first look is the test.
const kStoreAccounts = [
  StoreAccount(
    store: 'myntra',
    start: 'https://www.myntra.com/my/orders',
    hosts: ['myntra.com'],
    pictures: ['myntassets.com'],
    // not under /my/ or an order's own page, whose numbers are the order's
    product: r'^(?!\/(?:my|user|shop|gateway|proxy|orders?|checkout)\/)\/(?:.*\/)?(\d{5,})(?:\/buy)?\/?$',
  ),
  StoreAccount(
    store: 'amazon',
    start: 'https://www.amazon.in/',
    hosts: ['amazon.in'],
    pictures: ['media-amazon.com', 'ssl-images-amazon.com'],
    product: r'\/(?:dp|gp\/product|gp\/aw\/d)\/([a-z0-9]{10})(?:\/|$)',
    agent: '$kShopAgent Agent/Ambara',
  ),
  StoreAccount(store: 'ajio', start: 'https://www.ajio.com/', hosts: ['ajio.com'], pictures: ['ajio.com'], product: r'\/p\/(\d{6,}(?:_[a-z0-9]+)?)\/?$'),
  StoreAccount(store: 'nykaa', start: 'https://www.nykaafashion.com/', hosts: ['nykaafashion.com'], pictures: ['nykaa.com', 'nykaafashion.com'], product: r'\/p\/(\d{4,})\/?$'),
  StoreAccount(store: 'tatacliq', start: 'https://www.tatacliq.com/', hosts: ['tatacliq.com'], pictures: ['tatacliq.com'], product: r'\/p-(mp\d{6,})\/?$'),
];

/// Pages no script runs on, whatever their store: signing in (also inside a longer word: "/otplogin"), the account's
/// security, addresses, paying.
const kNeverRead = r'log-?in|sign-?in|sign-?up|regist(?:er|ration)|password|passcode|otp(?!ants)|oauth|verif|captcha|challenge|(?:^|[\/_.?=&#-])(?:auth|reset|security'
    r'|profile|details?-edit|address(?:es)?|cards?|payments?|pay|wallet|credits?|upi|checkout|cart|bag|consent|privacy|personal-data[a-z-]*|delete)(?:$|[\/_.?=&#-])';

/// One item off an order's or a wishlist's page.
class StoreItem {
  const StoreItem({required this.product, this.size, this.status, this.date, this.priced = false});

  /// [priced]: the page said its price (a Product always has one).
  final Product product;
  final bool priced;
  final String? size, status, date;

  /// Ordered and not delivered yet.
  bool get arriving => _onItsWay.contains(status);
}

const _onItsWay = {'arriving', 'out for delivery', 'shipped', 'in transit', 'on the way', 'dispatched', 'packed', 'confirmed', 'placed'};
const _gone = {'cancelled', 'returned', 'refunded', 'exchanged'};

bool _under(Uri u, List<String> hosts) => u.scheme == 'https' && u.userInfo.isEmpty && !u.hasPort && hosts.any((h) => u.host == h || u.host.endsWith('.$h'));

/// [v] as one short line of a piece; null when it isn't, or is something of the person's.
String? _line(Object? v, int most) {
  if (v is! String || v.length > 400) return null;
  final s = v.replaceAll(RegExp(r'[\s\x00-\x1f\x7f\u200b-\u200f\u2028-\u202e\u2066-\u2069]+'), ' ').trim();
  return s.isEmpty || s.length > most || isPrivate(s) ? null : s;
}

/// The items in [json], what store_reader.js returned from a page of [a]; [] for anything else.
List<StoreItem> itemsFrom(StoreAccount a, String? json) {
  final Object? all;
  try {
    all = json == null || json.length > 100000 ? null : jsonDecode(json);
  } catch (_) {
    return const [];
  }
  if (all is! List) return const [];
  final out = <String, StoreItem>{};
  for (final o in all.take(50)) {
    if (o is! Map) continue;
    final link = o['link'], u = link is String && link.length <= 300 ? Uri.tryParse(link) : null;
    if (u == null || !_under(u, a.hosts) || !RegExp(a.product, caseSensitive: false).hasMatch(u.path)) continue;
    final to = linkTo(u);
    // a tier C store's page is never asked for, so its link has no ask
    if (!to.key.startsWith('${a.store}:') || to.link == null || (to.ask == null && !kLinkStores.contains(a.store))) continue;
    final picture = o['picture'], p = picture is String && picture.length <= 500 ? Uri.tryParse(picture) : null;
    final price = o['price'], status = o['status'], date = _line(o['date'], 20), colour = _line(o['colour'], 30), priced = price is int && price > 0 && price < 1000000;
    final brand = _line(o['brand'], 40);
    // no name on the card: the words of its address ("/shirts/lane/lane-men-blue-shirt/12345678/buy")
    final slug = u.pathSegments.where((s) => s.contains('-') && RegExp('[a-z]{3}', caseSensitive: false).hasMatch(s)).lastOrNull;
    final name = _line(o['name'], 120) ?? _line(slug?.replaceAll('-', ' '), 120) ?? brand ?? '${a.name} piece';
    out.putIfAbsent(
      to.key,
      () => StoreItem(
        product: Product(
            store: a.store,
            id: to.key.substring(a.store.length + 1),
            name: name,
            url: to.link!,
            price: priced ? price : 0,
            brand: brand,
            image: p != null && _under(p, a.pictures) ? '$p' : null,
            colour: colour),
        priced: priced,
        size: _line(o['size'], 12),
        status: status is String && (status == 'delivered' || _onItsWay.contains(status) || _gone.contains(status)) ? status : null,
        date: date != null && RegExp(r'\d').hasMatch(date) ? date : null,
      ),
    );
  }
  return out.values.toList();
}

/// A wished-for item as a Want: its words and today's price, looked for at its own store.
// ponytail: each is a search of its own at every re-check; ask for fewer before wishlists of dozens are brought over.
Want wantFrom(StoreItem i, String id) {
  final p = i.product, name = p.name.toLowerCase(), brand = p.brand;
  final words = brand == null || name.startsWith(brand.toLowerCase()) ? p.name : '$brand ${p.name}';
  return Want(id: id, words: words.length > 80 ? words.substring(0, 80).trim() : words, maxPrice: i.priced ? p.price : null, stores: {p.store});
}
