// Marks for Claude (marks.dart, docs/marks.md): not in a normal build; no touch reaches the app while a tool is on;
// what is picked; what is saved; Close asks first; the switch. Tests turn it on with debugMarks.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/closet_store.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/main.dart';
import 'package:closet_rail/marks.dart';
import 'package:closet_rail/nav.dart';
import 'package:closet_rail/stylist.dart' show kTop;
import 'package:closet_rail/taste.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'features_test.dart' show phone;
import 'layout_test.dart' show realFonts, sizes;
import 'shop_layout_test.dart' show bigEnough;

/// The toolbar in this test's app, its files in a throwaway folder.
Directory marksOn(WidgetTester tester) {
  final dir = Directory.systemTemp.createTempSync('marks');
  debugMarks = marks.on = true;
  marksDir = Directory('${dir.path}/marks');
  storeDir = dir;
  tester.binding.addObserver(marks); // as main() does, before the app
  addTearDown(() {
    tester.binding.removeObserver(marks);
    debugMarks = false;
    marks.on = true;
    marksDir = storeDir = null;
    dir.deleteSync(recursive: true);
  });
  return dir;
}

Widget ambara({int section = 1}) => ClosetApp(key: UniqueKey(), day: DayModel(stored: false), taste: TasteModel(stored: false), section: section);

Future<void> tool(WidgetTester tester, String name) async {
  await tester.tap(find.byTooltip(name));
  await tester.pumpAndSettle();
}

/// Saving draws a picture and writes files: outside the fake clock.
Future<void> save(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Save for Claude'));
  for (var i = 0; i < 50 && find.text('Saved for Claude').evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
  expect(find.text('Saved for Claude'), findsOneWidget);
}

/// Lets file work through: each step of it waits for the real clock, then for the test's.
Future<void> disk(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump();
  }
}

void main() {
  testWidgets('a build without MARKS has no toolbar and no switch', (tester) async {
    phone(tester);
    expect(kMarks, isFalse);
    await tester.pumpWidget(ambara());
    await tester.pumpAndSettle();
    expect(find.byType(MarksLayer), findsNothing);
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Marks for Claude', skipOffstage: false), findsNothing);
  });

  testWidgets('while a tool is on no touch reaches the app, and an open menu stays open', (tester) async {
    phone(tester);
    marksOn(tester);
    final handle = tester.ensureSemantics();
    var taps = 0, drags = 0;
    final menu = MenuController();
    await tester.pumpWidget(MaterialApp(
      builder: (_, app) => MarksLayer(child: app!),
      home: Scaffold(
        body: Column(children: [
          TextButton(onPressed: () => taps++, child: const Text('Count')),
          GestureDetector(onPanUpdate: (_) => drags++, child: const SizedBox(width: 300, height: 100, child: Text('Drag'))),
          MenuAnchor(controller: menu, menuChildren: const [MenuItemButton(child: Text('An item'))], child: const Text('Menu')),
        ]),
      ),
    ));
    await tester.tap(find.text('Count'));
    expect(taps, 1, reason: 'no tool: the app works under the toolbar');
    menu.open();
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel('Count'), findsOne);

    await tester.tap(find.byTooltip('Pen'));
    await tester.pump(); // the one frame before the still is there
    await tester.tapAt(tester.getCenter(find.text('Count')));
    await tester.pumpAndSettle();
    expect(menu.isOpen, isTrue);
    expect(find.semantics.byLabel('Count'), findsNothing, reason: 'nor does TalkBack reach it');
    for (final t in ['Pen', 'Box', 'Text', 'Pick a thing']) {
      if (t != 'Pen') await tool(tester, t);
      await tester.dragFrom(tester.getCenter(find.text('Drag')), const Offset(60, 20));
      await tester.pumpAndSettle();
      if (find.text('Done').evaluate().isNotEmpty) await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.text('Count')));
      await tester.pumpAndSettle();
      if (find.text('Done').evaluate().isNotEmpty) await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect((taps, drags), (1, 0), reason: t);
      expect(menu.isOpen, isTrue, reason: '$t: the touch is no "tap outside" for the app’s menu');
    }
    await tool(tester, 'Pick a thing'); // the same tool again: back to the app, after asking
    await tester.tap(find.text('Throw away'));
    await tester.pumpAndSettle();
    expect(marks.on, isTrue, reason: 'only Close puts the toolbar away');
    menu.close();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Count'));
    expect(taps, 2);
    handle.dispose();
  });

  testWidgets('pick, pen, box and text on the Wardrobe; a note, an edit, a delete; then saved', (tester) async {
    phone(tester);
    await tester.runAsync(realFonts);
    final dir = marksOn(tester);
    await tester.pumpWidget(ambara());
    await tester.pumpAndSettle();
    final settings = tester.getRect(find.bySemanticsLabel('Settings')), first = startingCloset()[kTop]!.first;
    final piece = tester.getRect(find.bySemanticsLabel(RegExp('^${RegExp.escape(first.name)}')));
    expect(tester.getRect(find.byTooltip('Pen')).bottom, lessThan(tester.getRect(find.byType(SectionBar)).top), reason: 'it starts above the app’s bar');

    await tool(tester, 'Pick a thing');
    await tester.tapAt(settings.center);
    await tester.pumpAndSettle();
    expect(find.text('Mark 1'), findsOneWidget);
    expect(find.text('“Settings”'), findsOneWidget, reason: 'the words of the thing picked');
    await tester.enterText(find.byType(TextField), 'Make it bigger');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tapAt(Offset(piece.center.dx.clamp(20, 340), piece.center.dy));
    await tester.pumpAndSettle();
    expect(find.textContaining('“'), findsOneWidget, reason: 'a piece is picked by its name');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tool(tester, 'Pen');
    await tester.dragFrom(const Offset(120, 200), const Offset(60, 40));
    await tester.dragFrom(const Offset(180, 240), const Offset(-20, 10)); // beside it: the same drawing
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Mark 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Mark 4'), findsNothing);

    await tool(tester, 'Box');
    await tester.dragFrom(const Offset(40, 500), const Offset(200, 80));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'More room here');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tool(tester, 'Text');
    await tester.tapAt(const Offset(350, 620)); // at the edge: the words move in
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Too dark');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(200, 130));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done')); // no words
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Mark 6'), findsNothing, reason: 'a text mark without words is no mark');

    // the second mark goes; the first one's note changes: a tap on its number opens it, whatever the tool
    await tester.tapAt(tester.getCenter(find.bySemanticsLabel('Mark 2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete this mark'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.bySemanticsLabel('Mark 1: Make it bigger')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Make it smaller');
    await tester.tapAt(const Offset(180, 20)); // beside the sheet: kept
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await save(tester);
    final set = Directory('${dir.path}/marks').listSync().single.path.replaceAll('\\', '/');
    expect(set.split('/').last, matches(RegExp(r'^\d{8}-\d{6}$')));
    final j = jsonDecode(File('$set/marks.json').readAsStringSync()) as Map<String, dynamic>;
    expect(DateTime.parse(j['time'] as String).difference(DateTime.now()).inMinutes, 0);
    expect(j['screen'], {'w': 360, 'h': 800});
    expect((j['pixelRatio'], j['textScale'], j['brightness'], j['section']), (3, 1, 'light', 'Wardrobe'));
    expect(j['titles'], contains(contains('rail')), reason: '${j['titles']}');
    final m = (j['marks'] as List).cast<Map<String, dynamic>>();
    expect([for (final x in m) '${x['n']} ${x['kind']}'], ['1 pick', '2 pen', '3 box', '4 text']);
    expect(m[0]['rect'], {'x': settings.left, 'y': settings.top, 'w': settings.width, 'h': settings.height});
    expect((m[0]['text'], m[0]['note']), ('Settings', 'Make it smaller'));
    expect((m[1]['points'] as List).length, 2);
    expect((m[1]['points'] as List).first.first, [120, 200]);
    expect(m[2]['rect'], {'x': 40, 'y': 500, 'w': 200, 'h': 80});
    expect(m[2]['note'], 'More room here');
    final words = m[3]['rect'] as Map<String, dynamic>;
    expect((m[3]['note'], (words['x'] as num) + (words['w'] as num) < 360), ('Too dark', true));

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('^Mark [0-9]')), findsNothing, reason: 'ready for another screen');
    expect(File('$set/marks.png').existsSync(), isTrue, reason: 'saved marks stay');
    expect(marks.on, isTrue);
  });

  testWidgets('the picture is the whole screen with the marks on it and without the toolbar', (tester) async {
    phone(tester);
    final dir = marksOn(tester);
    await tester.pumpWidget(MaterialApp(builder: (_, app) => MarksLayer(child: app!), home: const Scaffold(backgroundColor: Colors.white)));
    final pill = tester.getCenter(find.byTooltip('Pen'));
    await tool(tester, 'Box');
    await tester.dragFrom(const Offset(40, 100), const Offset(200, 80));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await save(tester);
    final png = File('${Directory('${dir.path}/marks').listSync().single.path}/marks.png').readAsBytesSync();
    final (size, rgba) = (await tester.runAsync(() async {
      final image = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
      return ((image.width, image.height), (await image.toByteData())!);
    }))!;
    expect(size, (1080, 2400));
    int at(Offset dp) => rgba.getUint32(((dp.dy * 3).round() * 1080 + (dp.dx * 3).round()) * 4) >> 8;
    expect(at(const Offset(140, 100)), 0xE5202B, reason: 'the box’s top edge');
    expect(at(const Offset(140, 140)), 0xFFFFFF);
    expect(at(pill), 0xFFFFFF, reason: 'no toolbar');
  });

  testWidgets('what is under a sheet is neither picked nor a title; a menu over the page is', (tester) async {
    phone(tester);
    await tester.pumpWidget(ambara());
    await tester.pumpAndSettle();
    const screen = Size(360, 800);
    RenderBox app() => tester.renderObject(find.byType(MaterialApp));
    final heading = tester.getCenter(find.textContaining(RegExp('rail', caseSensitive: false)).first);
    expect(titlesOf(thingsOn(app()), screen), isNotEmpty);
    await tester.tap(find.bySemanticsLabel(RegExp('^Type: ')));
    await tester.pumpAndSettle();
    final (item, words) = pickAt(thingsOn(app()), tester.getCenter(find.text('Socks')), screen);
    expect(words, contains('Socks'));
    expect(item.height, inInclusiveRange(40, 60), reason: 'the menu’s row, not its words nor the page under it: $item');
    await tester.tap(find.text('Socks'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    final things = thingsOn(app());
    expect(titlesOf(things, screen).first, 'Settings');
    expect(titlesOf(things, screen).join(' '), isNot(contains('rail')));
    final (box, under) = pickAt(things, heading, screen);
    expect(box.width * box.height, lessThan(0.9 * 360 * 800), reason: 'never the whole screen');
    expect(under.toLowerCase(), isNot(contains('on the rail')));
    final units = tester.getCenter(find.text('Export data'));
    expect(pickAt(things, units, screen).$2, 'Export data');
    expect(pickAt(things, units, screen).$1.height, greaterThanOrEqualTo(48), reason: 'the button, not its words');
  });

  testWidgets('Close and Back ask when marks are not saved; off is remembered and leaves only the app', (tester) async {
    phone(tester);
    final dir = marksOn(tester);
    await tester.pumpWidget(ambara(section: 0)); // Back on Today goes to the Wardrobe, unless a tool is on
    await tester.pumpAndSettle();
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await tool(tester, 'Box');
    await back();
    expect(find.text('Not saved yet'), findsNothing, reason: 'nothing to lose');
    expect(find.text('Wear this today'), findsOneWidget, reason: 'Back left the tool, not Today');
    await tool(tester, 'Box');
    await tester.dragFrom(const Offset(40, 300), const Offset(200, 80));
    await tester.pumpAndSettle();
    await back(); // the note's sheet: kept
    expect(find.bySemanticsLabel('Mark 1'), findsOneWidget);
    await back();
    expect(find.text('Not saved yet'), findsOneWidget);
    await tester.tap(find.text('Keep marking'));
    await tester.pumpAndSettle();
    await tool(tester, 'Close');
    expect(find.text('You made 1 mark on this screen.'), findsOneWidget);
    expect(marks.on, isTrue);
    await tester.tap(find.text('Throw away'));
    await tester.pumpAndSettle();
    expect(marks.on, isFalse);
    expect(find.text('Marks for Claude is off. Settings turns it on again.'), findsOneWidget);
    expect(find.byTooltip('Pen'), findsNothing);
    expect(find.descendant(of: find.byType(MarksLayer), matching: find.byType(TapRegionSurface)), findsNothing, reason: 'off is the app alone');
    expect(find.text('Wear this today'), findsOneWidget, reason: 'the app is where it was');
    await disk(tester);
    expect(File('${dir.path}/marks.txt').readAsStringSync(), 'off');
    final next = MarksSwitch();
    await tester.runAsync(next.load);
    expect(next.on, isFalse, reason: 'and off at the next start');
    await back();
    expect(find.bySemanticsLabel(RegExp('^Type: ')), findsOneWidget, reason: 'off, Back is the app’s again');

    // Settings turns it on, with its own sheet still open under the toolbar
    await tester.pump(const Duration(seconds: 6)); // the message goes
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    final row = find.widgetWithText(SwitchListTile, 'Marks for Claude');
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(marks.on, isTrue);
    expect(find.byTooltip('Pen'), findsOneWidget);
    expect(row, findsOneWidget, reason: 'the sheet kept its place');
    expect(tester.takeException(), isNull);
    await disk(tester); // its file is written before the folder goes
  });

  testWidgets('Settings counts what is saved and deletes it only after asking', (tester) async {
    phone(tester);
    final dir = marksOn(tester);
    Directory('${dir.path}/marks/20261202-120000').createSync(recursive: true);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MarksSetting())));
    await disk(tester);
    expect(find.text('1 screen with marks is saved on this phone.'), findsOneWidget);
    await tester.tap(find.text('Delete saved marks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep them'));
    await disk(tester);
    expect(Directory('${dir.path}/marks').listSync(), hasLength(1));
    await tester.tap(find.text('Delete saved marks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await disk(tester);
    expect(Directory('${dir.path}/marks').listSync(), isEmpty);
    expect(find.text('Delete saved marks'), findsNothing);
  });

  testWidgets('a save that fails says so and keeps the marks', (tester) async {
    phone(tester);
    final dir = marksOn(tester);
    File('${dir.path}/marks').writeAsStringSync('a file where the folder should be');
    await tester.pumpWidget(MaterialApp(builder: (_, app) => MarksLayer(child: app!), home: const Scaffold()));
    await tool(tester, 'Pen');
    await tester.dragFrom(const Offset(40, 100), const Offset(200, 80));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save for Claude'));
    for (var i = 0; i < 20 && find.text('Could not save').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(find.text('Could not save'), findsOneWidget);
    await tester.tap(find.text('Keep marking'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Mark 1'), findsOneWidget);
  });

  testWidgets('the toolbar can be dragged anywhere but off the screen', (tester) async {
    phone(tester);
    marksOn(tester);
    await tester.pumpWidget(MaterialApp(builder: (_, app) => MarksLayer(child: app!), home: const Scaffold()));
    final pen = find.byTooltip('Pen');
    final from = tester.getCenter(pen);
    await tester.drag(pen, const Offset(10, -300));
    await tester.pumpAndSettle();
    expect(tester.getCenter(pen).dy, lessThan(from.dy - 200));
    expect(find.bySemanticsLabel(RegExp('^Mark [0-9]')), findsNothing);
    await tester.drag(pen, const Offset(900, 2000));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byTooltip('Close')).right, lessThanOrEqualTo(360));
    expect(tester.getRect(find.byTooltip('Close')).bottom, lessThanOrEqualTo(800));
    tester.view.physicalSize = const Size(800, 360) * 3; // turned on its side
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byTooltip('Close')).bottom, lessThanOrEqualTo(360));
  });

  testWidgets('the toolbar and its sheets fit every screen and text size, all 48 dp', (tester) async {
    final dir = marksOn(tester);
    Directory('${dir.path}/marks').createSync();
    for (final dp in sizes) {
      for (final text in const [1.0, 1.3, 2.0]) {
        phone(tester, dp: dp, text: text);
        tester.view.padding = tester.view.viewPadding = const FakeViewPadding(top: 24 * 3, bottom: 16 * 3);
        marks.on = true;
        await tester.pumpWidget(MaterialApp(
            key: UniqueKey(), builder: (_, app) => MarksLayer(child: app!), home: const Scaffold(body: SingleChildScrollView(child: MarksSetting()))));
        await tester.pumpAndSettle();
        final why = '$dp, text x$text', screen = Offset.zero & dp;
        void fits(Finder f) {
          for (final e in f.evaluate()) {
            final r = tester.getRect(find.byElementPredicate((x) => x == e));
            expect(r.width >= 48 && r.height >= 48 && screen.expandToInclude(r) == screen, isTrue, reason: '$why: ${e.widget} $r');
          }
        }

        expect(find.byType(IconButton), findsNWidgets(6));
        fits(find.byType(IconButton));
        bigEnough(tester, 'Settings, $why');
        await tool(tester, 'Box');
        await tester.dragFrom(Offset(20, dp.height * 0.3), const Offset(120, 60));
        await tester.pumpAndSettle();
        bigEnough(tester, 'a mark’s sheet, $why');
        await tester.ensureVisible(find.text('Done'));
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        fits(find.bySemanticsLabel('Mark 1'));
        await tool(tester, 'Close');
        bigEnough(tester, 'the question, $why');
        await tester.ensureVisible(find.text('Throw away'));
        await tester.tap(find.text('Throw away'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: why);
      }
    }
    // the last sheet, where room is shortest, and above a keyboard
    phone(tester, dp: const Size(320, 568), text: 2);
    marks.on = true;
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), builder: (_, app) => MarksLayer(child: app!), home: const Scaffold()));
    await tool(tester, 'Box');
    await tester.dragFrom(const Offset(20, 100), const Offset(120, 60));
    tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 3);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Done'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('Done')).bottom, lessThan(568 - 260), reason: 'above the keyboard');
    await tester.tap(find.text('Done'));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    await save(tester);
    bigEnough(tester, 'Saved for Claude');
    expect(tester.takeException(), isNull);
  });
}
