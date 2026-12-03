// What the owner likes, from the Stylist's quiz: who is dressed, Western or Indian, the looks they liked
// and skipped, their build and height, and the pieces they love. It only nudges the outfit rules
// (stylist.dart): the weather still decides. Kept on the phone (taste.json), never sent anywhere.
// The website has the same (web/components/closet/taste.ts), pinned by test/stylist_cases.json.
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'closet_store.dart';
import 'garment.dart';

class Taste {
  const Taste({this.who, this.wear, this.liked = const [], this.skipped = const [], this.shape, this.height, this.loved = const []});

  /// women | men | both
  final String? who;

  /// western | indian | both
  final String? wear;

  /// Style ids (see [kStyles]).
  final List<String> liked, skipped;

  /// lean | athletic | regular | broad
  final String? shape;

  /// shorter | average | tall
  final String? height;

  /// Piece ids.
  final List<String> loved;

  static const none = Taste();

  bool get isEmpty => liked.isEmpty && skipped.isEmpty && loved.isEmpty && shape == null && height == null;

  Taste copyWith({String? who, String? wear, List<String>? liked, List<String>? skipped, String? shape, String? height, List<String>? loved}) => Taste(
        who: who ?? this.who,
        wear: wear ?? this.wear,
        liked: liked ?? this.liked,
        skipped: skipped ?? this.skipped,
        shape: shape ?? this.shape,
        height: height ?? this.height,
        loved: loved ?? this.loved,
      );

  Map<String, Object?> toJson() => {
        if (who != null) 'who': who,
        if (wear != null) 'wear': wear,
        'liked': liked,
        'skipped': skipped,
        if (shape != null) 'shape': shape,
        if (height != null) 'height': height,
        'loved': loved,
      };

  /// Anything odd is left out.
  static Taste fromJson(Object? j) {
    if (j is! Map) return none;
    String? one(String key, Set<String> allowed) => allowed.contains(j[key]) ? j[key] as String : null;
    List<String> ids(String key) => [
          for (final v in j[key] is List ? (j[key] as List).take(200) : const [])
            if (v is String && v.isNotEmpty && v.length <= 80) v,
        ];
    return Taste(
      who: one('who', const {'women', 'men', 'both'}),
      wear: one('wear', const {'western', 'indian', 'both'}),
      liked: [
        for (final s in ids('liked'))
          if (styleById(s) != null) s
      ],
      skipped: [
        for (final s in ids('skipped'))
          if (styleById(s) != null) s
      ],
      shape: one('shape', const {'lean', 'athletic', 'regular', 'broad'}),
      height: one('height', const {'shorter', 'average', 'tall'}),
      loved: ids('loved'),
    );
  }
}

/// A look in the quiz's deck: its name, a line about it, which wardrobe it belongs to, the words and
/// colour families of a piece that has it, and four swatches and three kinds of piece for its card.
class Style {
  const Style(this.id, this.name, this.line, this.wear, this.words, this.colours, this.swatches, this.pieces, {this.plain = false});

  final String id, name, line;

  /// western | indian | any
  final String wear;
  final String? words;

  /// Colour families (stylist.dart's colourOf) that alone make a piece this style.
  final Set<String> colours;

  /// Only a solid piece counts by its colour.
  final bool plain;
  final List<int> swatches;
  final List<String> pieces;
}

const kStyles = [
  Style('minimal', 'Minimal', 'Clean lines, quiet colours', 'any', r'\b(plain|basic|minimal)\b', {'light', 'grey', 'black', 'tan'},
      [0xFFF4F1EA, 0xFFC9C4B8, 0xFF8A8A86, 0xFF1F1F1F], ['Plain tees', 'Chinos', 'White sneakers'],
      plain: true),
  Style('classic', 'Classic', 'Tailored and timeless', 'western', r'\b(oxford|blazer|trousers?|loafers?|dress|tailored)\b', {},
      [0xFF1C2850, 0xFFF7F7F5, 0xFF8C8C8C, 0xFF6E4B2D], ['Oxford shirts', 'Tailored trousers', 'Loafers']),
  Style('smart', 'Smart casual', 'Neat but relaxed', 'western', r'\b(polo|henley|chinos?|cardigan|knit)\b', {},
      [0xFFA0C3E6, 0xFFC8B48A, 0xFF1C2850, 0xFFF7F7F5], ['Polos', 'Chinos', 'Clean sneakers']),
  Style('street', 'Streetwear', 'Loose fits, sneakers', 'western', r'\b(hoodie|graphic|oversized|cargo|sneakers?|sweatshirt)\b', {},
      [0xFF2B2B2B, 0xFF6E6E32, 0xFFE6E6E6, 0xFFC0222E], ['Hoodies', 'Cargo pants', 'Chunky sneakers']),
  Style('sporty', 'Sporty', 'Comfort first', 'western', r'\b(running|runners?|joggers?|shorts|smartwatch|track|fleece|sport)\b', {},
      [0xFF1A1A1A, 0xFF9E9E9E, 0xFFD4FF3C, 0xFF2D5AB4], ['Track tops', 'Joggers', 'Runners']),
  Style('boho', 'Bohemian', 'Flowy and printed', 'western', r'\b(linen|printed|print|paisley|floral|suede|fringe)\b', {},
      [0xFFB5562F, 0xFFE3C9A0, 0xFF6E6E32, 0xFF7A4B8C], ['Linen shirts', 'Printed pieces', 'Suede boots']),
  Style('bold', 'Bold colour', 'Bright and loud', 'any', null, {'sky', 'green', 'purple', 'red', 'yellow', 'pink'},
      [0xFFF0D23C, 0xFF2D5AB4, 0xFFE6781E, 0xFFC0222E], ['Bright shirts', 'Colour blocks', 'Statement shoes']),
  Style('night', 'Night out', 'Sleek and dark', 'western', r'\b(silk|satin|velvet|chelsea)\b', {'black'}, [0xFF111111, 0xFF3F3F44, 0xFF5A2346, 0xFFB8B8B8],
      ['Black shirts', 'Dark denim', 'Chelsea boots']),
  Style('edgy', 'Edgy', 'Leather, black, boots', 'western', r'\b(leather jacket|biker|boots?|ripped|distressed|washed black)\b', {},
      [0xFF111111, 0xFF5A5A5A, 0xFF8A1C1C, 0xFFCFCFCF], ['Leather jacket', 'Black jeans', 'Boots']),
  Style('preppy', 'Preppy', 'Knits, collars, loafers', 'western', r'\b(polo|oxford|cardigan|loafers?|breton|cable|button-down)\b', {},
      [0xFF1C2850, 0xFFF7F7F5, 0xFF2E8B46, 0xFFC0222E], ['Polos', 'Cardigans', 'Loafers']),
  Style('ethnic', 'Everyday ethnic', 'Simple kurtas, cotton', 'indian', r'\b(kurtas?|kurti|pyjamas?|churidar|salwar|kolhapuris?)\b', {},
      [0xFFA0C3E6, 0xFFF7F7F5, 0xFFE8D9B5, 0xFF9CAF8C], ['Cotton kurtas', 'Pyjamas', 'Kolhapuris']),
  Style('ethnic-office', 'Ethnic office', 'Neat kurtas for work', 'indian', r'\b(kurtas?|kurti|nehru|bandi)\b', {},
      [0xFFEFE6D2, 0xFF8C8C8C, 0xFF1C2850, 0xFFB4A06E], ['Straight kurtas', 'Trousers', 'Loafers']),
  Style('indo-western', 'Indo-western', 'Fusion of both', 'indian', r'\b(nehru|bandi|indo|jodhpuri|mojaris?)\b', {},
      [0xFF1C2850, 0xFFEFE6D2, 0xFF6E4B2D, 0xFF8A8A86], ['Nehru jackets', 'Kurtas with jeans', 'Mojaris']),
  Style('festive', 'Festive', 'Embroidery, silk, colour', 'indian', r'\b(silk|embroider\w*|zari|brocade|juttis?|festive)\b', {},
      [0xFFC8A028, 0xFF6E1923, 0xFFF0E0B0, 0xFF0F7878], ['Embroidered kurtas', 'Silk', 'Juttis']),
  Style('wedding', 'Wedding guest', 'Silk sarees, bandhgalas', 'indian', r'\b(sherwani|bandhgala|sarees?|saris?|lehenga|achkan)\b', {},
      [0xFF5A2346, 0xFFC8A028, 0xFFEFE6D2, 0xFF6E1923], ['Bandhgalas', 'Sherwanis', 'Silk sarees']),
];

Style? styleById(String id) {
  for (final s in kStyles) {
    if (s.id == id) return s;
  }
  return null;
}

/// The quiz's deck for what they love to wear.
List<Style> deckFor(String? wear) => [
      for (final s in kStyles)
        if (s.wear == 'any' || wear == null || wear == 'both' || s.wear == wear) s,
    ];

/// Everything a piece's words say, its type, colour, pattern, fit and tags included. Kept per piece: a piece
/// never changes (an edit makes a new one), and the rules read these words many times a build.
String pieceWords(RailGarment g) => _words[g] ??=
    [g.name, g.description ?? '', ...g.details, g.type ?? '', g.colour ?? '', g.pattern ?? '', g.fit ?? '', ...g.tags].join(' ').toLowerCase();
final _words = Expando<String>();

final _styleWords = {
  for (final s in kStyles)
    if (s.words != null) s.id: RegExp(s.words!)
};

/// Whether [g] has the [s] look. [family] is its colour family (stylist.dart's colourOf).
bool hasStyle(Style s, RailGarment g, String? family) {
  final words = pieceWords(g);
  if (_styleWords[s.id]?.hasMatch(words) ?? false) return true;
  if (family == null || !s.colours.contains(family)) return false;
  return !s.plain || !RegExp(r'\b(striped|stripes?|checked|checks?|printed|print|graphic|breton|plaid)\b').hasMatch(words);
}

/// fitted | regular | relaxed | oversized, from the fit chosen or the words; null when they say nothing.
String? cutOf(RailGarment g) {
  final f = g.fit?.toLowerCase();
  if (f != null && f.isNotEmpty) return f == 'loose' ? 'relaxed' : f;
  final w = pieceWords(g);
  if (RegExp(r'\b(oversized|boxy)\b').hasMatch(w)) return 'oversized';
  if (RegExp(r'\b(slim|skinny|fitted|muscle)\b').hasMatch(w)) return 'fitted';
  if (RegExp(r'\b(relaxed|loose|wide|baggy)\b').hasMatch(w)) return 'relaxed';
  if (RegExp(r'\b(regular|straight)\b').hasMatch(w)) return 'regular';
  return null;
}

/// How a cut suits a build and a height, −0.3 … 0.3.
double cutScore(String? cut, String? shape, String? height) {
  if (cut == null) return 0;
  final byShape = switch ((shape, cut)) {
    ('lean', 'fitted') => 0.2,
    ('lean', 'oversized') => -0.1,
    ('athletic', 'fitted') => 0.15,
    ('athletic', 'relaxed') => -0.1,
    ('regular', 'regular') => 0.1,
    ('broad', 'regular' || 'relaxed') => 0.15,
    ('broad', 'fitted') => -0.2,
    _ => 0.0,
  };
  final byHeight = switch ((height, cut)) {
    ('shorter', 'oversized') => -0.2,
    ('shorter', 'fitted') => 0.1,
    ('tall', 'oversized' || 'relaxed') => 0.1,
    _ => 0.0,
  };
  return byShape + byHeight;
}

/// The taste's nudge for [g] (−0.5 … 1.5): a piece they love, the looks they liked and skipped, and a cut
/// that suits them (tops and bottoms only). [family] is its colour family.
double tasteScore(Taste t, RailGarment g, String? family, {required bool cut}) {
  if (t.isEmpty) return 0;
  var s = t.loved.contains(g.id) ? 0.6 : 0.0;
  var like = 0, skip = 0;
  for (final st in kStyles) {
    final liked = t.liked.contains(st.id);
    if (!liked && !t.skipped.contains(st.id) || !hasStyle(st, g, family)) continue;
    if (liked) {
      like++;
    } else {
      skip++;
    }
  }
  s += (like > 2 ? 2 : like) * 0.3 - (skip > 2 ? 2 : skip) * 0.15;
  if (cut) s += cutScore(cutOf(g), t.shape, t.height);
  return s;
}

/// "Minimal, Classic, Smart casual" and the line under it, for the style card.
(String, String) styleSummary(Taste t) {
  final names = [
    for (final s in kStyles)
      if (t.liked.contains(s.id)) s.name
  ];
  final title = names.isEmpty ? 'Still learning' : names.take(3).join(', ');
  final wear = switch (t.wear) { 'indian' => 'Indian looks', 'western' => 'Western looks', 'both' => 'Western and Indian looks', _ => 'Looks' };
  final who = switch (t.who) { 'women' => ' in women’s clothes', 'men' => ' in men’s clothes', 'both' => ' in women’s and men’s clothes', _ => '' };
  return (title, names.isEmpty ? 'Like a few looks and the Stylist leans your way.' : '$wear$who. Your outfits lean this way.');
}

/// The taste, and which of the first-run screens were seen: kept in taste.json.
class TasteModel extends ChangeNotifier {
  TasteModel({this.stored = true});

  /// False in tests: nothing is read from or written to disk.
  final bool stored;
  Taste taste = Taste.none;
  final seen = <String>{};

  /// True once the saved file was read (or there was none): first-run screens wait for it.
  bool loaded = false;

  Future<void> load() async {
    if (stored) {
      try {
        final text = await readSaved('taste.json');
        if (text != null) read(text);
      } catch (_) {} // no storage: start as new
    }
    loaded = true;
    notifyListeners();
  }

  void read(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      taste = Taste.fromJson(j['taste']);
      seen
        ..clear()
        ..addAll([
          for (final s in j['seen'] is List ? j['seen'] as List : const [])
            if (s is String) s
        ]);
    } catch (_) {}
  }

  String write() => jsonEncode({'taste': taste.toJson(), 'seen': seen.toList()});

  void set(Taste t) {
    taste = t;
    _changed();
  }

  void see(String screen) {
    if (seen.add(screen)) _changed();
  }

  void _changed() {
    notifyListeners();
    if (stored) writeSaved('taste.json', write()).catchError((Object _) {});
  }
}
