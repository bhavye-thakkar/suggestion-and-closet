// The shopping screens at every size and text size layout_test.dart uses: nothing overflows, and everything that
// can be tapped is at least 48 x 48 dp.
import 'package:closet_rail/add_flow.dart';
import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/link_flow.dart';
import 'package:closet_rail/shop.dart';
import 'package:closet_rail/shop_results.dart';
import 'package:closet_rail/shop_settings.dart';
import 'package:closet_rail/shop_sheet.dart';
import 'package:closet_rail/wants_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'layout_test.dart' show sizes;
import 'shop_screens_test.dart' show linen, shopWith, withZara;
import 'shop_test.dart' show now;

/// Every button, chip, row (a switch's row is its target) and field on the screen is a full touch target.
void bigEnough(WidgetTester tester, String why) {
  final tappable = find.byWidgetPredicate((w) => w is ButtonStyleButton || w is RawChip || w is ListTile || w is IconButton || w is TextField);
  expect(tappable, findsWidgets, reason: why);
  for (final e in tappable.evaluate()) {
    final s = (e.renderObject! as RenderBox).size;
    expect(s.width >= 48 && s.height >= 48, isTrue, reason: '$why: ${e.widget.runtimeType} is $s');
  }
}

void main() {
  final closet = startingCloset();
  final wants = [
    Want(
        id: 'a',
        words: 'White linen shirt for the office and weekends',
        maxPrice: 150000,
        size: 'XXL',
        lastChecked: now,
        count: 123,
        shown: {'hm:1'},
        fresh: {for (var i = 0; i < 12; i++) 'hm:n$i'}),
    Want(id: 'b', words: 'rain boots'),
  ];
  final screens = <String, Widget Function()>{
    'the want form': () => FindSheet(engine: shopWith(), closet: closet, openLink: (_) {}, forWhom: 'women'),
    'results': () => ShopResults(engine: shopWith(data: withZara())..bought = (_, __, {owned = false}) {}, closet: closet, want: linen, openLink: (_) {}),
    'results, nothing found': () => ShopResults(engine: shopWith(), closet: closet, want: Want(id: 'n', words: 'umbrella', maxPrice: 10), openLink: (_) {}),
    'Wants': () => SingleChildScrollView(child: WantsView(engine: shopWith(data: ShopData(wants: [...wants])), closet: closet, openLink: (_) {}, onFind: () {})),
    'results, any size': () => ShopResults(engine: shopWith(data: withZara())..bought = (_, __, {owned = false}) {}, closet: closet, want: Want(id: 'any', words: 'linen shirt'), openLink: (_) {}),
    'the link field': () => const SingleChildScrollView(child: LinkField(first: 'https://www.example.com/a-very-long-address/that/goes/on')),
    'which size': () => const SingleChildScrollView(child: SizeQuestion(sizes: ['XS-36', 'S-38', 'M-40', 'L-42', 'XL-44', 'XXL-46', '3XL-48'], inStock: ['M-40'])),
    'which size, typed': () => const SingleChildScrollView(child: SizeQuestion(sizes: [])),
    'Add a piece with a link': () => const AddSheet(link: true),
    'a store not read': () => LinkPage(engine: shopWith(), link: Uri.parse('https://www.nykaafashion.com/some-shirt/p/123')),
    'Wants, empty': () => SingleChildScrollView(child: WantsView(engine: shopWith(), closet: closet, openLink: (_) {}, onFind: () {})),
    'Settings → Shopping': () => SingleChildScrollView(padding: const EdgeInsets.all(20), child: ShopSettingsSection(engine: shopWith())),
    'the + sheet': () => Builder(
          builder: (context) => Center(child: TextButton(onPressed: () => openPlus(context, onAdd: () {}, onFind: () {}), child: const Text('+'))),
        ),
  };

  for (final MapEntry(key: name, value: screen) in screens.entries) {
    testWidgets('$name fits every screen and text size', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      for (final dp in sizes) {
        for (final text in const [1.0, 1.3, 2.0]) {
          tester.view.physicalSize = dp * 3;
          tester.view.devicePixelRatio = 3;
          tester.platformDispatcher.textScaleFactorTestValue = text;
          await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: Scaffold(body: SafeArea(child: screen()))));
          await tester.pumpAndSettle();
          if (name == 'the + sheet') {
            await tester.tap(find.text('+'));
            await tester.pumpAndSettle();
          }
          final why = '$name at $dp, text x$text';
          expect(tester.takeException(), isNull, reason: why);
          bigEnough(tester, why);
        }
      }
    });
  }

  testWidgets('the want form scrolls above the keyboard on the smallest phone at the largest text', (tester) async {
    tester.view.physicalSize = const Size(320, 568) * 3;
    tester.view.devicePixelRatio = 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(home: Builder(
      builder: (context) => Scaffold(
        body: Center(child: TextButton(onPressed: () => openFindSheet(context, engine: shopWith(), closet: closet, openLink: (_) {}), child: const Text('go'))),
      ),
    )));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Search'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Search')).bottom, lessThan(568 - 260), reason: 'Search can be reached above the keyboard');
    expect(tester.takeException(), isNull);
  });
}
