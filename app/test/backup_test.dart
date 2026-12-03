// Export, import and the photos' memory. The site checks the same sample file (web/scripts/check-backup.mts).
import 'dart:convert';
import 'dart:io';

import 'package:closet_rail/backup.dart';
import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/closet_store.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/nav.dart';
import 'package:closet_rail/rail.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/weather.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sample = File('test/backup_sample.json').readAsStringSync();
  final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');
  late Directory tmp;
  setUp(() => storeDir = tmp = Directory.systemTemp.createTempSync('closet_test'));
  tearDown(() {
    storeDir = null;
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {} // a write still under way: the temp folder is cleaned later
  });

  test('an export is read, and everything unsafe or unknown is left out', () {
    final b = readBackup(sample);
    expect([for (final g in b.closet[kTop]!) g.id], ['polo-forest', 'own-1', 'own-2']);
    expect(b.closet.keys, [kTop, kShoes]);
    expect(b.closet[kTop]![2].image, startsWith('/garments/'), reason: 'a drawn top becomes the nearest of ours');
    final own = b.closet[kTop]![1], drawn = b.closet[kTop]![2];
    expect([own.link, own.status], ['https://thehouseofrare.com/products/paintt-mens-shirt-green', 'arriving']);
    expect([drawn.link, drawn.status], [null, null], reason: 'a link that is not https, and a status no build knows: available');
    expect(b.photos.length, 1);
    expect(b.day.looks.keys, ['2026-11-24']);
    expect([b.day.place!.name, b.day.place!.lat, b.day.place!.lon], ['Ahmedabad, Gujarat, India', 23.03, 72.59]);
    expect(b.day.fahrenheit, isTrue);
    expect(countBackup(b), '4 pieces, 1 photo, 1 chosen look, 1 want');
    final w = b.wants.single;
    expect([w.id, w.words, w.maxPrice, w.size, w.forWhom, w.stores.contains('hm')], ['w-1', 'linen shirt', 1500, 'M', 'men', true]);
    expect([w.lastChecked, w.count, w.shown, w.fresh], [null, 0, null, isEmpty], reason: 'asked for, not searched yet: its finds are in no export');
    for (final bad in [
      '',
      '{',
      '[]',
      'null',
      '{"app":"other"}',
      '{"app":"closet","version":1}',
      '{"app":"closet","version":2,"closet":{}}',
      '{"app":"closet","version":1,"closet":3}'
    ]) {
      expect(() => readBackup(bad), throwsFormatException, reason: bad);
    }
    final odd = readBackup('{"app":"closet","version":1,"closet":{"socks":[null,3,{}]},"day":{"looks":[1],"place":{"name":3}},"photos":7}');
    expect(odd.closet, {kSocks: <RailGarment>[]});
    expect(odd.day.place, isNull);
  });

  test('wants go out without their finds, join those there are once, and undo takes them out again', () async {
    final now = DateTime(2026, 12, 3), mine = Want(id: 'a', words: 'Linen  shirt', stores: {'hm'}, lastChecked: now, count: 3, shown: {'hm:1'});
    final out = jsonDecode(utf8.decode(await makeBackup(const {}, (fahrenheit: false, looks: const {}, place: null), wants: [mine]))) as Map;
    expect(out['wants'], [{'id': 'a', 'words': 'Linen  shirt', 'stores': ['hm'], 'count': 0}]);

    var saves = 0;
    final shop = ShopEngine(ShopData(wants: [mine]), save: (_) async => saves++);
    final came = await shop.addAll([Want(id: 'a', words: 'another'), Want(id: 'b', words: 'linen shirt', stores: {'hm'}), Want(id: 'c', words: 'boots')]);
    expect([came, for (final w in shop.data.wants) w.id, saves], [{'c'}, 'a', 'c', 1], reason: 'same id, or the same search: what is there stays');
    await shop.dropAll(came);
    expect(shop.data.wants.single, same(mine));

    final full = ShopEngine(ShopData(wants: [mine]), save: (_) async => throw const FileSystemException('full'));
    await expectLater(full.addAll([Want(id: 'c', words: 'boots')]), throwsA(isA<FileSystemException>()));
    expect(full.data.wants, hasLength(1), reason: 'never shown as kept when it isn’t');
  });

  test('out and in again is the same, photos and all', () async {
    final photo = await keepPhoto(png, '.png');
    final mine = RailGarment(id: 'own-7', name: 'Kurta · White', description: 'From a photo', details: const ['Cotton'], image: photo);
    final closet = {
      ...startingCloset(),
      kTop: [...startingCloset()[kTop]!, mine],
    };
    final DayState day = (
      fahrenheit: true,
      looks: {
        '2026-11-24': {kTop: 'own-7', kShoes: 'shoe-runner'}
      },
      place: Place('Pune', 18.52, 73.86),
    );
    final b = readBackup(utf8.decode(await makeBackup(closet, day)));
    expect(b.photos.single, startsWith('data:image/png;'));
    expect(b.day.looks, day.looks);
    expect(b.day.place!.name, 'Pune');

    tmp.deleteSync(recursive: true); // another phone
    storeDir = tmp = Directory.systemTemp.createTempSync('closet_test');
    final back = await bringIn(b);
    expect(back.keys, closet.keys);
    for (final id in closet.keys) {
      expect([for (final g in back[id]!) g.name], [for (final g in closet[id]!) g.name]);
    }
    final kurta = back[kTop]!.last;
    expect(File(kurta.image).readAsBytesSync(), png);
    expect([
      kurta.description,
      kurta.details
    ], [
      'From a photo',
      const ['Cotton']
    ]);
    final polo = back[kTop]!.firstWhere((g) => g.id == 'polo-forest'), was = closet[kTop]!.firstWhere((g) => g.id == 'polo-forest');
    expect([polo.image, polo.backImage, polo.sideImage], [was.image, was.backImage, was.sideImage]);
    expect((await savedPhotos()).length, 1);
  });

  test('a piece bought online goes out and comes in with its link, its status and its views, its store pictures in store/', () async {
    Uint8List picture(int n) => Uint8List.fromList([...png, n]);
    final front = await keepPhoto(picture(1), '.png', folder: 'cutouts'), back = await keepPhoto(picture(2), '.png', folder: 'cutouts');
    final side = await keepPhoto(picture(3), '.png', folder: 'cutouts'), first = await keepPhoto(picture(4), '.png', folder: 'store');
    final bought = RailGarment(
        id: 'mine-1',
        name: 'Green shirt',
        image: front,
        backImage: back,
        sideImage: side,
        original: first,
        cutout: true,
        status: 'arriving',
        link: 'https://thehouseofrare.com/products/paintt-mens-shirt-green');
    final plain = RailGarment(id: 'mine-2', name: 'Plain', image: first, backImage: first, link: 'https://www.myntra.com/32364224');
    final b = readBackup(utf8.decode(await makeBackup({
      kTop: [bought, plain]
    }, (fahrenheit: false, looks: {}, place: null))));
    expect(b.photos, isEmpty, reason: 'a store’s pictures are not the owner’s photos');

    tmp.deleteSync(recursive: true);
    storeDir = tmp = Directory.systemTemp.createTempSync('closet_test');
    final [g, p] = (await bringIn(b))[kTop]!;
    String folder(String? path) => File(path!).parent.path.split(RegExp(r'[/\\]')).last;
    expect([g.link, g.status, g.cutout], [bought.link, 'arriving', true]);
    expect([for (final i in [g.image, g.backImage, g.sideImage, g.original]) folder(i)], ['cutouts', 'cutouts', 'cutouts', 'store']);
    expect([for (final i in [g.image, g.backImage, g.sideImage, g.original]) File(i!).readAsBytesSync().last], [1, 2, 3, 4]);
    expect([folder(p.image), folder(p.backImage)], ['store', 'store']);
    expect(Directory('${tmp.path}/store').listSync(), hasLength(1), reason: 'the same picture once');
    expect(await savedPhotos(), isEmpty);

    // the pictures of a piece that is gone go at the next start, the others stay
    final left = File(await keepPhoto(picture(5), '.png', folder: 'store'))..setLastModifiedSync(DateTime(2026));
    File(p.image).setLastModifiedSync(DateTime(2026));
    final fresh = await keepPhoto(picture(6), '.png', folder: 'store');
    await sweepStore([g, p]);
    expect([left.existsSync(), File(p.image).existsSync(), File(fresh).existsSync()], [false, true, true]);

    // nor any while a closet that couldn't be read is kept aside: its pieces may come back
    File('${tmp.path}/unreadable-1-closet.json').writeAsStringSync('{');
    File(fresh).setLastModifiedSync(DateTime(2026));
    await sweepStore([g, p]);
    expect(File(fresh).existsSync(), isTrue);
  });

  test('a file from the site comes in with its photo kept on the phone', () async {
    final closet = await bringIn(readBackup(sample));
    expect(isOwnPhoto(closet[kTop]![1].image), isTrue);
    expect(File(closet[kTop]![1].image).existsSync(), isTrue);
    expect(closet[kTop]![0].image, startsWith('assets/garments/'));
    expect(File(closet[kShoes]!.single.image).existsSync(), isTrue, reason: closet[kShoes]!.single.image);
  });

  test('adding keeps what is there; on a clash, mine stays', () {
    final mine = startingCloset(), theirs = readBackup(sample);
    final merged = mergeClosets(mine, theirs.closet);
    expect(merged[kTop]!.length, mine[kTop]!.length + 2);
    expect(merged[kTop]!.firstWhere((g) => g.id == 'polo-forest').sideImage, isNotNull);
    expect(merged[kSocks], mine[kSocks]);
    final day = mergeDays((
      fahrenheit: false,
      looks: {
        '2026-11-24': {kShoes: 'shoe-loafer'}
      },
      place: null,
    ), theirs.day);
    expect(day.looks['2026-11-24'], {kShoes: 'shoe-loafer'});
    expect(day.place!.name, 'Ahmedabad, Gujarat, India');
    expect(day.fahrenheit, isFalse);
  });

  test('a piece whose kind was changed since the export comes in once; Undo keeps what was added after the import', () {
    RailGarment g(String id, [String name = '']) => RailGarment(id: id, name: name, image: '$id.webp');
    final before = {kTop: [g('a')], kShoes: [g('b')]}, theirs = {kTop: [g('b'), g('c')]};
    List<List<String>> ids(Closet c) => [for (final k in const [kTop, kShoes]) [for (final x in c[k] ?? const <RailGarment>[]) x.id]];
    final put = mergeClosets(before, theirs);
    expect(ids(put), [['a', 'c'], ['b']]);
    final since = {...put, kTop: [g('new'), ...put[kTop]!], kShoes: [g('b', 'renamed')]};
    final back = undoImport(since, before: before, put: put, replaced: false);
    expect(ids(back), [['new', 'a'], ['b']]);
    expect(back[kShoes]!.single.name, 'renamed');
    expect(ids(undoImport({kTop: [g('new'), g('b'), g('c')], kShoes: const []}, before: before, put: {...theirs, kShoes: const []}, replaced: true)), [['a', 'new'], ['b']]);
  });

  test('photos are remembered, the same one only once, and can be forgotten', () async {
    final a = await keepPhoto(png, '.png');
    expect(await keepPhoto(png, '.jpg'), endsWith(a.split('/').last), reason: 'the same photo under another name');
    final b = await keepPhoto(Uint8List.fromList([...png, 0]), '.png');
    File(a).setLastModifiedSync(DateTime(2026));
    expect(await savedPhotos(), [
      for (final p in [b, a]) endsWith(p.split(Platform.pathSeparator).last.split('/').last)
    ]);
    await forgetPhoto(b);
    expect((await savedPhotos()).length, 1);
  });

  test('restoring a day changes the place only when it is another one', () {
    final day = DayModel(stored: false, now: () => DateTime(2026, 11, 24, 9));
    day.looks['2026-11-24'] = {kTop: 'bone-tee'};
    final before = day.data;
    day.restore((fahrenheit: true, looks: const {}, place: null));
    expect([day.fahrenheit, day.looks, day.place], [true, const <String, Object>{}, null]);
    day.restore(before);
    expect([
      day.fahrenheit,
      day.looks
    ], [
      false,
      {
        '2026-11-24': {kTop: 'bone-tee'}
      }
    ]);
  });

  testWidgets('settings: units, export, import to mine, and undo', (tester) async {
    tester.view.physicalSize = const Size(360 * 3, 800 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    const file =
        '{"app":"closet","version":1,"closet":{"tees-shirts":[{"id":"own-9","name":"Imported tee","image":"/garments/1485bf44725b18fcdba71bfae54d67d648ab3bff4b24215a042c0cc4c895a2e6.webp"}]},'
        '"photos":[],"day":{"fahrenheit":false,"looks":{},"place":null}}';
    var open = Uint8List.fromList(utf8.encode('{"hello":1}'));
    String? savedName;
    Uint8List? saved;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('closet/files'), (c) async {
      if (c.method == 'open') return (File('${Directory.systemTemp.path}/ambara-import-test.json')..writeAsBytesSync(open)).path;
      savedName = (c.arguments as Map)['name'] as String;
      saved = (c.arguments as Map)['bytes'] as Uint8List;
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('closet/files'), null));

    // export and import work in a background isolate, off the fake clock: real time and frames in turns
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 150 && !done(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    final day = DayModel(stored: false, now: () => DateTime(2026, 11, 24, 9));
    await tester.pumpWidget(ClosetApp(day: day, section: 0));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('°F'));
    await tester.pumpAndSettle();
    expect(day.fahrenheit, isTrue);

    await tester.ensureVisible(find.text('Export data'));
    await tester.tap(find.text('Export data'));
    await until(() => find.textContaining('Exported').evaluate().isNotEmpty); // reads the photo folder, then packs
    expect(savedName, 'closet-2026-11-24.json');
    expect(readBackup(utf8.decode(saved!)).closet.keys, startingCloset().keys);
    expect(find.textContaining('Exported 28 pieces'), findsOneWidget);

    await tester.tap(find.text('Import data'));
    await until(() => find.text('That file is not a closet export.').evaluate().isNotEmpty);
    expect(find.text('That file is not a closet export.'), findsOneWidget);
    open = Uint8List.fromList(utf8.encode(file));
    await tester.tap(find.text('Import data'));
    await until(() => find.textContaining('The file has').evaluate().isNotEmpty);
    expect(find.text('The file has 1 piece, 0 photos, 0 chosen looks.'), findsOneWidget);
    await tester.ensureVisible(find.text('Add to mine'));
    await tester.tap(find.text('Add to mine'));
    await tester.pumpAndSettle();
    expect(find.text('Imported your data'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(day.fahrenheit, isTrue);

    // and from the wardrobe, where the new piece is gone again
    await tester.tap(find.bySemanticsLabel('Wardrobe'));
    await tester.pumpAndSettle();
    expect(find.byType(ClothingRail), findsOneWidget);
    expect(tester.widget<ClothingRail>(find.byType(ClothingRail)).items.length, startingCloset()[kTop]!.length);
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Your data'), findsOneWidget);
    await tester.ensureVisible(find.text('Import data'));
    await tester.tap(find.text('Import data'));
    await until(() => find.text('Replace mine').evaluate().isNotEmpty);
    await tester.ensureVisible(find.text('Replace mine'));
    await tester.tap(find.text('Replace mine'));
    await tester.pumpAndSettle();
    expect(tester.widget<ClothingRail>(find.byType(ClothingRail)).items.single.name, 'Imported tee');
    expect(find.bySemanticsLabel('Type: ${railCategories.first.label}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
