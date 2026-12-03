import 'dart:convert';
import 'dart:io';

import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/outfit.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/taste.dart';
import 'package:closet_rail/weather.dart';
import 'package:flutter_test/flutter_test.dart';

DayWeather w(Map<String, dynamic> j) => DayWeather(
      date: '',
      code: j['code'] as int,
      hi: (j['hi'] as num).toDouble(),
      lo: (j['lo'] as num).toDouble(),
      feelsHi: (j['hi'] as num).toDouble(),
      feelsLo: (j['lo'] as num).toDouble(),
      rainChance: j['rain'] as int,
      wind: (j['wind'] as num).toDouble(),
    );

void main() {
  final closet = startingCloset();
  RailGarment piece(String id) => closet.values.expand((l) => l).firstWhere((g) => g.id == id);

  test('warmth, colour and dressiness are read from the words', () {
    expect(warmthOf(kTop, piece('bone-tee')), 1);
    expect(warmthOf(kTop, piece('polo-forest')), 1, reason: '"Piqué knit" in the details must not make a polo a jumper');
    expect(warmthOf(kTop, piece('oxford-sky')), 2.1, reason: '"button-down" is not a down coat');
    expect(warmthOf(kTop, piece('hoodie-heather')), 3.5);
    expect(warmthOf(kBottom, piece('shorts-olive')), 1);
    expect(colourOf(piece('jeans-light')), 'blue');
    expect(colourOf(piece('oversized-ochre')), 'yellow');
    expect(formalOf(piece('oxford-sky')), greaterThan(formalOf(piece('bone-tee'))));
    const unknown = RailGarment(id: 'x', name: 'The blue one', image: '/photos/1.jpg');
    expect(warmthOf(kTop, unknown), 2);
  });

  // The website runs the same file (web/scripts/check-stylist.mts), so the two can't drift apart.
  test('looks match the shared cases (UPDATE_CASES=1 rewrites them)', () {
    final file = File('test/stylist_cases.json');
    final cases = (jsonDecode(file.readAsStringSync()) as List).cast<Map<String, dynamic>>();
    final update = Platform.environment['UPDATE_CASES'] == '1';
    for (final c in cases) {
      final day = c['weather'] == null ? null : w(c['weather'] as Map<String, dynamic>);
      final status = (c['status'] as Map? ?? const {}).cast<String, String>(), taste = Taste.fromJson(c['taste']);
      final closet = {
        for (final e in startingCloset().entries) e.key: [for (final g in e.value) status[g.id] == null ? g : g.copyWith(status: status[g.id])],
      };
      final worn = [
        for (final m in (c['worn'] as List? ?? const []).cast<Map<String, dynamic>>()) {for (final e in m.entries) e.key: piece(e.value as String)},
      ];
      final look = suggestLook(
        closet,
        day: day,
        seed: c['seed'] as String,
        worn: worn,
        shuffle: c['shuffle'] as int? ?? 0,
        fixed: (c['fixed'] as Map? ?? const {}).cast<String, String>(),
        taste: taste,
      );
      final ids = {
        for (final s in kSlots)
          if (look[s] != null) s: look[s]!.id
      };
      final why = whyLook(look, day: day, worn: worn, taste: taste);
      if (update) {
        c['look'] = ids;
        c['why'] = why;
      } else {
        expect(ids, c['look'], reason: c['name'] as String);
        expect(why, c['why'], reason: c['name'] as String);
      }
    }
    if (update) file.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(cases)}\n');
  });

  test('the weather decides: shorts in the heat, no suede in the rain, warm tops in the cold', () {
    for (var d = 1; d <= 28; d++) {
      final seed = '2026-06-${d.toString().padLeft(2, '0')}';
      final hot = suggestLook(closet, day: w({'code': 0, 'hi': 40, 'lo': 29, 'rain': 0, 'wind': 9}), seed: seed);
      expect(hot[kBottom]!.id, 'shorts-olive', reason: seed);
      expect(warmthOf(kTop, hot[kTop]!), lessThanOrEqualTo(1), reason: seed);
      expect(colourOf(hot[kTop]!), isNot('black'), reason: 'no black in hot sun, $seed');
      final wet = suggestLook(closet, day: w({'code': 63, 'hi': 29, 'lo': 24, 'rain': 90, 'wind': 20}), seed: seed);
      expect(const ['shoe-chelsea', 'shoe-loafer'], isNot(contains(wet[kShoes]!.id)), reason: seed);
      expect(const ['watch-dress', 'watch-field'], isNot(contains(wet[kWatch]!.id)), reason: seed);
      final cold = suggestLook(closet, day: w({'code': 3, 'hi': 8, 'lo': 2, 'rain': 0, 'wind': 10}), seed: seed);
      expect(warmthOf(kTop, cold[kTop]!), greaterThanOrEqualTo(3.5), reason: seed);
      expect(cold[kBottom]!.id, isNot('shorts-olive'), reason: seed);
    }
  });

  test('every other idea has another top, and an empty closet is no crash', () {
    final day = w({'code': 2, 'hi': 25, 'lo': 16, 'rain': 0, 'wind': 8});
    final tops = [for (var i = 0; i < 5; i++) suggestLook(closet, day: day, seed: 's', shuffle: i)[kTop]!.id];
    expect(tops.toSet().length, 5, reason: '$tops');
    expect(suggestLook({}, day: day, seed: 's'), isEmpty);
    expect(suggestLook({kTop: const [], kBottom: closet[kBottom]!}, day: day, seed: 's').keys, [kBottom]);
    expect(suggestLook({kTop: closet[kTop]!}, day: day, seed: 's').keys, [kTop]);
    expect(
        nextPiece({
          kTop: [closet[kTop]!.first]
        }, {}, kTop),
        isNull);
    expect(whyLook(const {}, day: day), isNotEmpty);
  });

  test('every idea has the same five places, and the ideas really differ', () {
    expect(kSlots, [kTop, kBottom, kWatch, kSocks, kShoes]);
    for (final (hi, lo, rain, code) in const [(26, 17, 0, 2), (38, 27, 0, 0), (29, 24, 90, 63), (9, 2, 0, 3)]) {
      final day = w({'code': code, 'hi': hi, 'lo': lo, 'rain': rain, 'wind': 8});
      final seen = {for (final s in kSlots) s: <String>{}};
      for (var i = 0; i < 24; i++) {
        final look = suggestLook(closet, day: day, seed: 's', shuffle: i);
        expect(look.keys.toSet(), kSlots.toSet(), reason: 'idea $i at $hi°');
        for (final s in kSlots) {
          seen[s]!.add(look[s]!.id);
        }
        if (rain > 50) expect(look[kShoes]!.id, isNot('shoe-chelsea'), reason: 'no suede in the rain, idea $i');
        if (hi > 35) {
          expect(warmthOf(kTop, look[kTop]!), lessThan(3), reason: 'no jumper in the heat, idea $i');
          expect([
            look[kBottom]!.id,
            look[kSocks]!.id,
            look[kShoes]!.id
          ], isNot(anyOf(contains(startsWith('jeans')), contains('socks-oat'), contains('shoe-chelsea'))), reason: 'idea $i');
        }
        if (hi < 12) {
          expect(warmthOf(kTop, look[kTop]!), greaterThan(2), reason: 'no tee in the cold, idea $i');
          expect(look[kBottom]!.id, isNot('shorts-olive'), reason: 'idea $i');
        }
      }
      for (final s in kSlots) {
        expect(seen[s]!.length, greaterThan(1), reason: '$s never changes at $hi°');
      }
    }
    // the same ideas come round again, so a long run costs no more than a short one
    final day = w({'code': 2, 'hi': 26, 'lo': 17, 'rain': 0, 'wind': 8});
    expect(suggestLook(closet, day: day, seed: 's', shuffle: 24), suggestLook(closet, day: day, seed: 's'));
  });

  test('every built-in piece has its hanger-free picture', () {
    for (final g in closet.values.expand((l) => l)) {
      expect(File(wornImage(g.image)).existsSync(), isTrue, reason: '${g.id}: ${wornImage(g.image)}');
      expect(File(bodyImage(g.image)).existsSync(), isTrue, reason: 'on the figure: ${bodyImage(g.image)}');
    }
    expect(wornImage('/data/photos/1.jpg'), '/data/photos/1.jpg');
  });

  // What the Stylist notices, pinned the same way (web/scripts/check-stylist.mts reads it too).
  test('notes match the shared cases (UPDATE_CASES=1 rewrites them)', () {
    final file = File('test/notes_cases.json');
    final cases = (jsonDecode(file.readAsStringSync()) as List).cast<Map<String, dynamic>>();
    final update = Platform.environment['UPDATE_CASES'] == '1';
    for (final c in cases) {
      final status = (c['status'] as Map? ?? const {}).cast<String, String>(), gone = {...?(c['remove'] as List?)?.cast<String>()};
      final closet = {
        for (final e in startingCloset().entries)
          e.key: [
            for (final g in e.value)
              if (!gone.contains(g.id)) status[g.id] == null ? g : g.copyWith(status: status[g.id]),
            for (final a in (c['add'] as List? ?? const []).cast<Map<String, dynamic>>())
              if (a['slot'] == e.key)
                RailGarment(
                  id: a['id'] as String,
                  name: a['name'] as String,
                  image: '/photos/${a['id']}.jpg',
                  type: a['type'] as String?,
                  colour: a['colour'] as String?,
                  tags: (a['tags'] as List? ?? const []).cast<String>(),
                ),
          ],
      };
      final notes = wardrobeNotes(closet, taste: Taste.fromJson(c['taste']));
      if (update) {
        c['notes'] = notes;
      } else {
        expect(notes, c['notes'], reason: c['name'] as String);
      }
    }
    if (update) file.writeAsStringSync('${const JsonEncoder.withIndent(' ').convert(cases)}\n');
  });

  test('pieces in the wash are never offered, a chosen one stays, and next skips them', () {
    final closet = startingCloset();
    final washed = {
      ...closet,
      kTop: [for (final g in closet[kTop]!) g.id == 'oxford-sky' ? g : g.copyWith(status: 'washing')],
    };
    for (var i = 0; i < 6; i++) {
      expect(suggestLook(washed, seed: 's', shuffle: i)[kTop]!.id, 'oxford-sky', reason: 'the only clean top, idea $i');
    }
    final fixed = suggestLook(washed, seed: 's', fixed: {kTop: 'bone-tee'});
    expect(fixed[kTop]!.id, 'bone-tee', reason: 'chosen before it went in the wash');
    expect(nextPiece(washed, fixed, kTop)!.id, 'oxford-sky');
    expect(nextPiece(washed, {kTop: closet[kTop]!.firstWhere((g) => g.id == 'oxford-sky')}, kTop), isNull);
  });

  test('taste leans the look, never past the weather', () {
    final closet = startingCloset();
    const mild = DayWeather(date: '', code: 2, hi: 18, lo: 11, feelsHi: 18, feelsLo: 11);
    const street = Taste(liked: ['street', 'sporty'], loved: ['hoodie-heather']);
    var leaning = 0, plain = 0;
    for (var d = 1; d <= 28; d++) {
      final seed = '2026-03-${d.toString().padLeft(2, '0')}';
      if (suggestLook(closet, day: mild, seed: seed, taste: street)[kTop]!.id == 'hoodie-heather') leaning++;
      if (suggestLook(closet, day: mild, seed: seed)[kTop]!.id == 'hoodie-heather') plain++;
      final hot = suggestLook(closet, day: const DayWeather(date: '', code: 0, hi: 40, lo: 30, feelsHi: 40, feelsLo: 30), seed: seed, taste: street);
      expect(hot[kTop]!.id, isNot('hoodie-heather'), reason: 'a loved hoodie still stays home at 40°, $seed');
    }
    expect(leaning, greaterThan(plain), reason: 'a loved hoodie comes up more often on a cool day ($leaning vs $plain of 28)');
    expect(cutScore('fitted', 'broad', null), lessThan(0));
    expect(cutScore('oversized', null, 'shorter'), lessThan(0));
    expect(deckFor('western').length, 10);
    expect(deckFor('indian').length, 7);
    expect(deckFor('both').length, 15);
    expect(
        Taste.fromJson({
          'liked': ['minimal', 'nope', 3],
          'who': 'cats'
        }).liked,
        ['minimal']);
  });
}
