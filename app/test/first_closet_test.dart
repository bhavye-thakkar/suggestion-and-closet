// A new install starts empty and fills up; one that was there before keeps its clothes.
import 'dart:io';

import 'package:closet_rail/catalog.dart' show startingCloset;
import 'package:closet_rail/closet_store.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/taste.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  setUp(() => storeDir = tmp = Directory.systemTemp.createTempSync('ambara-first'));
  tearDown(() {
    storeDir = null;
    tmp.deleteSync(recursive: true);
  });
  int count(Map<String, List<RailGarment>>? c) => c!.values.expand((l) => l).length;

  test('a new install starts empty, every type there, and stays so', () async {
    await writeSaved('res_timestamp-1-1', ''); // what a debug build's engine leaves there
    final first = await firstCloset();
    expect(first!.keys, startingCloset().keys);
    expect(count(first), 0);
    await writeSaved('taste.json', '{}'); // the first-run pages were seen
    expect(count(await firstCloset()), 0);
  });

  test('an install that never changed a piece keeps the built-in clothes', () async {
    await writeSaved('taste.json', '{}');
    expect(await firstCloset(), isNull, reason: 'null: ClosetApp opens on startingCloset()');
    expect(await readSaved('closet.json'), isNull);
  });

  test('a saved closet is itself, and one that can’t be read is not taken for a new one', () async {
    await saveCloset(startingCloset());
    expect(count(await firstCloset()), count(startingCloset()));
    await writeSaved('closet.json', 'broken');
    await expectLater(firstCloset(), throwsFormatException);
    expect(await firstCloset(), isNull);
  });

  testWidgets('every section opens on an empty closet', (tester) async {
    final none = {for (final c in startingCloset().keys) c: <RailGarment>[]};
    for (final section in [0, 1, 2]) {
      await tester.pumpWidget(ClosetApp(key: ValueKey(section), day: DayModel(stored: false), taste: TasteModel(stored: false), saved: none, section: section, shop: ShopEngine(ShopData(), save: (_) async {})));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'section $section');
    }
    await tester.pumpWidget(const SizedBox());
  });
}
