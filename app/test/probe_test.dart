// Pictures of the screens added from the Rail video, to look at: PROBE_OUT=path (and PROBE_PHOTO=a photo
// to cut out) flutter test test/probe_test.dart. Does nothing without PROBE_OUT.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:closet_rail/add_flow.dart';
import 'package:closet_rail/closet_store.dart' show storeDir;
import 'package:closet_rail/cutout.dart';
import 'package:closet_rail/cutout_io.dart';
import 'package:closet_rail/piece_detail.dart';
import 'package:closet_rail/rail.dart';
import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/intro.dart';
import 'package:closet_rail/link_flow.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/outfit.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/shop_results.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/taste.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'layout_test.dart' show liftFirst, realFonts;
import 'link_flow_test.dart' show shopNet;
import 'link_test.dart' show rare;
import 'shop_screens_test.dart' show shopWith;
import 'shop_test.dart' show now, read;

void main() {
  final out = Platform.environment['PROBE_OUT'], photo = Platform.environment['PROBE_PHOTO'];

  testWidgets('the new screens draw', (tester) async {
    if (out == null) return;
    final key = GlobalKey();
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.devicePixelRatio = 2;
    tester.view.padding = const FakeViewPadding(top: 56, bottom: 32);
    tester.view.viewPadding = const FakeViewPadding(top: 56, bottom: 32);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.runAsync(realFonts);

    Future<void> images() => tester.runAsync(() async {
          final at = key.currentContext!;
          for (final g in startingCloset().values.expand((l) => l)) {
            for (final url in [g.image, wornImage(g.image), bodyImage(g.image)]) {
              if (at.mounted) await precacheImage(imageOf(url), at, onError: (_, __) {});
            }
          }
        });
    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await images();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1.5);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out-new-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    Future<void> show(Widget w) => tester.pumpWidget(RepaintBoundary(key: key, child: w));

    // the first run
    await show(const MaterialApp(home: IntroPages()));
    await shot('intro-1');
    for (final n in [2, 3, 4, 5]) {
      await tester.tap(find.text('Next'));
      await shot('intro-$n');
    }
    // the photo tips
    await show(const MaterialApp(home: Scaffold(body: SafeArea(child: AddSheet()))));
    await shot('add-sheet');

    // a real photo, cut out
    if (photo != null) {
      await show(MaterialApp(home: PieceReview(category: kTop, photo: photo)));
      await tester.pump();
      // the photo is read and cut out off the fake clock: give it real time and fake time in turns
      for (var i = 0; i < 40 && find.text('Save to wardrobe').evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
        await tester.pump(const Duration(milliseconds: 250));
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await shot('review');
      // the saved cut-out, hanging as the built-in tops hang: beside one, on the rail, and on its page
      final cut = await tester.runAsync(() async {
        final small = await decodePhoto(photo, side: kMaskSide);
        final pix = await pixelsOf(small);
        final look = await firstLook(pix), full = await decodePhoto(photo, side: 1400);
        final file = File('$out-cut.png')..writeAsBytesSync(await cutoutPng(full, look.mask, pix.w, pix.h));
        return file.path;
      });
      final piece = RailGarment(id: 'mine-1', name: 'Navy shirt', image: cut!, cutout: true, type: 'Shirt', colour: 'Navy', pattern: 'Solid');
      // the file is read on the real clock: give it real time and frames in turns
      Future<void> withCut() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await show(MaterialApp(
        home: Scaffold(
          body: Row(children: [
            for (final g in [railItems[0], piece]) Expanded(child: Center(child: AspectRatio(aspectRatio: kAspect, child: TurnedPiece(piece: g, deg: 0)))),
          ]),
        ),
      ));
      await withCut();
      await shot('hanging');
      await show(MaterialApp(
          home: Scaffold(body: Center(child: ClothingRail(items: [railItems[0], piece, railItems[2]], onMove: (_, __) {}, onDelete: (_) {}, show: piece.id)))));
      await withCut();
      await tester.pump(const Duration(seconds: 2));
      await shot('rail-cut');
      await show(MaterialApp(home: PieceDetail(items: [piece], index: 0, reduced: true, onShow: (_) {}, onDelete: (_) {})));
      await withCut();
      await tester.pump(const Duration(seconds: 1));
      await shot('detail-cut');
    }

    // the chair and the wash, and a piece's page
    final day = DayModel(stored: false), taste = TasteModel(stored: false);
    await show(ClosetApp(day: day, taste: taste));
    await shot('wardrobe');
    await tester.tap(find.bySemanticsLabel(RegExp('^Washing')));
    await shot('washing-empty');
    await tester.tap(find.bySemanticsLabel(RegExp('^Worn')));
    await shot('worn-empty');
    await tester.tap(find.bySemanticsLabel('All'));
    await tester.pumpAndSettle();
    await liftFirst(tester);
    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -500));
    await shot('piece');
    await tester.tap(find.text('Worn').last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.bySemanticsLabel('Worn: 1'));
    await shot('worn');

    // the Stylist's quiz
    await show(ClosetApp(key: UniqueKey(), day: DayModel(stored: false), taste: TasteModel(stored: false), section: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your style'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teach me your style'));
    await shot('quiz-who');
    await tester.tap(find.bySemanticsLabel('Men'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Both'));
    await tester.pumpAndSettle();
    await tester.drag(find.bySemanticsLabel(RegExp('^Minimal: ')), const Offset(80, 0));
    await tester.pump();
    await shot('quiz-deck');
    await tester.tap(find.bySemanticsLabel('Like this look'));
    await tester.tap(find.bySemanticsLabel('Like this look'));
    await tester.tap(find.bySemanticsLabel('Like this look'));
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.bySemanticsLabel('Skip this look'));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 300));
    await shot('quiz-build');
    await tester.tap(find.bySemanticsLabel('Athletic: Wide shoulders'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Average'));
    await shot('quiz-pieces');
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your style'));
    await shot('style-sheet');
  });

  testWidgets('a piece from a link, the wants under the rail and their results draw', (tester) async {
    if (out == null) return;
    storeDir = Directory.systemTemp.createTempSync('ambara-probe');
    addTearDown(() => storeDir = null);
    final key = GlobalKey(), polo = startingCloset()[kTop]!.firstWhere((g) => g.id == 'polo-forest');
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(360, 800) * 2;
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 56, bottom: 32);
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.runAsync(realFonts);

    // a store's photos: the app's own polo, front, back and side, on a pale wall
    await tester.pumpWidget(const SizedBox());
    final at = tester.element(find.byType(SizedBox));
    final shots = (await tester.runAsync(() async => [
          for (final url in [wornImage(polo.image), polo.backImage!, polo.sideImage!, polo.image])
            await loadedImage(imageOf(url).resolve(createLocalImageConfiguration(at))).then((image) async {
              final rec = ui.PictureRecorder(), c = Canvas(rec);
              c.drawColor(const Color(0xFFE9E4DA), BlendMode.src);
              paintImage(canvas: c, rect: const Rect.fromLTWH(84, 80, 600, 860), image: image!, fit: BoxFit.contain);
              return (await (await rec.endRecording().toImage(768, 1024)).toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
            }),
        ]))!;

    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (c) async => c.method == 'Clipboard.getData' ? {'text': rare} : null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    Future<void> until(Finder there) async {
      for (var i = 0; i < 200 && there.evaluate().isEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(there, findsWidgets);
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(f);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    // (a picture that began to load on the fake clock ends there too: waiting for it here would never end)
    Future<void> images() => tester.runAsync(() => Future.wait([
          for (final e in find.byType(Image).evaluate())
            if ((e.widget as Image).image case final image when image is! NetworkImage)
              precacheImage(image, e, onError: (_, __) {}).timeout(const Duration(milliseconds: 150), onTimeout: () {}),
        ]));
    for (final dark in [false, true]) {
      tester.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
      Future<void> shot(String name) async {
        await tester.pump(const Duration(milliseconds: 500));
        for (var i = 0; i < 10; i++) {
          await images();
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
          File('$out-link-$name${dark ? '-dark' : ''}.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
      }

      /// As it is, and at text x2 (its end: [down]).
      Future<void> both(String name, {bool down = false}) async {
        await shot(name);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        await tester.pump(const Duration(milliseconds: 300));
        if (down) await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -2000), warnIfMissed: false);
        await shot('$name-large');
        tester.platformDispatcher.textScaleFactorTestValue = 1;
        await tester.pump(const Duration(milliseconds: 300));
      }

      Future<ShopData> open({List<Want>? wants, double text = 1}) async {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        final data = ShopData(wants: wants);
        await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: ClosetApp(
                key: UniqueKey(),
                day: DayModel(stored: false),
                taste: TasteModel(stored: false),
                shop: ShopEngine(data, client: shopNet(shots, []), clock: () => now, save: (_) async {}))));
        await tester.pumpAndSettle();
        return data;
      }

      List<Want> wants() => [
            Want(
                id: 'a',
                words: 'linen shirt',
                maxPrice: 3000,
                size: 'M',
                stores: {kRareRabbit},
                lastChecked: now.subtract(const Duration(hours: 2)),
                count: 23,
                shown: {'x:1'},
                fresh: {'$kRareRabbit:lots-mens-shirt-white', '$kRareRabbit:mink-mens-shirt-dark-grey'}),
            Want(id: 'b', words: 'rain boots', lastChecked: now.subtract(const Duration(days: 1)), count: 8),
          ];

      for (final (text, size) in const [(1.0, ''), (2.0, '-large')]) {
        for (final (some, list) in [('', wants()), ('-none', <Want>[])]) {
          await open(wants: list, text: text);
          await shot('all$some$size');
          await tester.dragFrom(const Offset(180, 600), const Offset(0, -900));
          await shot('all$some$size-down');
          await tester.tap(find.bySemanticsLabel(RegExp('^Wants')), warnIfMissed: false);
          await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 900));
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsLabel(RegExp('^Wants')));
          await shot('wants$some$size');
        }
        await tester.tap(find.bySemanticsLabel(RegExp('^Worn')));
        await shot('worn$size');
        await tester.tap(find.bySemanticsLabel(RegExp('^Washing')));
        await shot('washing$size');
      }

      // Paste a link
      await open();
      await tap(find.bySemanticsLabel('Add a piece'));
      await tap(find.text('Add a piece'));
      await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -600));
      await both('add', down: true);
      await tester.tap(find.text('Paste a link'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await until(find.text('Which photo is which?'));
      await tap(find.bySemanticsLabel('Photo 2: Skip'));
      await tap(find.bySemanticsLabel('Photo 3: Skip'));
      await both('strip');
      await tap(find.text('Use these'));
      await until(find.text('Which size?'));
      await both('size');
      await tap(find.text('M-40'));
      await until(find.text('Its side is cut out too, for the 360°.'));
      await shot('review');
      await tester.drag(find.byType(ListView), const Offset(0, -700));
      await shot('review-down');
      await tester.drag(find.byType(ListView), const Offset(0, -3000));
      await tester.pump();
      await tap(find.text('Save to wardrobe'));
      await until(find.byType(ClothingRail));
      await tester.pumpAndSettle();
      await shot('hung');

      await tester.pump(const Duration(seconds: 5));
      for (var i = 0; i < 2 && find.byType(PieceDetail).evaluate().isEmpty; i++) {
        await tester.tapAt(const Offset(180, 390)); // the piece in front
        await tester.pump(const Duration(seconds: 1));
      }
      await shot('piece');
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
      await tester.pumpAndSettle();
      for (final (i, side) in const [(0, 'side'), (1, 'back')]) {
        for (var k = 0; k < 2; k++) {
          await tester.tap(find.bySemanticsLabel('See it all round, 360°')); // 45° a press, without animations
          await tester.pump();
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        }
        await shot('piece-$i-$side');
      }
      await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -600));
      await both('piece-down', down: true);

      // the want's results, in its size and without one
      for (final (name, list) in [('results', wants()), ('results-any', [Want(id: 'any', words: 'linen shirt', stores: {kRareRabbit, 'myntra'})])]) {
        for (final (text, size) in const [(1.0, ''), (2.0, '-large')]) {
          final data = await open(wants: list, text: text);
          await tester.dragFrom(const Offset(180, 600), const Offset(0, -900));
          await tester.pumpAndSettle();
          await tap(find.textContaining('linen shirt').first);
          await tester.pumpAndSettle();
          await shot('$name$size');
          await tester.drag(find.byType(ListView).last, const Offset(0, -430));
          await shot('$name$size-down');
          // back from the shop of a find (ADR-51)
          data.went = (want: list.first.id, find: const Product(store: 'nike', id: 'n', name: 'Men Linen Blend Casual Shirt', url: 'https://www.myntra.com/1', price: 2495), size: 'M', at: now);
          tester.binding
            ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
            ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
          await tester.pump();
          await shot('$name$size-asked');
          await tap(find.text('Not yet'));
          await tester.drag(find.byType(ListView).last, const Offset(0, -9000));
          await shot('$name$size-end');
        }
      }

      // the + menu, then the form it opens
      for (final (text, size) in const [(1.0, ''), (2.0, '-large')]) {
        await open(wants: wants(), text: text);
        await tester.tap(find.bySemanticsLabel('Add a piece'));
        await tester.pumpAndSettle();
        await shot('plus$size');
        await tester.tap(find.widgetWithText(OutlinedButton, 'Find something to buy').last);
        await tester.pumpAndSettle();
        await shot('form$size');
        await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -9000));
        await shot('form$size-end');
      }
      tester.platformDispatcher.textScaleFactorTestValue = 1;
      // not read, and the field
      for (final (name, page) in <(String, Widget)>[
        for (final size in ['M', null])
          ('results-cart${size ?? ''}',
              Scaffold(
                  body: SafeArea(
                      child: ShopResults(
                          key: ValueKey(size),
                          engine: shopWith(say: {kRareRabbit: (200, read('shop_fixtures/rarerabbit_cart.json'))}),
                          closet: startingCloset(),
                          want: Want(id: 'c', words: 'linen shirt', size: size, stores: {kRareRabbit, 'myntra'}),
                          openLink: (_) {})))),
        ('not-read', LinkPage(engine: shopFor(shots), link: Uri.parse('https://www.ajio.com/x/p/1'))),
        ('field', const Scaffold(body: SafeArea(child: Padding(padding: EdgeInsets.all(20), child: LinkField(first: 'https://shop.example.com/a'))))),
      ]) {
        await tester.pumpWidget(RepaintBoundary(
            key: key,
            child: MaterialApp(
                debugShowCheckedModeBanner: false, theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.grey, brightness: dark ? Brightness.dark : Brightness.light, dynamicSchemeVariant: DynamicSchemeVariant.monochrome)), home: page)));
        await tester.pumpAndSettle();
        await shot(name);
      }
    }
  });
}

ShopEngine shopFor(List<Uint8List> shots) => ShopEngine(ShopData(), client: shopNet(shots, []), clock: () => now, save: (_) async {});
