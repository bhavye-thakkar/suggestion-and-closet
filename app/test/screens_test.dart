import 'dart:io';
import 'dart:ui' as ui;

import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/garment.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/outfit.dart';
import 'package:closet_rail/weather.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'layout_test.dart' show dayWith, liftFirst, realFonts;

// Renders the screens to PNGs (set PROBE_OUT) so the drawing can be looked at.
void main() {
  final out = Platform.environment['PROBE_OUT'];

  testWidgets('every section draws (PROBE_OUT=path saves PNGs)', (tester) async {
    final key = GlobalKey();
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true); // no autoplay: lets it settle
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    if (out != null) await tester.runAsync(realFonts);
    // every picture ready before any screen is drawn
    Future<void> images() => tester.runAsync(() async {
          final at = key.currentContext!;
          for (final g in startingCloset().values.expand((l) => l)) {
            for (final url in [g.image, wornImage(g.image), bodyImage(g.image), if (g.sideImage != null) g.sideImage!]) {
              if (at.mounted) await precacheImage(imageOf(url), at, onError: (_, __) {});
            }
          }
        });
    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      if (out == null) return;
      await tester.runAsync(() async {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1.5);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    Future<void> open(DayModel day, {int section = 0, Size dp = const Size(360, 800)}) async {
      tester.view.physicalSize = dp * 2;
      tester.view.devicePixelRatio = 2;
      tester.view.padding = const FakeViewPadding(top: 56, bottom: 32);
      tester.view.viewPadding = const FakeViewPadding(top: 56, bottom: 32);
      await tester.pumpWidget(RepaintBoundary(key: key, child: ClosetApp(key: UniqueKey(), day: day, section: section)));
      await images();
      await tester.pumpAndSettle();
    }

    final rain = (await tester.runAsync(dayWith))!;
    await open(rain);
    await shot('today-rain');
    await tester.tap(find.text('Wear this today'));
    await shot('today-chosen');
    await open(rain, section: 2);
    await shot('stylist');
    await open(rain, section: 1);
    await shot('wardrobe');
    // a piece all round: its body is built on an isolate, so wait for it outside the fake clock
    await liftFirst(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 4)));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.bySemanticsLabel('See it all round, 360°')); // 45° a press, without animations
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    }
    await shot('piece-360');
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Wardrobe'));
    await shot('wardrobe-menu');
    await tester.tap(find.widgetWithText(MenuItemButton, 'Shoes'));
    await shot('wardrobe-shoes');
    await open((await tester.runAsync(() => dayWith(code: 0, rain: 0, hi: 36, lo: 24)))!);
    await shot('today-hot');
    await open((await tester.runAsync(() => dayWith(code: 0, rain: 0, hi: 15, lo: 6, isDay: false)))!);
    await shot('today-night');
    await tester.tap(find.bySemanticsLabel('More'));
    await shot('today-menu');
    await open((await tester.runAsync(() => dayWith(code: 2, rain: 5)))!, dp: const Size(320, 568));
    await shot('today-small');
    await open((await tester.runAsync(() => dayWith(code: 2, rain: 5)))!, dp: const Size(800, 1280));
    await shot('today-tablet');
    await open(DayModel(stored: false, now: () => DateTime(2026, 11, 24, 9)));
    await shot('today-no-place');

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await open(rain, section: 1);
    await shot('wardrobe-dark');
    await tester.tap(find.bySemanticsLabel('Settings'));
    await shot('settings-dark');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;

    if (out == null) return;
    await tester.runAsync(() async {
      final closet = startingCloset();
      final png = await lookPicture(
        key.currentContext!,
        look: rain.lookFor(rain.today, closet),
        day: rain.today,
        sky: Sky.rain,
        isDay: true,
        caption: 'Tuesday · Rain, 27°',
      );
      File('$out-share.png').writeAsBytesSync(png);
    });
  });
}
