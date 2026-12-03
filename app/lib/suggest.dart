// "Which of these should I buy?": the message for ChatGPT, and its answer read by code only. The twin of
// backend/src/suggest.rs, pinned by test/suggest_cases.json. Names and words: no pictures, ids or place. A pick counts only
// with a code handed out in this very message, so it can't name a product Ambara didn't find or a piece the owner doesn't
// have; prices and links on the screen are Ambara's own.
import 'garment.dart';
import 'stylist.dart';
import 'weather.dart';

const _mostFinds = 20, _mostPieces = 150, _mostPicks = 3;

/// A store result; rupees.
typedef Find = ({String name, String? brand, String store, int price, String? colour});
typedef Owned = ({String id, String slot, String name, String? colour, String? pattern});

class Brief {
  const Brief({required this.want, this.maxPrice, this.size, this.day, required this.finds, required this.closet});
  final String want;
  final int? maxPrice;

  /// [day]: the day's weather in words ("34° / 26°, rain 10%").
  final String? size, day;
  final List<Find> finds;

  /// Only what can be worn ([wearable]): nothing else gets a code.
  final List<Owned> closet;
}

typedef Pick = ({int find, List<String> wear, String why});

/// [none]: its reason to buy none of them; [ignored]: codes it made up. No picks and no [none]: not an answer.
typedef Suggestion = ({List<Pick> picks, String? none, List<String> ignored});

const _places = [('tees-shirts', 'T', 'Tops'), ('bottom-wear', 'B', 'Bottoms'), ('watches', 'W', 'Watches'), ('socks', 'S', 'Socks'), ('shoes', 'F', 'Shoes')];

/// The pieces that can be worn on [day]: not in the wash, away or on their way, and for its weather when it is known.
List<Owned> wearable(Closet closet, DayWeather? day) => [
      for (final (slot, _, _) in _places)
        for (final g in closet[slot] ?? const <RailGarment>[])
          if (offered(g) && (day == null || weatherMiss(slot, g, day) == null))
            (id: g.id, slot: slot, name: g.name, colour: g.colour, pattern: g.pattern)
    ].take(_mostPieces).toList();

/// "34° / 26°, rain 10%"; °C, as the rules read it.
String dayWords(DayWeather d) => '${d.hi.round()}° / ${d.lo.round()}°, rain ${d.rainChance}%';

Iterable<(String, String, Owned)> _codes(List<Owned> closet) sync* {
  for (final (slot, letter, label) in _places) {
    var i = 0;
    for (final p in closet) {
      if (p.slot == slot) yield ('$letter${++i}', label, p);
    }
  }
}

/// A letter nobody sees (the two joiners of Indian scripts stay).
bool _unseen(int c) => c == 0x200b || c == 0x200e || c == 0x200f || c >= 0x202a && c <= 0x202e || c >= 0x2060 && c <= 0x206f || c >= 0xe0000 && c <= 0xe007f;

/// One line of plain text, at most [most] letters: a store's product name can't add lines of its own to the message, nor
/// letters nobody sees.
String _clean(String s, int most) {
  final one = s.replaceAll('\uFEFF', '').split(RegExp(r'[\s\x85]+')).where((w) => w.isNotEmpty).join(' ');
  return String.fromCharCodes(one.runes.where((c) => c >= 0x20 && (c < 0x7f || c > 0x9f) && !_unseen(c)).take(most));
}

String _line(List<String?> parts) => parts.nonNulls.map((p) => _clean(p, 120)).where((p) => p.isNotEmpty).join(' · ');

/// The exact words that would be sent; null when there is nothing to choose from.
String? draft(Brief b) {
  if (b.want.trim().isEmpty || b.finds.isEmpty || b.finds.length > _mostFinds || b.closet.length > _mostPieces) return null;
  final t = StringBuffer("I'm shopping with my wardrobe app. I want: ${_clean(b.want, 200)}.");
  if (b.maxPrice case final p?) t.write(' At most ₹$p.');
  if (_clean(b.size ?? '', 20) case final s when s.isNotEmpty) t.write(' My size: $s.');
  if (_clean(b.day ?? '', 120) case final d when d.isNotEmpty) t.write('\nThe weather: $d.');
  t.write('\n\nWhat the stores have (code · name · brand · colour · price · store):');
  for (final (i, f) in b.finds.indexed) {
    t.write('\nP${i + 1} · ${_line([f.name, f.brand, f.colour, '₹${f.price}', f.store])}');
  }
  t.write('\n\nMy clothes (code · name · colour · pattern):');
  var last = '';
  for (final (code, label, p) in _codes(b.closet)) {
    if (label != last) t.write('\n$label');
    last = label;
    t.write('\n$code · ${_line([p.name, p.colour, p.pattern])}');
  }
  if (last.isEmpty) t.write('\n(none yet)');
  t.write('\n\nWhich of these should I buy? Pick at most 3, best first. Prefer what goes with the most of my clothes and what I don\'t already own.\n'
      'Rules for your answer:\n'
      '- Use only the codes above.\n'
      '- Don\'t comment on my body, skin, face or weight.\n'
      '- Answer only with lines in this form, one for each pick:\n'
      'PICK [a P code] WEAR [codes of my clothes] BECAUSE [one short sentence]\n'
      '- If none is worth buying, answer only:\n'
      'NONE BECAUSE [one short sentence]');
  return '$t';
}

/// A letter and a number, as the codes are.
final _isCode = RegExp(r'^[A-Z][0-9]{1,3}$');

/// ASCII upper case: every letter stays where it was, so a place in one is a place in the other.
String _upper(String s) => s.replaceAllMapped(RegExp('[a-z]+'), (m) => m[0]!.toUpperCase());

/// The answer's PICK lines, read leniently (stars, numbers, thoughts) but by code only.
Suggestion readAnswer(String answer, Brief b) {
  final owned = {for (final (code, _, p) in _codes(b.closet)) code: p.id};
  final picks = <Pick>[], ignored = <String>[];
  String? none;
  for (final raw in answer.split('</think>').last.split('\n')) {
    final l = raw.replaceAll(RegExp('[*`_#]'), ''), up = _upper(l), at = up.indexOf('BECAUSE');
    final why = at < 0 ? '' : _clean(l.substring(at + 7).replaceFirst(RegExp('^[:, ]+'), ''), 240);
    final words = up.substring(0, at < 0 ? up.length : at).split(RegExp('[^A-Z0-9]+')).where((w) => w.isNotEmpty).toList();
    final from = words.indexOf('PICK');
    if (from < 0) {
      // a weak model may only repeat the form: that is no answer
      if (words.firstOrNull == 'NONE' && at >= 0 && !why.startsWith('[')) none = why;
      continue;
    }
    int? find;
    final wear = <String>[];
    for (final w in words.skip(from + 1).where(_isCode.hasMatch)) {
      final n = w[0] == 'P' ? int.parse(w.substring(1)) : 0;
      if (n >= 1 && n <= b.finds.length) {
        find ??= n - 1;
      } else if (owned[w] case final id?) {
        if (!wear.contains(id)) wear.add(id);
      } else if (!ignored.contains(w)) {
        ignored.add(w);
      }
    }
    if (find != null && picks.length < _mostPicks && picks.every((p) => p.find != find)) picks.add((find: find, wear: wear, why: why));
  }
  return (picks: picks, none: picks.isEmpty ? none : null, ignored: ignored);
}
