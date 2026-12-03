// A screenshot of an order or a product page, read from the lines of text the phone found in it and where each one is
// (docs/shopping S16): the piece's name, brand, size, colour and price, a product link if one can be read, and where the
// product's picture is. Plain rules, pinned by made-up pages in test/shot_test.dart. The lines are never kept: an order
// page also has an address, a phone number and how it was paid ([isPrivate]).
import 'dart:math' as math;
import 'dart:ui' show Rect;

import 'cutout.dart' show Pix;
import 'garment.dart';
import 'shop.dart';

/// One line of text and its box, in the screenshot's own pixels.
typedef ShotLine = ({String text, Rect box});

/// What the lines say (null: not there). [at]: where the name stands; [store]: a store's name ("Myntra").
typedef ShotRead = ({
  String name,
  String? brand,
  String? size,
  PieceLook look,
  String? fit,
  int? price,
  String? store,
  Rect at,
});

// ---- what is never taken ---------------------------------------------------------------------------

const _places = r'road|rd|marg|nagar|colony|society|apartments?|bunglows?|bungalows?|residency|district|taluka|near|opp|opposite|behind'
    r'|gujarat|maharashtra|delhi|karnataka|tamil\s?nadu|telangana|rajasthan|punjab|haryana|kerala|bihar|bengal|pradesh';

/// What [isPrivate] looks for, as the script in a store's page has it too (account.dart): the capitals don't matter.
const kPrivate = // a person, a phone number, an email, a long number
    r'\S@\S|\b[6-9]\d{4}[\s-]?\d{5}\b|\d{9,}|\b(?:address|pin\s?code|landmark|recipient|receiver|billing|phone|mobile|contact|e-?mail|otp|password'
    r'|deliver(?:y|ing|ed)?\s+to|ship(?:ping|ped)?\s+to|sold\s+to|bill(?:ed)?\s+to)\b|^(?:hello\b|hi,)'
    // a payment
    r'|\b(?:upi|visa|mastercard|rupay|cvv|net\s?banking|wallet|gpay|google\s?pay|phonepe|paytm|amazon\s?pay|cash\s+on\s+delivery|cod|bank|emi|gift\s?card)\b'
    r'|\b(?:credit|debit)\s+card|card\s+ending|paid\s+(?:via|by|using|with|through)|payment|[x*•]{2,}\s?\d{4}\b'
    // an address: a pin code; a door, whose words a piece may have too ("colour block"), by its number; a place beside a number or a comma
    r'|(?<![\d,.₹])[1-9]\d{2}\s?\d{3}(?![\d,.])'
    r'|\b(?:flat|house|plot|block|sector|street|lane|tower|floor)\s*(?:no\.?\s*)?[a-z]?-?\d|\b\d{1,4}(?:st|nd|rd|th|\/?[a-z])?,?\s+(?:street|lane|floor|cross|sector|tower)\b'
    '|^(?=.*[0-9,]).*\\b(?:$_places)\\b';
final _private = RegExp(kPrivate, caseSensitive: false);

/// A line of an address, a phone number, an email, a person or a payment: never part of a piece.
// ponytail: English words and Indian numbers; a bare name ("Asha") says nothing, so what is taken must also read as a piece.
bool isPrivate(String line) => _private.hasMatch(line);

// ---- the rules -------------------------------------------------------------------------------------

/// Lines that are the page's, not the piece's.
final _page = RegExp(
    r'\b(?:order(?:s|ed)?|search|similar|you\s+may|also\s+like|view|see\s+(?:all|more)|shop\s+(?:more|now)|returns?|(?<!armani\s)exchange|refund|rate|rating|reviews?|write|help|sponsored|deals?|coupons?'
    r'|deliver(?:y|ed)?|arriving|shipped|dispatched|packed|confirmed|cancel(?:led)?|track(?!\s?(?:pant|suit|jacket))|invoice|seller|sold\s+by|qty|quantity|total|price|mrp|subtotal|saved|discount|fee|select|add\s+to|buy|bag|cart'
    r'|wishlist|home|categories|account|notifications?|download|today|tomorrow|policy|details?|size|colou?r|off(?![\s-]?white)|video|chart|guide|trending|brands|collection|explore|continue)\b|[₹%>]|\s/\s|\d:\d\d',
    caseSensitive: false);
final _gender = RegExp(r"\b(?:men|women|man|woman|boys?|girls?|unisex)(?:['’]?s)?\b", caseSensitive: false);

const _sizeWord = r'(?:(?:uk|us|eu|ind)\s?)?\d{1,3}(?:\.5)?|[2-9]?x{0,4}[sl](?:[-/\s]\d{2})?|m(?:[-/\s]\d{2})?|(?:x{1,3}[-\s]?)?(?:small|large)|medium|free(?:\s?size)?|one\s?size';
final _size = RegExp('\\bsize\\b\\s*[:\\-–|]?\\s*($_sizeWord)(?![\\w.])', caseSensitive: false);
final _bareSize = RegExp('^(?:$_sizeWord)\$', caseSensitive: false);
final _colour = RegExp(r'\bcolou?r\b\s*[:\-–|]?\s*([a-z][a-z \-/]{2,24})', caseSensitive: false);
// the reader doesn't know the rupee sign well: at the start of a line it can come as R, F, *, { or ?, or not at all
final _amount = RegExp(r'(?:₹|\brs\.?|\binr|^[rf*{?]|^(?=\d{1,2},\d{3}\b))\s?(\d[\d,]{1,9})(?:\.\d{1,2})?', caseSensitive: false);
final _notPaid = RegExp(r'\b(?:listing|saved?|saving|discount|fees?|delivery|shipping|cashback|coupon|convenience|platform|handling|refund|worth|above|under|extra|emi)\b', caseSensitive: false);
final _total = RegExp(r'\b(?:selling\s+price|(?:order|grand|bag)\s+total|total(?:\s+(?:amount|price|paid|order\s+price))?|amount\s+paid|you\s+(?:pay|paid))\b', caseSensitive: false);

/// The stores that sell many brands, so their name on a page is the store's and not the piece's.
const _markets = ['myntra', 'ajio', 'flipkart', 'nykaa', 'tatacliq', 'amazon'];

PieceLook _lookOf(String words) => readLook(RailGarment(id: '', name: words, image: ''));

/// The cheapest rupee amount in [line] that could be what was paid (the crossed-out MRP is dearer); null: none.
int? _paid(String line) {
  if (_notPaid.hasMatch(line)) return null;
  final left = line.replaceAll(RegExp(r'\bm\.?r\.?p\.?\s*:?\s*(?:₹|rs\.?)?\s?[\d,]+(?:\.\d+)?', caseSensitive: false), ' ');
  final all = [for (final m in _amount.allMatches(left)) if (int.tryParse(m[1]!.replaceAll(',', '')) case final n? when n > 0) n];
  return all.isEmpty ? null : all.reduce(math.min);
}

/// The product link in [lines] that Ambara may read (linkTo's asking ones: Myntra, a Shopify shop…), or null. One cut
/// short with "…", as a browser's address bar often is, is not a link.
Uri? linkInShot(Iterable<ShotLine> lines) {
  for (final l in lines) {
    final m = RegExp(r'(?:https?://)?((?:[a-z0-9-]+\.)+(?:com|in|it)/[^\s<>"]{6,})', caseSensitive: false).firstMatch(l.text);
    if (m == null || RegExp(r'…|\.\.').hasMatch(m[1]!)) continue;
    final u = findLink('https://${m[1]}');
    if (u != null && linkTo(u).ask != null) return u;
  }
  return null;
}

/// The product the page is about, the first of them on an order with several; null when no line reads as one (a plain
/// photo, a chat, Ambara's own screen).
ShotRead? readShot(List<ShotLine> all) {
  final lines = [
    for (final l in all.take(400))
      if (l.text.trim() case final t when t.isNotEmpty && t.length <= 200 && !l.box.isEmpty) (text: t.replaceAll(RegExp(r'\s+'), ' '), box: l.box),
  ]..sort((a, b) => a.box.top.compareTo(b.box.top));
  final mine = [for (final l in lines) if (!isPrivate(l.text)) l];
  bool couldBeName(ShotLine l) => l.text.length >= 2 && l.text.length <= 140 && RegExp('[a-zA-Z]').hasMatch(l.text) && !_page.hasMatch(l.text) && !_bareSize.hasMatch(l.text) && !_amount.hasMatch(l.text);

  // a line straight above or below another, in the same column and about as large: the same paragraph
  bool follows(ShotLine up, ShotLine low) {
    final h = math.min(up.box.height, low.box.height), gap = low.box.top - up.box.bottom;
    return (up.box.left - low.box.left).abs() < h * 1.2 && gap > -h * 0.5 && gap < h * 1.1 && math.max(up.box.height, low.box.height) < h * 1.6;
  }

  final kinds = [for (final l in mine) if (couldBeName(l) && _lookOf(l.text).type != null) l];
  for (final kind in kinds) {
    // the whole name: two or three lines of it on a narrow phone
    final name = [kind];
    ShotLine? next(bool up) => mine
        .where((l) => !name.contains(l) && couldBeName(l) && (up ? follows(l, name.first) : follows(name.last, l)))
        .firstOrNull;
    String? brand;
    for (var l = next(true); l != null; l = next(true)) {
      final words = l.text.split(' ');
      if (words.length < 3 && !_gender.hasMatch(l.text)) {
        if (!RegExp(r'\d{3}').hasMatch(l.text) && l.text.length <= 30) brand = l.text; // a brand stands by itself over the name
        break;
      }
      if (name.length == 3) break;
      name.insert(0, l);
    }
    final wide = math.max(name.last.box.width, name.first.box.width);
    for (var l = next(false); l != null && name.length < 3 && name.last.box.width >= wide * 0.7; l = next(false)) {
      name.add(l);
    }
    final at = name.map((l) => l.box).reduce((a, b) => a.expandToInclude(b));
    var words = name.map((l) => l.text).join(' ');
    words = words.length > 120 ? words.substring(0, 120).trim() : words;

    // its card: from beside its name down to the next product's name, or about a dozen lines
    final h = kind.box.height, under = kinds.where((k) => k.box.top > at.bottom + h * 2 && (k.box.left - at.left).abs() < h * 2).firstOrNull;
    final end = math.min(at.bottom + h * 14, under == null ? double.infinity : under.box.top - h * 1.5);
    final card = [for (final l in mine) if (l.box.top >= at.top - h * 0.5 && l.box.bottom <= end && !name.contains(l)) l];
    final size = [for (final l in card) if (_size.firstMatch(l.text) case final m?) (m[1]!.trim(), l.text)].firstOrNull;
    var price = [for (final l in card) if (_paid(l.text) case final p?) p].firstOrNull;
    if (price == null && kinds.length == 1) {
      // an order of one thing: its total, which often stands at the other end of the line
      for (final t in mine.where((l) => _total.hasMatch(l.text) && !_notPaid.hasMatch(l.text))) {
        price ??= [
          for (final l in mine)
            if ((l.box.center.dy - t.box.center.dy).abs() < t.box.height * 0.7)
              if (_paid(l.text) case final p?) p,
        ].firstOrNull;
      }
    }

    final look = _lookOf(words), fit = fitIn(words), gender = _gender.firstMatch(words);
    final sure = (gender == null ? 0 : 2) +
        [look.colour, look.pattern, fit, brand, size, price].where((x) => x != null).length +
        (words.split(' ').length >= 3 ? 1 : 0);
    if (sure < 3 || (size == null && price == null)) continue;

    // "HIGHLANDER Men Solid Shirt": what stands before "Men" is the brand
    if (brand == null && gender != null && gender.start > 1 && words.substring(0, gender.start).trim().split(' ').length <= 4) {
      brand = words.substring(0, gender.start).trim();
      if (_lookOf(brand).colour != null || _lookOf(brand).type != null) brand = null; // "Blue Men's Shirt"
    }
    if (brand != null && words.toLowerCase().startsWith('${brand.toLowerCase()} ')) words = words.substring(brand.length + 1).trim();
    final said = [for (final l in card) if (_colour.firstMatch(l.text) case final m?) _lookOf(m[1]!).colour].whereType<String>().firstOrNull;
    final store = _markets.where((s) => mine.any((l) => RegExp('\\b${kStoreNames[s]!.split(' ').first}\\b', caseSensitive: false).hasMatch(l.text))).firstOrNull;
    return (
      name: words,
      brand: brand,
      size: size?.$1.toUpperCase().replaceFirst(RegExp(r'^(?:FREE|ONE).*'), 'Free size'),
      look: (type: look.type, colour: said ?? look.colour ?? (size == null ? null : _lookOf(size.$2).colour), pattern: look.pattern),
      fit: fit,
      price: price,
      store: kStoreNames[store],
      at: at,
    );
  }
  return null;
}

// ---- the product's picture -------------------------------------------------------------------------

/// Where the product's picture is in the screenshot [p], in fractions of it: the block that is neither the page's own
/// colour nor text ([texts], in fractions too), beside the name [at] as on an order, else the largest above it as on a
/// product page, else the largest. null: none large enough.
// ponytail: blocks of colour, no model: two pictures that touch are one, and a banner as high as a picture can win.
Rect? pictureIn(Pix p, List<Rect> texts, Rect at) {
  final w = p.w, h = p.h, px = p.rgba;
  // the page's own colours, in 32 steps a channel: along its left and right edges, and the near-white or near-black of
  // its cards. (Any large colour would take a plain shirt with it.)
  final edge = <int, int>{}, all = <int, int>{};
  int step(int k) => (px[k * 4] >> 3) << 10 | (px[k * 4 + 1] >> 3) << 5 | px[k * 4 + 2] >> 3;
  for (var k = 0; k < w * h; k++) {
    final s = step(k), x = k % w;
    all[s] = (all[s] ?? 0) + 1;
    if (x < 2 || x >= w - 2) edge[s] = (edge[s] ?? 0) + 1;
  }
  (int, int, int) colour(int s) => (s >> 10 << 3, (s >> 5 & 31) << 3, (s & 31) << 3);
  bool isCard(int s) {
    final (r, g, b) = colour(s);
    final hi = math.max(r, math.max(g, b)), lo = math.min(r, math.min(g, b));
    return hi - lo <= 16 && (lo >= 224 || hi <= 48);
  }

  final ground = [
    for (final MapEntry(key: s, value: n) in all.entries)
      if ((edge[s] ?? 0) * 8 >= h * 4 || (n * 8 >= w * h && isCard(s))) colour(s),
  ];
  bool isGround(int k) => ground.any((g) => (px[k * 4] - g.$1 - 4).abs() < 14 && (px[k * 4 + 1] - g.$2 - 4).abs() < 14 && (px[k * 4 + 2] - g.$3 - 4).abs() < 14);
  final ink = List.generate(w * h, (k) => !isGround(k), growable: false);
  for (final t in texts) {
    for (var y = math.max(0, (t.top * h).floor() - 1); y <= math.min(h - 1, (t.bottom * h).ceil()); y++) {
      for (var x = math.max(0, (t.left * w).floor() - 1); x <= math.min(w - 1, (t.right * w).ceil()); x++) {
        ink[y * w + x] = false;
      }
    }
  }

  final blocks = <Rect>[], todo = <int>[];
  for (var start = 0; start < w * h; start++) {
    if (!ink[start]) continue;
    ink[start] = false;
    todo.add(start);
    var x0 = w, y0 = h, x1 = 0, y1 = 0, n = 0;
    while (todo.isNotEmpty) {
      final k = todo.removeLast(), x = k % w, y = k ~/ w;
      n++;
      x0 = math.min(x0, x);
      x1 = math.max(x1, x + 1);
      y0 = math.min(y0, y);
      y1 = math.max(y1, y + 1);
      // two pixels away is still the same thing (a thin gap in a pale picture)
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          final nx = x + dx, ny = y + dy;
          if (nx < 0 || ny < 0 || nx >= w || ny >= h || !ink[ny * w + nx]) continue;
          ink[ny * w + nx] = false;
          todo.add(ny * w + nx);
        }
      }
    }
    final bw = x1 - x0, bh = y1 - y0;
    if (bw * 8 < w || bh * 20 < h || bw > bh * 2 || bh > bw * 3 || n * 4 < bw * bh) continue;
    blocks.add(Rect.fromLTRB(x0 / w, y0 / h, x1 / w, y1 / h));
  }
  Rect? largest(Iterable<Rect> l) => l.isEmpty ? null : l.reduce((a, b) => a.width * a.height >= b.width * b.height ? a : b);
  final beside = largest(blocks.where((b) => b.top < at.bottom && b.bottom > at.top && !b.overlaps(at)));
  final found = beside ?? largest(blocks.where((b) => b.center.dy < at.top)) ?? largest(blocks);
  return found?.inflate(0.008).intersect(const Rect.fromLTWH(0, 0, 1, 1));
}
