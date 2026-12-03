// Every section at many screen sizes in dp (logical pixels), text sizes and weathers: nothing may overflow,
// the bar must stay on the screen, and the same dp size must lay out the same at any pixel density.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:closet_rail/add_flow.dart';
import 'package:closet_rail/add_piece.dart';
import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/intro.dart';
import 'package:closet_rail/laundry.dart';
import 'package:closet_rail/link_flow.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/nav.dart';
import 'package:closet_rail/outfit.dart';
import 'package:closet_rail/piece_detail.dart';
import 'package:closet_rail/settings_sheet.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/shop_results.dart';
import 'package:closet_rail/shop_sheet.dart';
import 'package:closet_rail/style_quiz.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/stylist_page.dart';
import 'package:closet_rail/taste.dart';
import 'package:closet_rail/today.dart';
import 'package:closet_rail/weather.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'day_test.dart' show answer;

Future<DayModel> dayWith({int code = 61, bool isDay = true, int rain = 80, double hi = 27, double lo = 19}) async {
  final day = DayModel(
    now: () => DateTime(2026, 11, 24, 9),
    stored: false,
    client: MockClient(
        (r) async => http.Response(jsonEncode(answer(['2026-11-24', '2026-11-25', '2026-11-26'], code: code, rain: rain, hi: hi, lo: lo, isDay: isDay)), 200)),
  );
  await day.setPlace(Place('Ahmedabad, Gujarat, India', 23.02, 72.57));
  return day;
}

/// Roboto and the icons, as on a phone (tests draw every letter as a wide box otherwise).
Future<void> realFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT'] ?? 'E:/flutter'}/bin/cache/artifacts/material_fonts';
  for (final (family, files) in const [
    ('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf', 'Roboto-Black.ttf']),
    ('MaterialIcons', ['MaterialIcons-Regular.otf']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(File('$dir/$f').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }
}

/// Lifts the rail's first top as a finger does: one tap turns it to face you, the next opens its page.
Future<RailGarment> liftFirst(WidgetTester tester) async {
  final g = startingCloset()[kTop]!.first, piece = find.bySemanticsLabel(RegExp('^${RegExp.escape(g.name)}'));
  // the rail takes the touch itself and finds the piece, so a neighbour's picture over its middle is no miss
  await tester.tap(piece, warnIfMissed: false);
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(piece, warnIfMissed: false);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  expect(find.byType(PieceDetail), findsOneWidget);
  return g;
}

/// Phones from the smallest to tablets, upright and lying down, and a desktop window.
const sizes = [
  Size(320, 568),
  Size(360, 640),
  Size(360, 800),
  Size(393, 851),
  Size(412, 915),
  Size(480, 1040),
  Size(600, 960),
  Size(800, 1280),
  Size(640, 320),
  Size(851, 393),
  Size(1280, 800),
];

void main() {
  void screen(WidgetTester tester, Size dp, {double dpr = 3, double text = 1}) {
    tester.view.physicalSize = dp * dpr;
    tester.view.devicePixelRatio = dpr;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }

  for (final (section, name) in const [(0, 'Today'), (1, 'Wardrobe'), (2, 'Stylist')]) {
    testWidgets('$name fits every screen and text size', (tester) async {
      final day = (await tester.runAsync(dayWith))!;
      for (final dp in sizes) {
        for (final text in const [1.0, 1.3, 2.0]) {
          screen(tester, dp, text: text);
          await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: section));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$name at $dp, text x$text');
          expect(find.byType(SpinButton), findsNothing, reason: 'no 360° button but on a piece’s page (ADR-18): $name at $dp');
          final bar = tester.getRect(find.byType(SectionBar));
          expect(bar.left >= 16 && bar.right <= dp.width - 16 && bar.bottom <= dp.height && bar.height == kBarHeight, isTrue, reason: '$name at $dp: $bar');
          for (final (label, _) in kSections) {
            final r = tester.getRect(find.bySemanticsLabel(label).last);
            expect(r.width >= 48 && r.height >= 48, isTrue, reason: '$label is a full touch target at $dp: $r');
          }
        }
      }
    });
  }

  testWidgets('Today and Stylist have the way back at the top left, the title in the middle, at every size (ADR-30)', (tester) async {
    final day = (await tester.runAsync(dayWith))!;
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        screen(tester, dp, text: text);
        for (final (section, title) in const [(0, 'Today’s wear'), (2, 'Wear next')]) {
          final why = '$title at $dp, text x$text';
          await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: section));
          await tester.pumpAndSettle();
          final back = tester.getRect(find.bySemanticsLabel('Back')), more = tester.getRect(find.bySemanticsLabel('More'));
          expect(back.size, const Size(48, 48), reason: why);
          expect(back.top, more.top, reason: '$why: one line with ⋯');
          expect(back.left, closeTo(dp.width - more.right, 0.5), reason: '$why: as far from its edge as ⋯ is');
          expect(tester.getRect(find.text(title)).center.dx, closeTo(dp.width / 2, 0.5), reason: why);
          Finder glass(String label) => find.byWidgetPredicate((w) => w is GlassButton && w.label == label); // (scrolled away on the shortest)
          final another = tester.getRect(glass('Another idea'));
          expect(another.width >= 48 && another.height >= 48, isTrue, reason: '$why: $another');
          if (section == 0) {
            final share = tester.getRect(glass('Share today’s look'));
            expect(another.left >= share.right && another.right <= dp.width - 16 && another.bottom > share.top, isTrue, reason: '$why: beside Share, $another $share');
          }
          await tester.tap(find.bySemanticsLabel('Back'));
          await tester.pumpAndSettle();
          expect(find.bySemanticsLabel('Search the wardrobe'), findsOneWidget, reason: '$why: home');
          expect(find.bySemanticsLabel('Back'), findsNothing, reason: 'none at home');
        }
      }
    }
  });

  testWidgets('Wardrobe’s Wants fits every screen and text size (docs/shopping)', (tester) async {
    final day = (await tester.runAsync(dayWith))!;
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        screen(tester, dp, text: text);
        await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: 1));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel(RegExp('^Wants')));
        await tester.pumpAndSettle();
        expect(find.text('Nothing on your list'), findsOneWidget, reason: '$dp, text x$text');
        expect(tester.takeException(), isNull, reason: 'Wants at $dp, text x$text');
      }
    }
  });

  testWidgets('All with wants under the rail fits every screen and text size, and they end above the bar', (tester) async {
    final day = (await tester.runAsync(dayWith))!;
    final client = MockClient((_) async => http.Response('', 500));
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        screen(tester, dp, text: text);
        for (final wants in [
          <Want>[],
          [Want(id: 'a', words: 'White linen shirt for the office and weekends', maxPrice: 150000, size: 'XXL', lastChecked: DateTime.now(), count: 123), Want(id: 'b', words: 'rain boots', lastChecked: DateTime.now())],
        ]) {
          final why = '${wants.length} wants at $dp, text x$text';
          await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: 1, shop: ShopEngine(ShopData(wants: wants), client: client, save: (_) async {})));
          await tester.pumpAndSettle();
          final button = find.ancestor(of: find.text('Find something to buy'), matching: find.bySubtype<OutlinedButton>());
          await tester.dragFrom(Offset(dp.width / 2, tester.getRect(find.byType(SectionBar)).top - 24), const Offset(0, -3000)); // (the rail's middle is under the bar on a small phone)
          await tester.pumpAndSettle();
          expect(tester.getRect(button).bottom, lessThanOrEqualTo(tester.getRect(find.byType(SectionBar)).top), reason: why);
          expect(tester.getSize(button).height, greaterThanOrEqualTo(48), reason: why);
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    }
  });

  testWidgets('Today shows the whole look above the bar on every upright phone', (tester) async {
    final day = (await tester.runAsync(dayWith))!;
    for (final dp in sizes.where((s) => s.height > s.width && s.height >= 640)) {
      screen(tester, dp);
      await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: 0));
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(SectionBar)), figure = tester.getRect(find.byType(OutfitFigure));
      final share = tester.getRect(find.bySemanticsLabel('Share today’s look'));
      expect(share.bottom, lessThanOrEqualTo(bar.top), reason: '$dp');
      expect(figure.height, greaterThan(dp.height * 0.3), reason: '$dp: the look is the biggest thing on the screen');
    }
  });

  testWidgets('another idea moves nothing: the same places, in the same order, whatever is worn', (tester) async {
    final day = (await tester.runAsync(dayWith))!;
    for (final dp in const [Size(360, 640), Size(360, 800), Size(412, 915), Size(800, 1280), Size(1280, 800)]) {
      screen(tester, dp);
      for (final section in const [0, 2]) {
        await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: section));
        await tester.pumpAndSettle();
        final figures = <Rect>{}, places = <String>{}, shirts = <String>{};
        for (var i = 0; i < 12; i++) {
          figures.add(tester.getRect(find.byType(OutfitFigure)));
          // on Today the five are on the figure, on Stylist they are its lines too
          final at = [
            if (section == 0)
              for (final name in const ['top', 'bottoms', 'watch', 'socks', 'shoes']) tester.getTopLeft(find.bySemanticsLabel(RegExp('Change $name\$')))
            else
              for (final title in const ['Shirt', 'Bottoms', 'Watch', 'Socks', 'Shoes']) tester.getTopLeft(find.text(title)),
          ];
          for (var k = 1; section == 2 && k < at.length; k++) {
            expect(at[k].dy, greaterThan(at[k - 1].dy), reason: 'shirt, bottoms, watch, socks, shoes: from the top down ($dp)');
          }
          final worn = tester.widgetList<WornPhoto>(find.descendant(of: find.byType(OutfitFigure), matching: find.byType(WornPhoto)));
          expect(worn.length, 5, reason: 'shirt, bottoms, watch, socks and shoes are all on the figure');
          places.add(at.map((o) => '${o.dx.round()},${o.dy.round()}').join(' '));
          shirts.add(day.lookFor(section == 0 ? day.today : day.tomorrow, startingCloset())[kTop]!.id);
          await tester.tap(find.bySemanticsLabel('Another idea'));
          await tester.pumpAndSettle();
        }
        expect(shirts.length, greaterThan(3), reason: 'the ideas do change');
        expect(figures.length, 1, reason: 'section $section at $dp: $figures');
        // (a name on one line or two shifts a Stylist line's words by a few dp, never the line)
        if (section == 0) expect(places.length, 1, reason: '$dp: $places');
      }
    }
  });

  testWidgets('Stylist shows the look, the buttons and why on one screen, clear of the bar', (tester) async {
    await tester.runAsync(realFonts);
    final day = (await tester.runAsync(dayWith))!;
    for (final dp in const [Size(360, 780), Size(360, 800), Size(393, 851), Size(412, 915), Size(800, 1280), Size(1280, 800)]) {
      screen(tester, dp);
      await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: 2));
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(SectionBar));
      for (final text in ['Shirt', 'Bottoms', 'Watch', 'Socks', 'Shoes', 'Another idea', 'Wear tomorrow', 'Why this']) {
        expect(tester.getRect(find.text(text)).bottom, lessThan(bar.top), reason: '$text at $dp');
      }
      final box = find.ancestor(of: find.text('Why this'), matching: find.byType(LiquidGlass)).first;
      expect(tester.getRect(box).bottom, lessThan(bar.top), reason: 'why, at $dp');
    }
  });

  testWidgets('Wardrobe shows the rail and every word under it, clear of the bar', (tester) async {
    await tester.runAsync(realFonts);
    final day = (await tester.runAsync(dayWith))!;
    for (final dp in const [Size(360, 800), Size(393, 851), Size(412, 915)]) {
      screen(tester, dp);
      tester.view.padding = const FakeViewPadding(top: 36 * 3); // the phone's status bar
      await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Show Heavyweight tee · Bone'));
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(SectionBar));
      expect(tester.getRect(find.textContaining('tonal')).height, greaterThan(30), reason: '$dp: the two-line one');
      expect(tester.getRect(find.textContaining('Swipe along the rail')).bottom, lessThan(bar.top), reason: '$dp');
    }
  });

  testWidgets('a piece’s page has its 360° button under the piece, never over it (ADR-18)', (tester) async {
    for (final dp in const [Size(320, 568), Size(360, 640), Size(360, 800), Size(412, 915), Size(800, 1280), Size(1280, 800)]) {
      screen(tester, dp);
      await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: DayModel(stored: false)));
      await tester.pumpAndSettle();
      await liftFirst(tester);
      final button = tester.getRect(find.byType(SpinButton));
      final piece = tester.getRect(find.descendant(of: find.byType(PieceDetail), matching: find.byType(Hero)));
      expect(button.top, greaterThanOrEqualTo(piece.bottom), reason: '$dp');
      expect(button.left >= 0 && button.right <= dp.width && button.height >= 40, isTrue, reason: '$dp: $button');
      expect(tester.takeException(), isNull, reason: '$dp');
    }
  });

  testWidgets('the weather line keeps one height, so the city or the weather coming never moves the look', (tester) async {
    screen(tester, const Size(360, 800));
    final closet = startingCloset(), here = Place('Ahmedabad', 23.02, 72.57), wait = Completer<http.Response>();
    // a dry day with a small rain chance gives the longest line: "Mostly clear · 24° · 30° / 15° · 3% rain"
    final long = jsonEncode(answer(['2026-11-24', '2026-11-25', '2026-11-26'], code: 1, rain: 3, hi: 30, lo: 15));
    DayModel model(Future<http.Response> Function(http.Request r) reply) => DayModel(now: () => DateTime(2026, 11, 24, 9), stored: false, client: MockClient(reply));
    final loaded = model((_) async => http.Response(long, 200)), failed = model((_) async => http.Response('', 500));
    final moving = model((r) => r.url.queryParameters['latitude'] == '23.02' ? Future.value(http.Response(long, 200)) : wait.future);
    await tester.runAsync(() => Future.wait([loaded.setPlace(here), failed.setPlace(here), moving.setPlace(here)]));
    final waiting = model((_) => wait.future);
    waiting.setPlace(here).ignore();
    moving.setPlace(Place('Surat', 21.17, 72.83)).ignore(); // Ahmedabad's weather stays meanwhile
    final heights = <double>{};
    for (final (day, words) in [
      (waiting, 'Getting the weather…'), // first, well before their 12 s time-out
      (moving, 'Getting the weather…'),
      (DayModel(stored: false), 'Set your city for the weather'),
      (loaded, null),
      (failed, 'No weather right now. Try again'),
    ]) {
      for (final page in [
        TodayPage(day: day, closet: closet, onAdd: ([_]) {}, onSettings: () {}),
        StylistPage(day: day, closet: closet, onAdd: ([_]) {}, onSettings: () {}),
      ]) {
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: page)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$page, $words');
        if (words != null) expect(find.text(words), findsOneWidget, reason: '$page');
        heights.add(tester.getSize(find.byType(WeatherLine)).height);
      }
    }
    expect(heights.length, 1, reason: 'one height whatever the weather line says: $heights');
    await tester.pump(const Duration(seconds: 13)); // the two answers that never came time out
  });

  testWidgets('a closet without watches keeps the place and offers to fill it', (tester) async {
    screen(tester, const Size(360, 800));
    final day = (await tester.runAsync(dayWith))!, closet = {...startingCloset(), kWatch: <RailGarment>[]};
    var added = '';
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StylistPage(day: day, closet: closet, onAdd: ([c]) => added = c ?? '', onSettings: () {}))));
    await tester.pumpAndSettle();
    expect(find.text('None yet'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Add watch'));
    expect(added, kWatch);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TodayPage(day: day, closet: closet, onAdd: ([c]) => added = 'today $c', onSettings: () {}))));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Add watch'));
    expect(added, 'today $kWatch');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the same dp size lays out the same at any pixel density', (tester) async {
    final day = (await tester.runAsync(dayWith))!;
    final seen = <Rect>{};
    for (final dpr in const [1.0, 1.5, 2.0, 2.75, 3.5]) {
      screen(tester, const Size(360, 800), dpr: dpr);
      await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: 0));
      await tester.pumpAndSettle();
      final r = tester.getRect(find.byType(OutfitFigure));
      seen.add(Rect.fromLTRB(r.left.roundToDouble(), r.top.roundToDouble(), r.right.roundToDouble(), r.bottom.roundToDouble()));
    }
    expect(seen.length, 1, reason: '$seen');
  });

  testWidgets('every sky draws, by day and by night, with no weather too', (tester) async {
    screen(tester, const Size(360, 800));
    for (final code in const [0, 2, 45, 61, 73, 95]) {
      for (final isDay in const [true, false]) {
        final day = (await tester.runAsync(() => dayWith(code: code, isDay: isDay)))!;
        await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: 0));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$code $isDay');
      }
    }
    await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: DayModel(stored: false), section: 0));
    await tester.pumpAndSettle();
    expect(find.text('Set your city for the weather'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('choose today’s look, then change it again; plan tomorrow’s', (tester) async {
    screen(tester, const Size(360, 800));
    final day = (await tester.runAsync(dayWith))!;
    await tester.pumpWidget(ClosetApp(day: day, section: 0));
    await tester.pumpAndSettle();
    expect(find.textContaining('80%\u00A0rain'), findsOneWidget);
    await tester.tap(find.text('Wear this today'));
    await tester.pumpAndSettle();
    expect(find.text('You selected this for today.'), findsOneWidget);
    expect(find.text('Come back tomorrow for a new suggestion.'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change today’s look'));
    await tester.pumpAndSettle();
    expect(find.text('Wear this today'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Stylist'));
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow, Wednesday 25 Nov'), findsOneWidget);
    expect(find.textContaining('Rain is likely (80%)'), findsOneWidget);
    await tester.ensureVisible(find.text('Wear tomorrow'));
    await tester.tap(find.text('Wear tomorrow'));
    await tester.pumpAndSettle();
    expect(day.chosen(day.tomorrow), isTrue);
    expect(find.text('Planned for tomorrow. Change it'), findsOneWidget);

    await tester.binding.handlePopRoute(); // the system's Back: home, to Wardrobe
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^Type: ')), findsOneWidget);
  });

  testWidgets('a piece’s page and the tall sheets have the way back at the top left at every size (ADR-30)', (tester) async {
    await tester.runAsync(realFonts);
    final day = (await tester.runAsync(dayWith))!, shop = ShopEngine(ShopData(shopping: false), save: (_) async {});
    final actions = PieceActions(setStatus: (g, _) => g, edit: (g) async => g, style: (_) {});
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        screen(tester, dp, text: text);
        await tester.pumpWidget(ClosetApp(key: UniqueKey(), day: day, section: 1));
        await tester.pumpAndSettle();
        final home = tester.element(find.byType(SectionBar));
        for (final (name, open) in <(String, void Function())>[
          ('a piece', () => openPiece(home, items: startingCloset()[kTop]!, index: 0, onShow: (_) {}, onDelete: (_) {}, actions: actions)),
          ('Add a piece', () => addPiece(home, category: kTop)),
          ('a drawing', () => askForPiece(home, category: kTop)),
          ('editing a piece', () => reviewPiece(home, category: kTop, piece: startingCloset()[kTop]!.first)),
          ('Settings', () => openSettings(home, day: day, closet: startingCloset, onImport: (_, {required replace}) async {}, shop: shop)),
          ('search', () => openSearch(home, closet: startingCloset(), onOpen: (_) {})),
          ('Find something to buy', () => openFindSheet(home, engine: shop, closet: startingCloset(), openLink: (_) {})),
          ('a link that can’t be read', () => Navigator.of(home).push(MaterialPageRoute<void>(builder: (_) => LinkPage(engine: shop, link: Uri.parse('https://www.ajio.com/x/p/1'))))),
          ('a want’s results', () => openShopResults(home, engine: shop, closet: startingCloset(), want: Want(id: 'w', words: 'linen shirt'), openLink: (_) {})),
          ('your style', () => showStyleSheet(home, taste: Taste.none, closet: startingCloset(), onRetake: () {})),
          ('the quiz', () => runQuiz(home, closet: startingCloset())),
          ('the Stylist’s first page', () => showStylistIntro(home)),
          ('the first run', () => showIntro(home)),
        ]) {
          final why = '$name at $dp, text x$text';
          open();
          await tester.pumpAndSettle();
          expect(find.byType(BackButton), findsOneWidget, reason: '$why: one, not two');
          final back = tester.getRect(find.byType(BackButton));
          final own = find.byType(BackSheet).evaluate().isNotEmpty
              ? find.byType(BackSheet)
              : find.ancestor(of: find.byType(BackButton), matching: find.byWidgetPredicate((w) => w is ConstrainedBox && w.constraints.maxWidth == 640));
          final page = own.evaluate().isEmpty ? Offset.zero & dp : tester.getRect(own.first);
          expect(back.width >= 48 && back.height >= 48, isTrue, reason: '$why: $back');
          expect(back.left - page.left <= 14 && back.top >= page.top && back.bottom <= page.top + 72, isTrue, reason: '$why: $back in $page');
          if (name == 'a piece') {
            final top = find.ancestor(of: find.byType(BackButton), matching: find.byType(Row)).first;
            final row = [
              back,
              // (a BackButton is an IconButton that builds another)
              for (final e in find
                  .descendant(of: top, matching: find.byWidgetPredicate((w) => w is TextButton || w is IconButton && w is! BackButton && w.tooltip != 'Back'))
                  .evaluate())
                tester.getRect(find.byWidget(e.widget)),
            ]..sort((a, b) => a.left.compareTo(b.left));
            expect(row.length, 4, reason: '$why: back, Delete, Edit, Close');
            for (var i = 1; i < row.length; i++) {
              expect(row[i].left, greaterThanOrEqualTo(row[i - 1].right - 0.01), reason: '$why: $row');
            }
            expect(row.last.right, lessThanOrEqualTo(dp.width), reason: why);
          }
          expect(tester.takeException(), isNull, reason: why);
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          expect(find.byType(BackButton), findsNothing, reason: '$why: it closed');
        }
      }
    }
  });
}
