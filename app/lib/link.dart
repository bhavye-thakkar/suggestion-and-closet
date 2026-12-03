// A product link (pasted, shared, or a result the owner bought) read into what a piece needs: its name, brand, type,
// colour, pattern, fit, sizes, price and pictures (docs/shopping/TRD.md §11.1, §11.2). Only the stores below, only
// their product's own page, by the search's own sending rules; every other store is never asked for anything.
// The website's twin (link.ts) must pass test/link_cases.json too.
part of 'shop.dart';

/// Where a link goes: the store's [name], the [link] as a piece keeps it (https, without the trackers), [key] (two
/// links with the same one are the same product), and how to read it: [ask], null where Ambara may not.
class LinkTo {
  const LinkTo({this.store, required this.name, this.link, required this.key, this.ask, this.short = false});

  /// One of Ambara's stores; null: one it doesn't know.
  final String? store;
  final String name, key;
  final String? link;
  final ShopAsk? ask;

  /// A store's own short link: its answer says where the product is.
  final bool short;

  Map<String, Object?> toJson() =>
      {'store': store, 'name': name, 'link': link, 'key': key, 'ask': ask?.toJson(), if (short) 'short': true};
}

/// A product as its own page tells it, in Ambara's words where it has them (null: the page doesn't say).
class Imported {
  const Imported(
      {required this.store,
      required this.name,
      required this.link,
      this.brand,
      this.type,
      this.colour,
      this.pattern,
      this.fit,
      this.occasions = const [],
      this.price,
      this.sizes = const [],
      this.inStock = const [],
      this.images = const []});

  final String store, name, link;
  final String? brand, type, colour, pattern, fit;
  final List<String> occasions;

  /// Rupees, what it costs now.
  final int? price;

  /// Every size it comes in (the one bought may be sold out by now), and those in stock.
  final List<String> sizes, inStock;

  /// The store's own pictures in its order (the same view labels on none of them), asked for at about 1024 px.
  final List<String> images;

  Map<String, Object?> toJson() => {
        'store': store,
        'name': name,
        'link': link,
        'brand': brand,
        'type': type,
        'colour': colour,
        'pattern': pattern,
        'fit': fit,
        'occasions': occasions,
        'price': price,
        'sizes': sizes,
        'inStock': inStock,
        'images': images,
      };
}

// ---- which store, which product -------------------------------------------------------------------

/// The first web link in [text] (a store app shares a sentence with one in it), as https; null when there is none.
Uri? findLink(String? text) {
  final m = RegExp(r'''(?:https?://|www\.)[^\s<>"'\\]+''', caseSensitive: false).firstMatch(text ?? '')?[0];
  if (m == null || m.length > 2000) return null;
  final u = Uri.tryParse('https://${m.replaceFirst(RegExp(r'^https?://', caseSensitive: false), '').replaceFirst(RegExp(r'[.,;:!?)\]}]+$'), '')}');
  return u == null || !u.host.contains('.') || u.userInfo.isNotEmpty || u.hasPort ? null : u;
}

/// The stores whose product pages Ambara reads (the tier B ones while their switch is on). The other Shopify shops
/// (Bonkers Corner, The Bear House, Powerlook, Timex, Noise, Mint & Oak, Jockey) are searched only: on 2 Dec 2026 they
/// answered a product's page with 429, and a no to a page would keep their search away for the day.
const kPageStores = {
  kRareRabbit,
  'shopify:vahro.in',
  'shopify:nobero.com',
  'shopify:levi.in',
  'shopify:spykar.com',
  'shopify:heelium.in',
  'shopify:socksxpress.com',
  'shopify:soxytoes.com',
  'shopify:xyxxcrew.com',
  'shopify:bummer.in',
  'shopify:freecultr.com',
  'myntra',
  'uniqlo',
  'flipkart',
};

const _linkHosts = {
  'thehouseofrare.com': kRareRabbit,
  'myntra.com': 'myntra',
  'myntr.it': 'myntra',
  'uniqlo.com': 'uniqlo',
  'zara.com': 'zara',
  'hm.com': 'hm',
  'flipkart.com': 'flipkart',
  'fktr.in': 'flipkart',
  'amazon.in': 'amazon',
  'amazon.com': 'amazon',
  'amzn.in': 'amazon',
  'amzn.to': 'amazon',
  'ajio.com': 'ajio',
  'nykaafashion.com': 'nykaa',
  'nykaa.com': 'nykaa',
  'tatacliq.com': 'tatacliq',
  'bewakoof.com': 'bewakoof',
  'thesouledstore.com': 'souledstore',
  'mango.com': 'mango',
  'snitch.com': 'snitch',
  'snitch.co.in': 'snitch',
  'vahro.in': 'shopify:vahro.in',
  'bonkerscorner.com': 'shopify:www.bonkerscorner.com',
  'thebearhouse.com': 'shopify:thebearhouse.com',
  'nobero.com': 'shopify:nobero.com',
  'powerlook.in': 'shopify:www.powerlook.in',
  'levi.in': 'shopify:levi.in',
  'spykar.com': 'shopify:spykar.com',
  'shop.timexindia.com': 'shopify:shop.timexindia.com',
  'gonoise.com': 'shopify:www.gonoise.com',
  'heelium.in': 'shopify:heelium.in',
  'socksxpress.com': 'shopify:socksxpress.com',
  'mintandoak.in': 'shopify:www.mintandoak.in',
  'soxytoes.com': 'shopify:soxytoes.com',
  'jockey.in': 'shopify:www.jockey.in',
  'xyxxcrew.com': 'shopify:xyxxcrew.com',
  'bummer.in': 'shopify:bummer.in',
  'freecultr.com': 'shopify:freecultr.com',
  'nike.in': 'nike',
  'nike.com': 'nike',
  'adidas.co.in': 'adidas',
  'underarmour.in': 'underarmour',
  'bershka.com': 'bershka',
  'marksandspencer.in': 'marksandspencer',
  'titan.co.in': 'titan',
  'fastrack.in': 'fastrack',
  'fossil.in': 'fossil',
  'casio.com': 'casio',
};

/// The product page a link is for. Readable: Rare Rabbit and ten more Shopify shops ([kPageStores]), and Myntra, Uniqlo and Flipkart (only with its `pid=`:
/// without it Flipkart shows another seller's product). Not H&M (its product pages refuse Ambara, and that no would
/// stop its search for the day), not Zara (untried), no tier C store, no unknown one. Never a path robots.txt keeps
/// bots from.
LinkTo linkTo(Uri u) {
  final host = u.host.toLowerCase(), path = u.path, query = u.queryParameters;
  final store = _linkHosts.entries.where((e) => host == e.key || host.endsWith('.${e.key}')).firstOrNull?.value;
  const page = {'Accept': 'text/html'}, json = {'Accept': 'application/json'};
  LinkTo found(String id, String link, [ShopAsk? ask]) =>
      LinkTo(store: store, name: kStoreNames[store]!, link: link, key: '$store:$id', ask: ask == null || keptOut(ask.url) ? null : ask);
  RegExpMatch? at(String re) => RegExp(re, caseSensitive: false).firstMatch(path);

  switch (store) {
    case final s? when s.startsWith('shopify:'):
      if (at(r'/products/([a-z0-9][a-z0-9_-]*)') case final m?) {
        final link = 'https://${s.substring(8)}/products/${m[1]!.toLowerCase()}';
        return found(m[1]!.toLowerCase(), link, kPageStores.contains(s) ? ShopAsk(Uri.parse('$link.js'), headers: json) : null);
      }
    case 'myntra':
      // …/{id}/buy, or just /{id}
      if (at(r'^/(?:.*/)?(\d{5,})(?:/buy)?/?$') case final m? when host.endsWith('myntra.com')) {
        final link = httpsLink('https://www.myntra.com${path.replaceFirst(RegExp(r'/+$'), '')}') ?? 'https://www.myntra.com/${m[1]}';
        return found(m[1]!, link, ShopAsk(Uri.parse(link), headers: page));
      }
    case 'uniqlo':
      if (at(r'^/in/en/products/(E\d{6}-\d{3})(?:/(\d{2}))?') case final m?) {
        final id = m[1]!.toUpperCase(), group = m[2] ?? '00', colour = query['colorDisplayCode'] ?? '';
        return found(
            id,
            'https://www.uniqlo.com/in/en/products/$id/$group${RegExp(r'^\d\d$').hasMatch(colour) ? '?colorDisplayCode=$colour' : ''}',
            _uniqlo('$id/price-groups/$group/details?includeModelSize=false&httpFailure=true'));
      }
    case 'flipkart':
      final pid = query['pid'] ?? '', m = at(r'^(?:/dl)?(/[^/]+/p/itm[0-9a-z]+)');
      if (m != null && RegExp(r'^[A-Z0-9]{8,24}$').hasMatch(pid)) {
        final link = 'https://www.flipkart.com${m[1]}?pid=$pid'; // nothing else of the query: robots.txt forbids much of it
        return found(pid, link, ShopAsk(Uri.parse(link), headers: page));
      }
      if (m == null && _flipkartShort.contains(host)) {
        return LinkTo(store: store, name: 'Flipkart', link: 'https://$host$path', key: 'https://$host$path', ask: ShopAsk(Uri.https(host, path), headers: page), short: true);
      }
    case 'zara':
      if (at(r'^/([a-z]{2}/[a-z]{2}/[^/]+-p(\d+)\.html)') case final m?) return found(m[2]!, 'https://www.zara.com/${m[1]}');
    case 'hm':
      if (at(r'/productpage\.(\d+)\.html') case final m?) return found(m[1]!, 'https://www2.hm.com/en_in/productpage.${m[1]}.html');
    case 'amazon':
      if (at(r'/(?:dp|gp/product|gp/aw/d)/([a-z0-9]{10})(?:/|$)') case final m?) return found(m[1]!.toUpperCase(), 'https://www.amazon.in/dp/${m[1]!.toUpperCase()}');
    case 'ajio':
      if (at(r'/p/(\d{6,}(?:_[a-z0-9]+)?)/?$') case final m?) return found(m[1]!.toLowerCase(), 'https://$host$path');
    case 'nykaa':
      if (at(r'/p/(\d{4,})/?$') case final m? when host.endsWith('nykaafashion.com')) return found(m[1]!, 'https://$host$path');
    case 'tatacliq':
      if (at(r'/p-(mp\d{6,})/?$') case final m?) return found(m[1]!.toLowerCase(), 'https://$host$path');
  }
  // a store Ambara knows says which product in the path; another may say it in the query, so only the trackers go
  final kept = {
    if (store == null)
      for (final e in query.entries)
        if (!RegExp(r'^(utm_|fbclid|gclid|igsh|srsltid)').hasMatch(e.key)) e.key: e.value,
  };
  final bare = 'https://$host$path', full = kept.isEmpty ? bare : Uri.https(host, path, kept).toString();
  final link = httpsLink(full) ?? httpsLink(bare);
  return LinkTo(store: store, name: kStoreNames[store] ?? host.replaceFirst('www.', ''), link: link, key: link ?? full);
}

ShopAsk _uniqlo(String path) => ShopAsk(Uri.parse('https://www.uniqlo.com/in/api/commerce/v5/en/products/$path'),
    headers: const {'Accept': 'application/json', 'x-fr-clientid': 'uq.in.web-spa'});

/// Flipkart's own short links: fktr.in → dl.flipkart.com → its product page.
const _flipkartShort = {'fktr.in', 'dl.flipkart.com'};

/// Whether robots.txt keeps bots from [u] (read on 1 Dec 2026, the parts a product link can meet): checked before a
/// request, and before following a moved page.
// ponytail: written in, not fetched. Myntra's file lists some 700 paths, most of them old sale and spam pages.
bool keptOut(Uri u) {
  if (u.pathSegments.where((s) => s.isNotEmpty).lastOrNull == 'search') return true;
  final path = u.path.toLowerCase();
  if (u.host.endsWith('myntra.com')) return _myntraOut.hasMatch(path);
  if (u.host.endsWith('flipkart.com')) {
    return RegExp(r'/(all|pp|product-reviews|search|filters)(/|$)|^/(dynamic|reviews|sc|ps|amp|alliances)/').hasMatch(path) ||
        u.queryParameters.keys.any(const {'colorSelected', 'sizeSelected', 'layout', 'primarySection', 'sort', 'page'}.contains);
  }
  return false;
}

final _myntraOut = RegExp(r'/(name|brand|premium|designer|stylist|mystylist|redirect|mailers|size-chart|filters[^/]*|public|dist|html|cheap|worst|special-'
    r'|selected-|zara|ajio|amazon|meesho|decathlon|dunhill|erke|exclusivelane|facit|fnf|footfun|g-divas|genesis|gliders|hidekraft|homme|inaya|ipanema'
    r"|nallis?|pernia('s|%27s?)?|rmkv|ufo|ufo-clothing|ufym|vacation-shop|virat-kohli|anushka-sharma|bobby-brown|cobblerz|dhwani|dorall-collection)(/|$)"
    r'|^/(user|shop|proxy|gateway)/|duplicat|counter-?feit|first-?cry|ssss|bagsss|captcha|\.(com|in)(/|$)');

// ---- reading a product page -----------------------------------------------------------------------

/// [body] (the answer to [to]'s ask) as a product; throws when it can't be read, or is another product.
/// [stock]: Uniqlo's second answer (l2s), when it came.
Imported readProduct(LinkTo to, String body, {String? stock}) => switch (to.store) {
      final s? when s.startsWith('shopify:') && kPageStores.contains(s) => _readShopifyPage(to, body),
      'myntra' => _readMyntraPage(to, body),
      'uniqlo' => _readUniqloPage(to, body, stock),
      'flipkart' => _readFlipkartPage(to, body),
      _ => throw const FormatException('Not a store Ambara reads'),
    };

Imported _imported(LinkTo to,
        {required String? name,
        String? link,
        String? brand,
        String? type,
        String? colour,
        String? pattern,
        String? fit,
        List<String> occasions = const [],
        int? price,
        List<String> sizes = const [],
        List<String> inStock = const [],
        required Iterable<Object?> images}) =>
    name == null
        ? throw const FormatException('No product there')
        : Imported(
            store: to.store!,
            name: _shortName(name, brand),
            link: link ?? to.link!,
            brand: brand,
            type: _typeIn(type) ?? _typeIn(name),
            colour: _colourIn(colour) ?? _colourIn(name),
            pattern: _patternIn(pattern) ?? _patternIn(name),
            fit: fitIn(fit) ?? fitIn(name),
            occasions: occasions,
            price: price == null || price <= 0 ? null : price,
            sizes: sizes,
            inStock: inStock,
            images: {for (final i in images) if (_picture(to.store!, i) case final p?) p}.toList(),
          );

/// A product's name without its brand in front (the brand has its own place), 120 letters at most.
String _shortName(String name, String? brand) {
  final s = brand != null && name.toLowerCase().startsWith('${brand.toLowerCase()} ') ? name.substring(brand.length + 1).trim() : name;
  return s.length > 120 ? s.substring(0, 120).trim() : s;
}

const _fitWords = 'slim|skinny|fitted|tailored|tapered|regular|straight|classic|relaxed|loose|comfort|wide|baggy|oversized?|boxy';
final _fits = RegExp('\\b($_fitWords)[\\s-]+fit\\b|^($_fitWords)\$');

/// Ambara's word for how a piece fits: "Slim Fit" → Fitted. Only where "fit" follows, or the word is all there is.
String? fitIn(String? text) {
  final m = _fits.firstMatch(text?.toLowerCase().trim() ?? '');
  return switch (m?[1] ?? m?[2]) {
    null => null,
    'regular' || 'straight' || 'classic' => 'Regular',
    'relaxed' || 'loose' || 'comfort' || 'wide' || 'baggy' => 'Relaxed',
    'oversize' || 'oversized' || 'boxy' => 'Oversized',
    _ => 'Fitted',
  };
}

/// Shopify's product JSON (/products/{handle}.js): its prices are in paise.
Imported _readShopifyPage(LinkTo to, String body) {
  final p = _map(jsonDecode(body)), name = _str(p?['title']), options = [for (final o in _list(p?['options'])) if (_map(o) case final o?) o];
  int option(Set<String> names) => options.indexWhere((o) => names.contains(_str(o['name'])?.toLowerCase()));
  final size = option(const {'size'}), colour = option(const {'color', 'colour'});
  List<String> values(int i) => i < 0 ? const [] : [for (final v in _list(options[i]['values'])) if (_str(v) case final v?) v];
  final price = _int(p?['price']), words = (_str(p?['description']) ?? '').replaceAll(RegExp(r'<[^>]*>'), ' ');
  return _imported(
    to,
    name: name,
    brand: to.store == kRareRabbit ? _str(p?['vendor']) : kStoreNames[to.store], // as in a search: the others' vendors are codes and companies
    type: _str(p?['type']),
    colour: values(colour).firstOrNull,
    pattern: _patternIn(name) ?? words,
    fit: fitIn(name) ?? words,
    price: price == null ? null : (price / 100).round(),
    sizes: values(size),
    inStock: size < 0 ? const [] : _each(_list(p?['variants']), (v) => v['available'] == true ? _str(v['option${size + 1}']) : null).toSet().toList(),
    images: _list(p?['images']),
  );
}

/// Myntra's product page: `pdpData` in its `window.__myx = {...}`.
Imported _readMyntraPage(LinkTo to, String body) {
  final p = _map(_map(_cutJson(body, 'window.__myx'))?['pdpData']), says = _map(p?['articleAttributes']), price = _map(p?['price']);
  final id = to.key.split(':').last;
  if ('${_int(p?['id'])}' != id) throw const FormatException('Another product');
  final albums = [for (final a in _list(_map(p?['media'])?['albums'])) if (_map(a) case final a?) a];
  final album = albums.where((a) => a['name'] == 'default').firstOrNull ?? albums.firstOrNull;
  final sizes = [for (final s in _list(p?['sizes'])) if (_map(s) case final s?) s];
  return _imported(
    to,
    name: _str(p?['name']),
    link: switch (_str(p?['landingPageUrl'])) {
      final l? when l.endsWith('/$id/buy') => httpsLink('https://www.myntra.com/${l.replaceFirst(RegExp('^/+'), '')}'),
      _ => null,
    },
    brand: _str(_map(p?['brand'])?['name']),
    type: _str(_map(p?['analytics'])?['articleType']),
    colour: _str(p?['baseColour']),
    pattern: _str(says?['Patterns']) ?? _str(says?['Print or Pattern Types']),
    fit: _str(says?['Fit']),
    occasions: [
      for (final (word, tag) in const [('formal', 'Office'), ('casual', 'Weekend'), ('party', 'Party'), ('festive', 'Special occasion')])
        if ((_str(says?['Occasions']) ?? '').toLowerCase().contains(word)) tag,
    ],
    price: _int(price?['discounted']) ?? _int(price?['mrp']) ?? _int(p?['mrp']),
    sizes: [for (final s in sizes) if (_str(s['label']) case final l?) l],
    inStock: [for (final s in sizes) if (s['available'] == true) if (_str(s['label']) case final l?) l],
    images: [for (final i in _list(album?['images'])) _map(i)?['secureSrc'] ?? _map(i)?['src']],
  );
}

/// Uniqlo's product details: the pictures of the colour the link names (else the one its page opens on), then the
/// extra shots; [stock]: what is in stock of that colour, size by size.
Imported _readUniqloPage(LinkTo to, String body, String? stock) {
  final p = _map(_map(jsonDecode(body))?['result']), images = _map(p?['images']), main = _map(images?['main']) ?? const <String, dynamic>{};
  List<Map<String, dynamic>> named(String k) => [for (final c in _list(p?[k])) if (_map(c) case final c?) c];
  final asked = Uri.parse(to.link!).queryParameters['colorDisplayCode'];
  final first = _str(_map(_map(p?['representative'])?['color'])?['displayCode']);
  final code = named('colors').any((c) => c['displayCode'] == asked) ? asked : first;
  final prices = _map(p?['prices']);
  var inStock = const <String>[];
  if (stock != null) {
    try {
      final r = _map(_map(jsonDecode(stock))?['result']), stocks = _map(r?['stocks']);
      final codes = {
        for (final l in _list(r?['l2s']))
          if (_map(l) case final l?)
            if (_map(l['color'])?['displayCode'] == code && _map(stocks?[l['l2Id']])?['statusCode'] != 'STOCK_OUT' && l['sales'] != false)
              _map(l['size'])?['displayCode'],
      };
      inStock = [for (final s in named('sizes')) if (codes.contains(s['displayCode'])) if (_str(s['name']) case final n?) n];
    } catch (_) {} // the piece doesn't need it
  }
  return _imported(
    to,
    name: _str(p?['name']),
    brand: 'Uniqlo',
    colour: _str(named('colors').where((c) => c['displayCode'] == code).firstOrNull?['name']),
    price: _int(_map(prices?['promo'])?['value']) ?? _int(_map(prices?['base'])?['value']),
    sizes: [for (final s in named('sizes')) if (_str(s['name']) case final n?) n],
    inStock: inStock,
    images: [_map(main[code])?['image'], for (final s in _list(images?['sub'])) _map(s)?['image']],
  );
}

/// Flipkart's page: its JSON-LD Product, and only when that is the product asked for (its sku is the link's `pid`).
/// No sizes: the page doesn't list them reliably.
Imported _readFlipkartPage(LinkTo to, String body) {
  final pid = to.key.split(':').last;
  for (final m in RegExp(r'<script[^>]*application/ld\+json[^>]*>(.*?)</script>', dotAll: true, caseSensitive: false).allMatches(body)) {
    final Object? json;
    try {
      json = jsonDecode(m[1]!);
    } catch (_) {
      continue;
    }
    for (final o in json is List ? json : [json]) {
      final p = _map(o);
      if (p?['@type'] != 'Product' || _str(p?['sku']) != pid) continue;
      final offers = p?['offers'], offer = _map(offers is List ? offers.firstOrNull : offers), image = p?['image'];
      return _imported(
        to,
        name: _str(p?['name']),
        brand: _str(_map(p?['brand'])?['name']),
        type: _str(p?['category']),
        colour: _str(p?['color']),
        price: offer?['priceCurrency'] == 'INR' ? _int(offer?['price']) : null,
        images: image is List ? image : [image],
      );
    }
  }
  throw const FormatException('Not the product asked for');
}

/// The find [p] that was bought: what its [page] said, else what the result itself says. A Shopify page opens on the
/// product's first colour, so of a find in another one (`?variant=`) the colour and the pictures are the find's.
Imported importedFrom(Product p, [Imported? page]) {
  if (page != null && !p.url.contains('?variant=')) return page;
  final store = servedBy(p.store), look = readLook(p);
  final images = [for (final i in [p.image, ...p.images]) if (_picture(store, i) case final u?) u];
  if (page != null) {
    return Imported(
      store: page.store,
      name: page.name,
      link: page.link,
      brand: page.brand,
      type: page.type,
      colour: look.colour ?? page.colour,
      pattern: page.pattern,
      fit: page.fit,
      occasions: page.occasions,
      price: page.price,
      sizes: page.sizes,
      inStock: page.inStock,
      images: images,
    );
  }
  return Imported(
    store: store,
    name: _shortName(p.name, p.brand),
    link: linkTo(Uri.parse(p.url)).link ?? p.url,
    brand: p.brand,
    type: look.type,
    colour: look.colour,
    pattern: look.pattern,
    fit: fitIn(p.name),
    price: p.price,
    sizes: p.sizes,
    inStock: p.sizesInStock ? p.sizes : const [],
    images: images,
  );
}

/// Where each store keeps its pictures (a Shopify shop: Shopify's host or its own): one anywhere else is left out.
const _pictureHosts = {
  'myntra': ['myntassets.com'],
  'uniqlo': ['image.uniqlo.com'],
  'flipkart': ['flixcart.com'],
  'amazon': ['media-amazon.com', 'ssl-images-amazon.com'],
  'ajio': ['ajio.com'],
  'nykaa': ['nykaa.com', 'nykaafashion.com'],
  'tatacliq': ['tatacliq.com'],
};

/// A store's picture as Ambara asks for it: https, from the store's own picture host, about 1024 px high where the
/// host makes sizes; null when it isn't one.
String? _picture(String store, Object? o) {
  final s = _https(o);
  if (s == null) return null;
  final sized = switch (store) {
    'myntra' => s.replaceAll(r'($height)', '1024').replaceAll(r'($width)', '768').replaceAll(r'($qualityPercentage)', '90'),
    'flipkart' => s.replaceFirst(RegExp(r'/image/\d+/\d+/'), '/image/1024/1024/'),
    'amazon' => s.replaceFirstMapped(RegExp(r'\._[^/]*_\.(jpe?g|png|webp)$'), (m) => '._AC_UL1024_.${m[1]}'),
    _ => s,
  };
  var u = Uri.tryParse(sized);
  final shopify = store.startsWith('shopify:');
  if (u == null || !(shopify ? ['cdn.shopify.com', store.substring(8)] : _pictureHosts[store] ?? const []).any((h) => u!.host == h || u.host.endsWith('.$h'))) return null;
  if (shopify) u = u.replace(queryParameters: {...u.queryParameters, 'height': '1024'});
  return '$u';
}

// ---- asking ---------------------------------------------------------------------------------------

/// found: [got] is the product; refused, blocked, failed: as a search's; null outcome: Ambara doesn't read [to].
typedef LinkAnswer = ({LinkTo to, ShopOutcome? outcome, Imported? got});

/// The most a product picture may weigh.
const _maxPicture = 8 * 1024 * 1024;

extension LinkReader on ShopEngine {
  /// Whether a link to [to]'s store may be asked for now: Shopping on, and the store's own switch.
  bool reads(LinkTo to) => data.shopping && to.ask != null && (!kTierB.contains(to.store) || (data.on?.contains(to.store) ?? true));

  /// The product behind [u]: one request (Uniqlo: a second for its stock; a Flipkart short link: its own hosts first),
  /// after any still under way at that store. Never throws.
  Future<LinkAnswer> readLink(Uri u) {
    final to = linkTo(u);
    return reads(to) ? _turn(to.store!, () => _readLink(to)) : Future.value((to: to, outcome: null, got: null));
  }

  Future<LinkAnswer> _readLink(LinkTo first) async {
    var to = first;
    if (first.short) {
      if (blocked(to.store!)) return (to: to, outcome: ShopOutcome.blocked, got: null);
      try {
        final r = await first.ask!.send(client, hosts: _flipkartShort, enough: (at) {
          final there = linkTo(at);
          if (there.store == 'flipkart' && !there.short) to = there;
          return !identical(to, first);
        }).timeout(kShopTimeout);
        if (const {403, 429, 430}.contains(r.statusCode)) return (to: to, outcome: await _refused(to.store!), got: null);
      } catch (_) {
        return (to: first, outcome: ShopOutcome.failed, got: null);
      }
      if (to.ask == null || to.short) return (to: to, outcome: null, got: null); // without its pid, or nowhere
    }
    final (outcome, body) = await _fetch(to.store!, to.ask!, page: true);
    if (body == null) return (to: to, outcome: outcome, got: null);
    String? stock;
    if (to.store == 'uniqlo') {
      final m = RegExp(r'/products/([^/]+)/(\d\d)').firstMatch(to.link!)!;
      (_, stock) = await _fetch('uniqlo', _uniqlo('${m[1]}/price-groups/${m[2]}/l2s?withPrices=true&withStocks=true&httpFailure=true'), page: true);
    }
    try {
      return (to: to, outcome: outcome, got: readProduct(to, body, stock: stock));
    } catch (_) {
      return (to: to, outcome: ShopOutcome.failed, got: null);
    }
  }

  /// One of [p]'s pictures; null when it didn't come. A no from the store's picture host is the store's no.
  Future<http.Response?> picture(String store, String url) => _turn(store, () async {
        if (blocked(store) || !data.shopping) return null;
        try {
          final r = await ShopAsk(Uri.parse(url), headers: const {'Accept': 'image/*'}).send(client).timeout(kShopTimeout);
          if (const {403, 429, 430}.contains(r.statusCode)) await _refused(store);
          return r.statusCode == 200 && r.bodyBytes.length <= _maxPicture ? r : null;
        } catch (_) {
          return null;
        }
      });
}

// ---- which photo is which -------------------------------------------------------------------------

/// What the clothes model sees in one photo, as shares of it: face skin, hair and clothes; [wide]: the width of the
/// clothes over their height. All 0: no person in it (a flat photo, or no model). [legs]: only for a bottom, see [legsLook].
typedef ShotLook = ({double face, double hair, double clothes, double wide, double? legs});

/// [c]: cutout.dart's Classes of a photo [w] × [h].
ShotLook shotLook(Classes? c, int w, int h) {
  const flat = (face: 0.0, hair: 0.0, clothes: 0.0, wide: 0.0, legs: null);
  if (c == null || !hasPerson(c)) return flat;
  final n = List.filled(6, 0);
  for (final v in c) {
    if (v < 6) n[v]++;
  }
  final box = maskBox(Uint8List.fromList([for (final v in c) v == 4 ? 1 : 0]), w, h);
  double share(int k) => n[k] / c.length;
  return (face: share(3), hair: share(1), clothes: share(4), wide: box == null ? 0 : (box.$3 - box.$1) / (box.$4 - box.$2), legs: null);
}

/// [look] for a bottom, whose cut-out of that photo is [m]: `wide` is the cut-out's own, `legs` its share of the photo, 0
/// when it doesn't stand whole and upright there (someone sits, or a pocket from close by). [short]: shorts.
ShotLook legsLook(ShotLook look, Mask m, int w, int h, {bool short = false}) {
  final b = maskBox(m, w, h);
  if (b == null) return (face: look.face, hair: look.hair, clothes: look.clothes, wide: look.wide, legs: 0);
  final bw = b.$3 - b.$1, bh = b.$4 - b.$2, off = [b.$1 <= 1, b.$2 <= 1, b.$3 >= w - 1, b.$4 >= h - 1].where((v) => v).length;
  return (
    face: look.face,
    hair: look.hair,
    clothes: look.clothes,
    wide: bw / bh,
    legs: off < 2 && bh * 10 >= bw * (short ? 7 : 15) ? maskArea(m) / (w * h) : 0,
  );
}

/// The views a piece can have, as the strip cycles through them (null: skip).
const kViews = ['Front', 'Back', 'Side'];

/// A guess at what each photo shows, in the store's order; the owner always confirms it. Hair without a face: the
/// back. Clothes much narrower than the front's: the side. The first of the others (a face, a headless model, a flat
/// photo): the front; of a bottom, the one it stands largest in. One photo each, the rest are skipped.
// ponytail: a flat photo of a back reads as nothing (no labels, no person): the owner taps it once.
List<String?> guessViews(List<ShotLook> shots) {
  final out = List<String?>.filled(shots.length, null);
  if (shots.isEmpty) return out;
  bool back(ShotLook s) => s.hair >= 0.004 && s.face < 0.002;
  final most = [for (final s in shots) back(s) ? 0.0 : s.legs ?? 0.0].reduce(math.max);
  final front = math.max(0, shots.indexWhere((s) => !back(s) && (most == 0 || s.legs == most)));
  out[front] = 'Front';
  for (final (i, s) in shots.indexed) {
    if (i == front) continue;
    if (back(s)) {
      if (!out.contains('Back')) out[i] = 'Back';
    } else if (s.wide > 0 && s.legs != 0 && s.wide < shots[front].wide * 0.72 && !out.contains('Side')) {
      out[i] = 'Side';
    }
  }
  return out;
}
