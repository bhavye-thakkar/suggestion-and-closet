// Picks a look from the closet for one day's weather. Plain rules, no network: the website has the
// same ones (web/components/closet/stylist.ts), and both are checked against test/stylist_cases.json.
//
// ponytail: warmth, rain and colour are read from a piece's words ("Hoodie", "suede", "Olive").
// A piece whose words say nothing counts as middling; add fields to the Add form if that is too blunt.
import 'dart:math' as math;

import 'garment.dart';
import 'taste.dart';
import 'weather.dart';

const kTop = 'tees-shirts', kBottom = 'bottom-wear', kSocks = 'socks', kShoes = 'shoes', kWatch = 'watches';

/// The order a look is always shown in.
const kSlots = [kTop, kBottom, kWatch, kSocks, kShoes];

/// One piece per slot (a slot whose category is empty is missing).
typedef Look = Map<String, RailGarment>;
typedef Closet = Map<String, List<RailGarment>>;

// ---- what a piece's words say ----------------------------------------------------------------

// First match wins, so the more telling word stands first. Warmth: 0.5 = beachwear … 4.5 = winter coat.
final _warmth = <String, List<(RegExp, double)>>{
  kTop: [
    (RegExp(r'\b(coat|parka|puffer)\b'), 4.5),
    (RegExp(r'\b(jacket|cardigan|sweater|jumper|wool|lambswool)\b'), 4),
    (RegExp(r'\b(hoodie|sweatshirt|sweat|fleece)\b'), 3.5),
    (RegExp(r'\b(tank|sleeveless|vest)\b'), 0.5),
    (RegExp(r'\b(linen|short sleeve)'), 0.8),
    (RegExp(r'\b(tee|t-shirt|tshirt|polo)\b'), 1),
    (RegExp(r'\b(henley|breton|long sleeve|shirt|oxford|flannel|knit)\b'), 2.1),
  ],
  kBottom: [
    (RegExp(r'\b(shorts?|skirt)\b'), 1),
    (RegExp(r'\b(wool|corduroy|cord|thermal|fleece)\b'), 3.4),
    (RegExp(r'\b(linen)\b'), 1.3),
    (RegExp(r'\b(jeans?|denim)\b'), 2.5),
    (RegExp(r'\b(chinos?|trousers?|pants|joggers?)\b'), 2),
  ],
  kSocks: [
    (RegExp(r'\b(hiking|merino|wool|thermal)\b'), 3.2),
    (RegExp(r'\b(ankle|no-show|liner)\b'), 1),
  ],
  kShoes: [
    (RegExp(r'\b(sandals?|slides?|flip)'), 0.6),
    (RegExp(r'\b(boots?|chelsea)\b'), 3),
    (RegExp(r'\b(runners?|running|loafers?)\b'), 1.7),
  ],
};

// How dressed-up a piece is, 0 … 2.
final _formal = <(RegExp, double)>[
  (RegExp(r'\b(hoodie|shorts|running|runners?|smartwatch|cargo|joggers?|sandals?)\b'), 0),
  (RegExp(r'\b(graphic|oversized|sweat|sweatshirt)\b'), 0.2),
  (RegExp(r'\b(oxford|blazer|dress|loafers?)\b'), 1.7),
  (RegExp(r'\b(chelsea|chinos?|cardigan)\b'), 1.3),
  (RegExp(r'\b(chronograph|polo)\b'), 1),
  (RegExp(r'\b(shirt|diver|breton|henley|jeans?|sneakers?)\b'), 0.8),
  (RegExp(r'\b(tee|t-shirt)\b'), 0.4),
];

final _rainBad = RegExp(r'\b(suede|canvas|leather sole|silk|linen)\b');
final _rainGood = RegExp(r'\b(water resistant|waterproof|diver|gore|rubber|ripstop|fleece)\b');
final _pale = RegExp(r'\b(white|bone|cream|khaki|light wash|oatmeal|beige)\b');

// Colour families; the first five are calm and go with anything.
final _colour = <(String, RegExp)>[
  ('black', RegExp(r'\b(black|charcoal)\b')),
  ('grey', RegExp(r'\b(gr[ea]y|heather|steel)\b')),
  ('light', RegExp(r'\b(white|bone|cream|oat|oatmeal|ivory)\b')),
  ('tan', RegExp(r'\b(khaki|tan|beige|sand|camel|brown)\b')),
  ('blue', RegExp(r'\b(navy|indigo|denim|midnight|light wash|blue)\b')),
  ('sky', RegExp(r'\b(sky)\b')),
  ('green', RegExp(r'\b(olive|forest|green|sage|teal|turquoise)\b')),
  ('purple', RegExp(r'\b(lilac|purple|lavender|plum)\b')),
  ('red', RegExp(r'\b(brick|red|burgundy|rust|maroon)\b')),
  ('yellow', RegExp(r'\b(ochre|yellow|mustard|volt|gold)\b')),
  ('pink', RegExp(r'\b(pink|rose|coral|orange)\b')),
];
const _calm = {'black', 'grey', 'light', 'tan', 'blue'};

String _all(RailGarment g) => pieceWords(g);

/// In the wash, put away or still on its way: not offered (a piece already chosen stays).
bool offered(RailGarment g) => g.status != 'washing' && g.status != 'unavailable' && g.status != 'arriving';

/// The name speaks first; the description only when the name says nothing.
T? _read<T>(RailGarment g, T? Function(String words) rule) => rule(g.name.toLowerCase()) ?? rule(_all(g));

// Read once per piece (pieces never change; an edit makes a new one): a build scores every pair of pieces several times.
final _warmthOf = <String, Expando<double>>{}, _formalOf = Expando<double>(), _colourOf = Expando<(String?,)>();

double warmthOf(String slot, RailGarment g) => (_warmthOf[slot] ??= Expando())[g] ??=
    _read(g, (w) {
      for (final (re, v) in _warmth[slot] ?? const <(RegExp, double)>[]) {
        if (re.hasMatch(w)) return v;
      }
      return null;
    }) ??
    2;

double formalOf(RailGarment g) => _formalOf[g] ??=
    _read(g, (w) {
      for (final (re, v) in _formal) {
        if (re.hasMatch(w)) return v;
      }
      return null;
    }) ??
    0.7;

String? colourOf(RailGarment g) => (_colourOf[g] ??= (
      _read(g, (w) {
        for (final (name, re) in _colour) {
          if (re.hasMatch(w)) return name;
        }
        return null;
      }),
    ))
        .$1;

// ---- scores ----------------------------------------------------------------------------------

double _between(double v, double lo, double hi) => math.max(lo, math.min(hi, v));

/// The warmth a top / a bottom should have when it feels like [f] °C.
double topWarmthFor(double f) => _between(4.5 - (f - 2) * 0.1286, 0.8, 4.5);
double bottomWarmthFor(double f) => _between(3.3 - (f - 5) * 0.085, 0.9, 3.5);

/// A steady little nudge (0 … 0.35) from the day and the piece, so equal pieces take turns.
double _nudge(String seed, String id) {
  var h = 2166136261;
  for (final c in '$seed|$id'.codeUnits) {
    h = ((h ^ c) * 16777619) & 0xFFFFFFFF;
  }
  return (h % 1000) / 1000 * 0.35;
}

/// Why [g] isn't for [day], in words; null when it is. Warmth and rain only: no taste, no turns (ChatGPT's picks are
/// checked with it, suggest.dart; [suggestLook] doesn't use it).
String? weatherMiss(String slot, RailGarment g, DayWeather day) {
  final want = switch (slot) { kTop => topWarmthFor(day.feels), kBottom => bottomWarmthFor(day.feels), _ => null };
  final off = want == null ? 0.0 : warmthOf(slot, g) - want;
  if (off >= 1.5) return 'too warm for ${day.hi.round()}°';
  if (off <= -1.5) return 'too thin for ${day.lo.round()}°';
  final words = _all(g);
  final rain = _rainBad.hasMatch(words) ||
      (slot == kShoes && RegExp(r'\bloafers?\b').hasMatch(words)) ||
      (slot == kWatch && RegExp(r'\bleather\b').hasMatch(words));
  return day.wet && rain ? 'not for rain' : null;
}

/// Mild and dry: what we dress for when there is no forecast.
const noWeather = DayWeather(date: '', code: 2, hi: 26, lo: 20, feelsHi: 26, feelsLo: 20);

double _own(String slot, RailGarment g, DayWeather day, String seed, List<Look> worn, Taste taste) {
  var s = _nudge(seed, g.id) + tasteScore(taste, g, colourOf(g), cut: slot == kTop || slot == kBottom);
  if (g.status == 'worn') s -= 1; // on the chair: worn lately
  final words = _all(g), f = day.feels;
  switch (slot) {
    case kTop:
      s -= (warmthOf(slot, g) - topWarmthFor(f)).abs() * 1.5;
    case kBottom:
      s -= (warmthOf(slot, g) - bottomWarmthFor(f)).abs() * 1.2;
    case kSocks || kShoes:
      s -= (warmthOf(slot, g) - bottomWarmthFor(f)).abs() * 0.6;
  }
  if (day.wet) {
    if (_rainBad.hasMatch(words)) s -= 2.5;
    if (slot == kShoes && RegExp(r'\bloafers?\b').hasMatch(words)) s -= 1.5;
    if (slot == kWatch && RegExp(r'\bleather\b').hasMatch(words)) s -= 2;
    if (slot != kWatch && slot != kSocks && _pale.hasMatch(g.name.toLowerCase())) s -= 1;
    if (_rainGood.hasMatch(words)) s += 0.8;
  }
  if (slot == kTop && !day.wet && f >= 30 && colourOf(g) == 'black') s -= 0.8; // black in hot sun
  // yesterday's clothes rest, and so (less) do the day before's
  for (var i = 0; i < math.min(2, worn.length); i++) {
    if (worn[i][slot]?.id != g.id) continue;
    s -= switch (slot) { kTop => i == 0 ? 3 : 1.4, kBottom => i == 0 ? 1.1 : 0.4, kSocks => i == 0 ? 2 : 0.5, _ => i == 0 ? 0.3 : 0 };
  }
  return s;
}

/// How well two pieces sit together: how dressed-up each is, and their colour families (shop.dart reads it too).
double pairScore(RailGarment a, RailGarment b) {
  var s = -(formalOf(a) - formalOf(b)).abs() * 0.8;
  final ca = colourOf(a), cb = colourOf(b);
  if (ca == null || cb == null) return s;
  if (ca == cb) return s - 1.2;
  final loud = [ca, cb].where((c) => !_calm.contains(c)).length;
  if (loud == 2) return s - 1.2;
  if (loud == 1) s += 0.4;
  if ({ca, cb}.containsAll(const {'light', 'black'}) || {ca, cb}.containsAll(const {'light', 'blue'})) s += 0.4;
  return s;
}

/// The look for [day]. [fixed] pieces (slot → id) stay; [shuffle] 1, 2, 3… are other ideas, each with
/// another top. [worn] are the last days' looks, the latest first. [taste] leans it the owner's way.
/// Pieces in the wash or put away are left out, unless [fixed].
Look suggestLook(Closet closet,
    {DayWeather? day, required String seed, List<Look> worn = const [], int shuffle = 0, Map<String, String> fixed = const {}, Taste taste = Taste.none}) {
  final w = day ?? noWeather;
  List<RailGarment> of(String slot) {
    final all = closet[slot] ?? const <RailGarment>[];
    final keep = [
      for (final g in all)
        if (g.id == fixed[slot]) g
    ];
    return keep.isNotEmpty
        ? keep
        : [
            for (final g in all)
              if (offered(g)) g
          ];
  }

  RailGarment? best(List<RailGarment> from, double Function(RailGarment) score) {
    RailGarment? out;
    var top = double.negativeInfinity;
    for (final g in from) {
      final s = score(g);
      if (s > top) {
        top = s;
        out = g;
      }
    }
    return out;
  }

  final pool = {for (final slot in kSlots) slot: of(slot)};
  final own = {
    for (final MapEntry(:key, :value) in pool.entries)
      for (final g in value) g.id: _own(key, g, w, seed, worn, taste),
  };

  /// What suits the day in [slot]: within [margin] of its best piece, but never fewer than [least] pieces.
  List<RailGarment> suits(String slot, double margin, int least) {
    final all = pool[slot]!, scores = [for (final g in all) own[g.id]!]..sort((a, b) => b.compareTo(a));
    if (all.length <= least) return all;
    final cut = math.min(scores.first - margin, scores[least - 1]);
    return [
      for (final g in all)
        if (own[g.id]! >= cut) g,
    ];
  }

  final fit = {
    kTop: suits(kTop, 2, 3),
    kBottom: suits(kBottom, 1, 2),
    kWatch: suits(kWatch, 1.2, 2),
    kSocks: suits(kSocks, 0.5, 2),
    kShoes: suits(kShoes, 0.4, 2)
  };

  // Each idea leans away from the bottoms, socks, shoes and watches the ideas before it used.
  final used = <String, int>{};
  double again(RailGarment g) => math.min(used[g.id] ?? 0, 2) * 0.5;
  RailGarment? bottomFor(RailGarment? t) => best(fit[kBottom]!, (b) => own[b.id]! + (t == null ? 0 : pairScore(t, b)) - again(b));

  // the tops, the one with the best bottoms first
  final ranked = [
    for (final t in fit[kTop]!)
      if (bottomFor(t) case final b) (t, own[t.id]! + (b == null ? 0 : own[b.id]! + pairScore(t, b))),
  ]..sort((x, y) => y.$2.compareTo(x.$2));

  Look idea(int n) {
    final top = ranked.isEmpty ? null : ranked[n % ranked.length].$1, bottom = bottomFor(top);
    final look = <String, RailGarment>{if (top != null) kTop: top, if (bottom != null) kBottom: bottom};
    for (final slot in [kWatch, kSocks, kShoes]) {
      final g = best(fit[slot]!, (g) {
        var s = own[g.id]! - again(g);
        for (final o in [top, bottom].whereType<RailGarment>()) {
          // socks and watches are small: only how dressed-up they are has to agree
          s -= (formalOf(g) - formalOf(o)).abs() * (slot == kSocks ? 0.2 : 0.7);
        }
        return s;
      });
      if (g != null) look[slot] = g;
    }
    return look;
  }

  var look = idea(0);
  // ponytail: walks every idea before this one; they start over after 24 (or once per top)
  for (var n = 1; n <= shuffle % math.max(24, ranked.length); n++) {
    for (final g in look.values) {
      used[g.id] = (used[g.id] ?? 0) + 1;
    }
    look = idea(n);
  }
  return look;
}

/// The piece after [look]'s own in [slot], in the order it hangs in the closet, skipping what is in the
/// wash or put away (null: nothing to change to).
RailGarment? nextPiece(Closet closet, Look look, String slot) {
  final all = closet[slot] ?? const <RailGarment>[];
  final at = all.indexWhere((g) => g.id == look[slot]?.id);
  for (var i = 1; i < all.length; i++) {
    final g = all[(at + i) % all.length];
    if (offered(g) && g.id != look[slot]?.id) return g;
  }
  return null;
}

String _short(RailGarment g) => g.name.split('·').first.trim().toLowerCase();

// ---- what the Stylist notices ------------------------------------------------------------------

/// A piece the owner added, not one the closet came with.
bool isOwn(RailGarment g) => g.id.startsWith('mine-') || g.id.startsWith('own-');

String _count(int n, String one) => '$n ${n == 1 ? one : '${one}s'}';

const _familyWords = {
  'black': 'black',
  'grey': 'grey',
  'light': 'white or cream',
  'tan': 'brown or beige',
  'blue': 'blue',
  'sky': 'sky blue',
  'green': 'green',
  'purple': 'purple',
  'red': 'red',
  'yellow': 'yellow',
  'pink': 'pink or orange',
};

/// What the Stylist notices about the closet, at most four short lines, the most useful first.
List<String> wardrobeNotes(Closet closet, {Taste taste = Taste.none}) {
  final all = [for (final slot in kSlots) ...?closet[slot]];
  final out = <String>[];
  final own = all.where(isOwn).length;
  if (own < 3) out.add('Add ${_count(3 - own, 'more piece')} of your own and I’ll notice more about your wardrobe.');
  final wash = all.where((g) => g.status == 'washing').length, chair = all.where((g) => g.status == 'worn').length;
  if (wash > 0) out.add('${_count(wash, 'piece')} in the wash.');
  if (chair > 0) out.add('${_count(chair, 'piece')} on the chair: wear ${chair == 1 ? 'it' : 'them'} again or wash ${chair == 1 ? 'it' : 'them'}.');
  final tops = [
    for (final g in closet[kTop] ?? const <RailGarment>[])
      if (offered(g)) g
  ];
  final bottoms = [
    for (final g in closet[kBottom] ?? const <RailGarment>[])
      if (offered(g)) g
  ];
  if (tops.length >= 2 * bottoms.length + 2) {
    out.add('${tops.length} tops but ${_count(bottoms.length, 'bottom')}: one more pair makes ${tops.length} more looks.');
  }
  final shoes = [
    for (final g in closet[kShoes] ?? const <RailGarment>[])
      if (offered(g)) g
  ];
  if (shoes.isNotEmpty && shoes.every((g) => _rainBad.hasMatch(_all(g)) || RegExp(r'\bloafers?\b').hasMatch(_all(g)))) out.add('None of your shoes like rain.');
  if (tops.isNotEmpty && tops.every((g) => warmthOf(kTop, g) < 3.5)) out.add('Nothing warm for a cold day: a sweater or a hoodie would do.');
  final families = <String, int>{};
  for (final g in tops) {
    if (colourOf(g) case final c?) families[c] = (families[c] ?? 0) + 1;
  }
  for (final (name, _) in _colour) {
    if (tops.length >= 4 && (families[name] ?? 0) * 10 >= tops.length * 6) out.add('Most of your tops are ${_familyWords[name]}.');
  }
  for (final st in kStyles) {
    if (taste.liked.contains(st.id) && !all.any((g) => hasStyle(st, g, colourOf(g)))) out.add('You like ${st.name}, but nothing here has it yet.');
  }
  return out.take(4).toList();
}

/// Why this look, in a few short lines. [before] is the day it follows (for the Stylist's tomorrow).
List<String> whyLook(Look look, {DayWeather? day, DayWeather? before, List<Look> worn = const [], Taste taste = Taste.none}) {
  final out = <String>[];
  final top = look[kTop], bottom = look[kBottom], shoes = look[kShoes];
  if (day == null) {
    out.add('No forecast yet, so this is for a mild, dry day.');
  } else {
    final f = day.feels;
    out.add(f >= 32
        ? 'Hot: light and breathable.'
        : f >= 26
            ? 'Warm: nothing heavy.'
            : f >= 20
                ? 'Mild: one easy layer.'
                : f >= 13
                    ? 'Cool: a warmer layer.'
                    : 'Cold: a thick, warm layer.');
    if (before != null && (day.feels - before.feels).abs() >= 3) {
      out.add('${(day.feels - before.feels).abs().round()}° ${day.feels > before.feels ? 'warmer' : 'cooler'} than today.');
    }
    if (day.wet) {
      final bad = shoes != null && _rainBad.hasMatch(_all(shoes));
      final wet = '${day.sky == Sky.snow ? 'Snow' : 'Rain'} is likely (${day.rainChance}%)';
      out.add(shoes == null
          ? '$wet.'
          : bad
              ? '$wet, and your ${_short(shoes)} won’t like it.'
              : '$wet: your ${_short(shoes)} can take it.');
    }
    if (day.wind >= 38) out.add('Windy, up to ${day.wind.round()} km/h.');
  }
  if (top != null && bottom != null) {
    final a = colourOf(top), b = colourOf(bottom);
    if (a != null && b != null && a != b) {
      final loud = [if (!_calm.contains(a)) a, if (!_calm.contains(b)) b];
      out.add(loud.isEmpty ? 'Calm colours that sit well together.' : 'One colour, the rest calm.');
    }
  }
  if (!taste.isEmpty) {
    final loved = [
      for (final s in kSlots)
        if (look[s] case final g? when taste.loved.contains(g.id)) g
    ];
    final style = [
      for (final st in kStyles)
        if (taste.liked.contains(st.id) && [top, bottom].any((g) => g != null && hasStyle(st, g, colourOf(g)))) st.name,
    ];
    if (loved.isNotEmpty) {
      out.add('With your ${_short(loved.first)}, one you love.');
    } else if (style.isNotEmpty) {
      out.add('Leans ${style.first}, as you like.');
    }
  }
  final rested = worn.isEmpty ? null : worn.first[kTop];
  if (rested != null && top != null && rested.id != top.id) out.add('Your ${_short(rested)} gets a rest.');
  return out;
}
