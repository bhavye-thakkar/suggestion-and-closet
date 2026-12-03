// Marks for Claude: a small dark toolbar over the app for showing Claude what to change, instead of sending
// screenshots (docs/marks.md). It is for the owner and Claude, not part of the product: every use of this file sits
// behind kMarks, so a build without --dart-define=MARKS=true has none of it.
//
// Choosing a tool takes a still picture of the screen and lays it over the app. The marks go on that picture, so
// nothing moves or closes under them (the rail parades, menus close by themselves) and no touch reaches the app.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'closet_store.dart' show readSaved, writeSaved;
import 'nav.dart' show SectionBar, barReserve, kSections;

const kMarks = bool.fromEnvironment('MARKS');

/// Tests set this to have the toolbar in their (debug) build. Always asked as `kMarks || (kDebugMode && debugMarks)`,
/// which the compiler reads as "no" in a release build without MARKS.
bool debugMarks = false;

/// Tests point this at a throwaway folder.
Directory? marksDir;

/// Where the saved marks are: a folder each, in the one place on the phone that both the app and adb can read.
Future<Directory> _root() async => marksDir ?? Directory('${(await getExternalStorageDirectory())!.path}/marks');

Future<List<Directory>> savedMarks() async {
  final root = await _root();
  return !await root.exists() ? const [] : [await for (final e in root.list()) if (e is Directory) e];
}

/// Whether the toolbar is up (Settings, "Marks for Claude"), kept between starts. main() has it listen for Back
/// before MaterialApp does, so Back leaves a tool before it moves the app.
class MarksSwitch extends ChangeNotifier with WidgetsBindingObserver {
  bool on = true;

  /// The layer's own Back; false when it had nothing to close.
  bool Function()? back;

  Future<void> load() async => on = await readSaved('marks.txt') != 'off';

  void set(bool v) {
    on = v;
    notifyListeners();
    writeSaved('marks.txt', v ? 'on' : 'off').catchError((Object _) {});
  }

  @override
  Future<bool> didPopRoute() async => back?.call() ?? false;
}

final marks = MarksSwitch();

/// One mark. Everything is in dp of the screen it was made on.
class Mark {
  Mark(this.kind, this.box, {this.picked = ''});

  /// pick | pen | box | text
  final String kind;

  /// What is marked: the thing picked, round the strokes, the box, or the words.
  Rect box;

  /// The words on the thing picked.
  final String picked;
  final strokes = <List<Offset>>[];

  /// What to change; a text mark's note is its words.
  String note = '';

  /// Its number sits on its top left corner.
  Offset badge(Size screen) => _inside(box.topLeft - Offset(0, kind == 'text' ? 14 : 0), screen, 12);

  /// Where a tap opens it.
  Rect target(Size screen) => Rect.fromCenter(center: _inside(badge(screen), screen, 24), width: 48, height: 48);

  static Offset _inside(Offset p, Size s, double m) => Offset(p.dx.clamp(m, math.max(m, s.width - m)), p.dy.clamp(m, math.max(m, s.height - m)));

  Map<String, Object?> toJson(int n) => {
        'n': n,
        'kind': kind,
        'rect': {'x': _dp(box.left), 'y': _dp(box.top), 'w': _dp(box.width), 'h': _dp(box.height)},
        if (kind == 'pen') 'points': [for (final s in strokes) [for (final p in s) [_dp(p.dx), _dp(p.dy)]]],
        if (kind == 'pick') 'text': picked,
        'note': note,
      };
}

double _dp(double v) => (v * 10).round() / 10;

const _ink = Color(0xFFE5202B);

/// The marks on the still and in the saved picture: red on white edges, which nothing in the app is, so a mark can't
/// be taken for part of the screen.
class MarksPainter extends CustomPainter {
  MarksPainter(this.list, this.scaler, {super.repaint});

  final List<Mark> list;
  final TextScaler scaler;

  static TextPainter words(String s, TextScaler scaler, double width) => TextPainter(
        text: TextSpan(text: s, style: const TextStyle(fontFamily: 'Roboto', fontSize: 16, height: 1.25, fontWeight: FontWeight.w600, color: _ink)),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: width);

  @override
  void paint(Canvas canvas, Size size) {
    Paint line(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = c;
    final under = line(Colors.white, 5), over = line(_ink, 2.5);
    for (final m in list) {
      final shape = Path();
      if (m.kind == 'pen') {
        for (final s in m.strokes) {
          shape.addPolygon(s, false);
        }
      } else if (m.kind != 'text') {
        shape.addRRect(RRect.fromRectAndRadius(m.box, const Radius.circular(6)));
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(m.box.inflate(6), const Radius.circular(8)), Paint()..color = Colors.white);
        words(m.note, scaler, m.box.width + 1)
          ..paint(canvas, m.box.topLeft)
          ..dispose();
        continue;
      }
      canvas
        ..drawPath(shape, under)
        ..drawPath(shape, over);
    }
    for (final (i, m) in list.indexed) {
      final at = m.badge(size);
      canvas
        ..drawCircle(at, 12, Paint()..color = Colors.white)
        ..drawCircle(at, 10.5, Paint()..color = _ink);
      final n = TextPainter(
          text: TextSpan(text: '${i + 1}', style: const TextStyle(fontFamily: 'Roboto', fontSize: 12, height: 1, fontWeight: FontWeight.w700, color: Colors.white)),
          textDirection: TextDirection.ltr)
        ..layout();
      n
        ..paint(canvas, at - Offset(n.width / 2, n.height / 2))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(MarksPainter oldDelegate) => true; // rebuilt only when a mark changed
}

/// Something drawn on the screen, in dp, in the order it is painted.
class Thing {
  Thing(this.box, this.words, {this.button = false, this.cover = false, this.title = false});

  final Rect box;
  final String words;

  /// Can be tapped; hides what was painted before it; a heading or big words.
  final bool button, cover, title;

  /// The index of the last thing inside it.
  int last = 0;
}

/// Everything on [app] that is drawn or has words, as TalkBack would walk it: hidden pages and what a sheet covers
/// are left to the readers below.
List<Thing> thingsOn(RenderBox app) {
  final out = <Thing>[], floating = <RenderBox>[];
  final icons = RegExp(r'\p{Co}|\uFFFC', unicode: true); // icons are private-use letters; a widget inside text is U+FFFC
  String plain(String? s) => (s ?? '').replaceAll(icons, '').replaceAll(RegExp(r'\s+'), ' ').trim();

  Thing? thing(RenderBox o, Rect box, bool header) {
    switch (o) {
      case RenderParagraph():
        final s = plain(o.text.toPlainText());
        return s.isEmpty ? null : Thing(box, s, title: header || (o.text.style?.fontSize ?? 0) >= 18);
      case RenderEditable():
        return Thing(box, plain(o.plainText));
      case RenderSemanticsAnnotations(:final properties):
        final s = plain(properties.label ?? properties.attributedLabel?.string ?? properties.tooltip);
        final button = (properties.button ?? false) || properties.onTap != null; // a menu's rows only have the tap
        return s.isEmpty && !button ? null : Thing(box, s, button: button, title: s.isNotEmpty && (properties.header ?? false));
      case RenderPhysicalModel() || RenderPhysicalShape():
        return Thing(box, '', cover: true);
      case RenderBlockSemantics(:final blocking):
        return blocking ? Thing(box, '', cover: true) : null; // what a sheet or a dialog puts over the page
      case RenderImage() || RenderCustomPaint() || RenderDecoratedBox():
        return Thing(box, '');
    }
    return null;
  }

  void walk(RenderObject o, Matrix4 at, Rect clip, bool header) {
    Thing? t;
    if (o is RenderBox && o.hasSize) {
      final box = MatrixUtils.transformRect(at, Offset.zero & o.size).intersect(clip);
      if (box.width > 0 && box.height > 0 && (t = thing(o, box, header)) != null) out.add(t!);
    }
    final h = header || (o is RenderSemanticsAnnotations && (o.properties.header ?? false));
    o.visitChildrenForSemantics((c) {
      if (c.parent != o) return floating.add(c as RenderBox); // an open menu: it belongs to its button but floats over everything
      final m = at.clone(), cut = o.describeApproximatePaintClip(c);
      o.applyPaintTransform(c, m);
      walk(c, m, cut == null ? clip : clip.intersect(MatrixUtils.transformRect(at, cut)), h);
    });
    t?.last = out.length - 1;
  }

  final screen = Offset.zero & app.size;
  walk(app, Matrix4.identity(), screen, false);
  while (floating.isNotEmpty) {
    final f = floating.removeAt(0);
    walk(f, f.getTransformTo(app), screen, false);
  }
  return out;
}

bool _whole(Rect r, Size screen) => r.width * r.height >= 0.9 * screen.width * screen.height;

/// The headings and big words on top: not those of a page under a sheet.
List<String> titlesOf(List<Thing> things, Size screen) {
  final top = things.lastIndexWhere((t) => t.cover && _whole(t.box, screen));
  return {for (final t in things.skip(top + 1)) if (t.title) t.words}.take(12).toList();
}

/// The smallest thing at [p] that isn't the whole screen, and its words. A button is one thing: its words are not
/// picked out of it, nor a picture out of the piece it belongs to. With nothing there, a small box round the finger.
(Rect, String) pickAt(List<Thing> things, Offset p, Size screen) {
  final under = <int>[];
  for (final (i, t) in things.indexed) {
    if (!t.box.contains(p)) continue;
    if (t.cover) under.removeWhere((k) => things[k].last < i); // not what it sits inside
    under.add(i);
  }
  double area(int i) => things[i].box.width * things[i].box.height;
  under
    ..removeWhere((i) => _whole(things[i].box, screen) || things[i].box.shortestSide < 8)
    ..sort((a, b) => area(a).compareTo(area(b)));
  if (under.isEmpty) return (Rect.fromCenter(center: p, width: 48, height: 48).intersect(Offset.zero & screen), '');
  final small = under.first, all = screen.width * screen.height;
  final i = under.firstWhere((i) => things[i].button && (things[small].words.isEmpty || area(i) < all / 8), orElse: () => small);
  final t = things[i];
  final words = t.words.isNotEmpty ? t.words : {for (final x in things.getRange(i + 1, t.last + 1)) if (x.words.isNotEmpty) x.words}.join(' · ');
  return (t.box, words.length > 300 ? words.substring(0, 300) : words);
}

/// The section the bar shows (null where there is no bar).
String? _sectionOn(Element e) {
  String? found;
  void look(Element e) {
    if (found != null) return;
    if (e.widget case final SectionBar bar) found = kSections[bar.selected].$1;
    e.visitChildren(look);
  }

  look(e);
  return found;
}

/// Writes marks.png (the still with the marks on it) and marks.json, and gives their folder.
Future<Directory> saveMarks(ui.Image still, List<Mark> list, TextScaler scaler, Map<String, Object?> about, Size screen) async {
  final now = DateTime.now().toIso8601String().substring(0, 19);
  final dir = Directory('${(await _root()).path}/${now.replaceAll(RegExp('[-:]'), '').replaceFirst('T', '-')}');
  final pen = ui.PictureRecorder();
  final canvas = Canvas(pen)
    ..drawImage(still, Offset.zero, Paint())
    ..scale(still.width / screen.width);
  MarksPainter(list, scaler).paint(canvas, screen);
  final picture = pen.endRecording(), image = await picture.toImage(still.width, still.height);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  await dir.create(recursive: true);
  await File('${dir.path}/marks.png').writeAsBytes(png!.buffer.asUint8List(), flush: true);
  final head = jsonEncode({'time': now, ...about}), each = [for (final (i, m) in list.indexed) jsonEncode(m.toJson(i + 1))];
  // last, so a folder with a marks.json is a whole one; one mark a line
  await File('${dir.path}/marks.json').writeAsString('${head.substring(0, head.length - 1)},"marks":[\n${each.join(',\n')}\n]}\n', flush: true);
  return dir;
}

const _tools = [
  ('pick', 'Pick a thing', Icons.ads_click_rounded),
  ('pen', 'Pen', Icons.draw_outlined),
  ('box', 'Box', Icons.crop_square_rounded),
  ('text', 'Text', Icons.title_rounded),
];

/// Wraps the app (MaterialApp.builder). Switched off, it is only the app again.
class MarksLayer extends StatefulWidget {
  const MarksLayer({super.key, required this.child});

  final Widget child;

  @override
  State<MarksLayer> createState() => _MarksLayerState();
}

class _MarksLayerState extends State<MarksLayer> {
  static const _pill = Size(6 * 48 + 12, 60);

  final _shot = GlobalKey(), _app = GlobalKey();
  final _list = <Mark>[], _drawn = ValueNotifier(0);
  final _words = TextEditingController(), _field = FocusNode();

  /// The tool in use; null leaves the app to the fingers.
  String? _tool;

  /// The screen when the first tool was chosen: its picture, what is on it, and marks.json's facts about it.
  ui.Image? _still;
  var _screen = Size.zero;
  var _things = const <Thing>[];
  var _about = const <String, Object?>{};

  /// Where the toolbar was dragged to.
  Offset? _at;
  int? _finger;
  var _from = Offset.zero;

  /// The sheet that is open, and what a tap beside it or Back does.
  Widget Function(BuildContext context)? _panel;
  VoidCallback? _out;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    marks.back = _back;
  }

  @override
  void dispose() {
    if (marks.back == _back) marks.back = null;
    _still?.dispose();
    _drawn.dispose();
    _words.dispose();
    _field.dispose();
    super.dispose();
  }

  bool _back() {
    if (!marks.on || (_tool == null && _panel == null)) return false;
    _panel == null ? _leave() : _out?.call();
    return true;
  }

  // ---- the still --------------------------------------------------------------------------

  void _choose(String tool) {
    if (_finger != null) return; // a stroke is being drawn
    if (tool == _tool) return _leave(); // the same again: back to the app
    final first = _tool == null;
    setState(() => _tool = tool);
    if (first) WidgetsBinding.instance.addPostFrameCallback((_) => _freeze()); // once everything is laid out and painted
  }

  void _freeze() {
    final app = _shot.currentContext?.findRenderObject();
    if (!mounted || _tool == null || app is! RenderRepaintBoundary) return;
    final dpr = View.of(context).devicePixelRatio;
    _still?.dispose();
    setState(() {
      _screen = app.size;
      _things = thingsOn(app);
      _still = app.toImageSync(pixelRatio: dpr);
      _about = {
        'screen': {'w': _dp(_screen.width), 'h': _dp(_screen.height)},
        'pixelRatio': dpr,
        'textScale': MediaQuery.textScalerOf(context).scale(100).round() / 100,
        'brightness': Theme.of(context).brightness.name,
        'section': _sectionOn(_shot.currentContext! as Element),
        'titles': titlesOf(_things, _screen),
      };
    });
  }

  /// Back to the app; asks first when marks would be lost. [close] puts the toolbar away too.
  void _leave({bool close = false}) {
    if (_busy || _finger != null) return;
    if (_list.isEmpty) return _end(close: close);
    final n = _list.length;
    _show(
        (context) => _sheet(context, 'Not saved yet', [
              Text(n == 1 ? 'You made 1 mark on this screen.' : 'You made $n marks on this screen.', style: _small(context)),
              const SizedBox(height: 18),
              _solid(context, 'Save', () => _save(close: close)),
              const SizedBox(height: 8),
              _line(context, 'Throw away', () => _end(close: close)),
              const SizedBox(height: 8),
              _line(context, 'Keep marking', _hide),
            ]),
        _hide);
  }

  void _end({bool close = false}) {
    _still?.dispose(); // what shows it keeps its own copy until the next frame
    setState(() {
      _still = null;
      _tool = _finger = _panel = _out = null;
      _things = const [];
      _list.clear();
    });
    if (!close) return;
    marks.set(false);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: EdgeInsets.fromLTRB(16, 0, 16, 96), // above the app's bar, as its own messages are
      content: Text('Marks for Claude is off. Settings turns it on again.'),
    ));
  }

  // ---- fingers on the still ---------------------------------------------------------------

  void _down(PointerDownEvent e) {
    if (_finger != null || _still == null) return; // one finger draws
    _finger = e.pointer;
    final p = _from = e.localPosition;
    if (_tool == 'pen') {
      // a stroke beside the last drawing belongs to it: an arrow or a word is one mark
      final last = _list.lastOrNull;
      if (last == null || last.kind != 'pen' || !last.box.inflate(48).contains(p)) _list.add(Mark('pen', p & Size.zero));
      _list.last.strokes.add([p]);
    } else if (_tool == 'box') {
      _list.add(Mark('box', p & Size.zero));
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _finger) return;
    if (_tool == 'pen') {
      _list.last.strokes.last.add(e.localPosition);
    } else if (_tool == 'box') {
      _list.last.box = Rect.fromPoints(_from, e.localPosition).intersect(Offset.zero & _screen);
    }
    _drawn.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _finger) return;
    _finger = null;
    final p = e.localPosition, lost = e is! PointerUpEvent, tap = !lost && (p - _from).distance < kTouchSlop;
    var drew = false; // a touch that drew nothing may be a tap on a mark's number
    Mark? open;
    if (_tool == 'pen') {
      final m = _list.last, s = m.strokes.last;
      drew = !lost && s.any((q) => (q - s.first).distance >= 4);
      if (!drew) m.strokes.removeLast();
      m.strokes.isEmpty ? _list.remove(m) : m.box = _round(m.strokes.expand((s) => s));
      // a drawing opens when its number is tapped, not between strokes
    } else if (_tool == 'box') {
      drew = !lost && !tap;
      drew ? open = _list.last : _list.removeLast();
    }
    if (!drew && tap) {
      open = _list.reversed.where((m) => m.target(_screen).contains(p)).firstOrNull;
      if (open == null && _tool == 'pick') {
        final (box, words) = pickAt(_things, p, _screen);
        _list.add(open = Mark('pick', box, picked: words));
      } else if (open == null && _tool == 'text') {
        _list.add(open = Mark('text', p & Size.zero));
      }
    }
    setState(() {});
    if (open != null) _edit(open);
  }

  static Rect _round(Iterable<Offset> points) {
    var r = points.first & Size.zero;
    for (final p in points) {
      r = r.expandToInclude(p & Size.zero);
    }
    return r;
  }

  // ---- sheets -----------------------------------------------------------------------------

  void _show(Widget Function(BuildContext context) panel, VoidCallback out) => setState(() {
        _panel = panel;
        _out = out;
      });

  void _hide() {
    _field.unfocus();
    setState(() => _panel = _out = null);
  }

  /// A mark's note (a text mark's words), and the way to delete it.
  void _edit(Mark m) {
    final text = m.kind == 'text';
    _words.text = m.note;
    void done() {
      m.note = _words.text.trim();
      if (text) {
        if (m.note.isEmpty) {
          _list.remove(m); // no words, no mark
        } else {
          final w = MarksPainter.words(m.note, MediaQuery.textScalerOf(context), math.min(260, _screen.width - 24));
          final at = Offset(math.max(8, math.min(m.box.left, _screen.width - 12 - w.width)), math.max(8, math.min(m.box.top, _screen.height - 12 - w.height)));
          m.box = at & w.size;
          w.dispose();
        }
      }
      _hide();
    }

    _show(
        (context) => _sheet(context, 'Mark ${_list.indexOf(m) + 1}', [
              if (m.picked.isNotEmpty) ...[Text('“${m.picked}”', maxLines: 3, overflow: TextOverflow.ellipsis, style: _small(context)), const SizedBox(height: 12)],
              TextField(
                controller: _words,
                focusNode: _field,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: text ? 'Words on the picture' : 'What should change?',
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 18),
              _solid(context, 'Done', done),
              const SizedBox(height: 8),
              _line(context, 'Delete this mark', () {
                _list.remove(m);
                _hide();
              }),
            ]),
        done);
    _field.requestFocus();
  }

  Future<void> _save({bool close = false}) async {
    final still = _still;
    if (_busy || _finger != null || still == null || _list.isEmpty) return;
    setState(() => _busy = true);
    final n = _list.length;
    try {
      final dir = await saveMarks(still, _list, MediaQuery.textScalerOf(context), _about, _screen);
      if (!mounted) return;
      var problem = '';
      void done() => _end(close: close);
      _show(
          (context) => _sheet(context, 'Saved for Claude', [
                Text('${n == 1 ? '1 mark' : '$n marks'} and the picture are on this phone. They stay until you delete them in Settings.', style: _small(context)),
                const SizedBox(height: 18),
                _solid(context, 'Done', done),
                const SizedBox(height: 8),
                _line(context, 'Share', () async {
                  try {
                    await Share.shareXFiles([XFile('${dir.path}/marks.png'), XFile('${dir.path}/marks.json')]);
                  } catch (_) {
                    if (mounted) setState(() => problem = 'Could not share them.');
                  }
                }),
                if (problem.isNotEmpty) ...[const SizedBox(height: 12), Semantics(liveRegion: true, child: Text(problem, style: _small(context)))],
              ]),
          done);
    } catch (e) {
      if (!mounted) return;
      _show(
          (context) => _sheet(context, 'Could not save', [
                Text('Your marks are still here. $e', maxLines: 6, overflow: TextOverflow.ellipsis, style: _small(context)),
                const SizedBox(height: 18),
                _solid(context, 'Try again', () => _save(close: close)),
                const SizedBox(height: 8),
                _line(context, 'Keep marking', _hide),
              ]),
          _hide);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  TextStyle _small(BuildContext context) => TextStyle(fontSize: 13, height: 1.4, color: Theme.of(context).colorScheme.onSurfaceVariant);

  Widget _solid(BuildContext context, String label, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return FilledButton(
      onPressed: _busy ? null : onTap,
      style: FilledButton.styleFrom(backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
      child: Text(label, textAlign: TextAlign.center),
    );
  }

  Widget _line(BuildContext context, String label, VoidCallback onTap) => OutlinedButton(
        onPressed: _busy ? null : onTap,
        style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
        child: Text(label, textAlign: TextAlign.center),
      );

  /// A sheet like the app's own (settings_sheet.dart), but over the marks: the app's Navigator is under them.
  Widget _sheet(BuildContext context, String title, List<Widget> children) {
    final cs = Theme.of(context).colorScheme;
    return Stack(children: [
      Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _out, child: const ColoredBox(color: Colors.black54))),
      Padding(
        padding: EdgeInsets.only(top: MediaQuery.viewPaddingOf(context).top, bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Material(
              color: cs.surfaceContainerLow,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(20, 24, 20, 24 + MediaQuery.paddingOf(context).bottom),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  Text(title, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: cs.onSurface)),
                  const SizedBox(height: 12),
                  ...children,
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  // ---- drawing ----------------------------------------------------------------------------

  Widget _marking(BuildContext context) {
    if (_still == null) return const AbsorbPointer(child: SizedBox.expand()); // one frame, until the still is there
    return ColoredBox(
      color: Colors.black,
      // turned on its side, the phone shows the still whole and the marks stay where they were made
      child: FittedBox(
        child: SizedBox.fromSize(
          size: _screen,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(children: [
              Positioned.fill(child: RawImage(image: _still, fit: BoxFit.fill)),
              Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: MarksPainter(_list, MediaQuery.textScalerOf(context), repaint: _drawn)))),
              for (final (i, m) in _list.indexed)
                Positioned.fromRect(
                  rect: m.target(_screen),
                  // fingers go through the Listener (a stroke may start here); this is for TalkBack
                  child: Semantics(
                    button: true,
                    label: 'Mark ${i + 1}${m.note.isEmpty ? '' : ': ${m.note}'}',
                    onTap: () => _edit(m),
                    child: const SizedBox.expand(),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final screen = MediaQuery.sizeOf(context), pad = MediaQuery.viewPaddingOf(context), keys = MediaQuery.viewInsetsOf(context).bottom;
    double within(double v, double low, double high) => v.clamp(low, math.max(low, high));
    final at = _at ?? Offset((screen.width - _pill.width) / 2, screen.height - barReserve(context) - _pill.height); // just above the app's bar
    final x = within(at.dx, pad.left, screen.width - pad.right - _pill.width);
    final y = within(at.dy, pad.top, screen.height - math.max(pad.bottom, keys) - _pill.height);
    Widget button(String label, IconData icon, VoidCallback? onTap, {bool on = false}) => IconButton(
          tooltip: label,
          isSelected: on,
          onPressed: onTap,
          icon: Icon(icon, size: 22),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(48),
            padding: EdgeInsets.zero,
            foregroundColor: on ? const Color(0xFF111113) : Colors.white,
            disabledForegroundColor: Colors.white38,
            backgroundColor: on ? Colors.white : Colors.transparent,
          ),
        );
    return Positioned(
      left: x,
      top: y,
      width: _pill.width,
      height: _pill.height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (d) => setState(() => _at = Offset(x, y) + d.delta),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Marks for Claude',
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF111113),
              borderRadius: BorderRadius.circular(_pill.height / 2),
              border: Border.all(color: Colors.white24), // no shadow: a blur costs the phone a pass every frame (ADR-24)
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(width: 24, height: 3, decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(2))), // it can be dragged
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final (id, label, icon) in _tools) button(label, icon, _busy ? null : () => _choose(id), on: _tool == id),
                button('Save for Claude', Icons.check_rounded, _busy || _list.isEmpty ? null : _save),
                button('Close', Icons.close_rounded, _busy ? null : () => _leave(close: true)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: marks,
        builder: (context, _) {
          final app = KeyedSubtree(key: _app, child: widget.child); // keeps its state when the toolbar comes or goes
          if (!marks.on) return app;
          return Stack(fit: StackFit.expand, children: [
            // its own surface: a touch on the toolbar or the still is no "tap outside" that closes the app's open menu
            TapRegionSurface(child: RepaintBoundary(key: _shot, child: app)),
            // the toolbar's tooltips and the note's text handles need an Overlay; the app's own is under the still
            Overlay.wrap(
              child: Builder(
                builder: (context) => Stack(children: [
                  if (_tool != null) Positioned.fill(child: BlockSemantics(child: _marking(context))),
                  if (_panel case final panel?) Positioned.fill(child: BlockSemantics(child: panel(context))) else _toolbar(context),
                ]),
              ),
            ),
          ]);
        },
      );
}

/// Settings → For Claude: the toolbar on or off, and what is saved on the phone.
class MarksSetting extends StatefulWidget {
  const MarksSetting({super.key});

  @override
  State<MarksSetting> createState() => _MarksSettingState();
}

class _MarksSettingState extends State<MarksSetting> {
  var _saved = const <Directory>[];

  @override
  void initState() {
    super.initState();
    _count();
  }

  void _count() => savedMarks().then((l) {
        if (mounted) setState(() => _saved = l);
      }, onError: (Object _) {});

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete the saved marks?'),
        content: const Text('Every picture and note saved for Claude on this phone goes for good.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Keep them')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    for (final d in _saved) {
      await d.delete(recursive: true).catchError((Object _) => d);
    }
    _count();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Semantics(header: true, child: Text('For Claude', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant))),
      ListenableBuilder(
        listenable: marks,
        builder: (context, _) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Marks for Claude', style: TextStyle(fontSize: 15, color: cs.onSurface)),
          subtitle: Text('A small toolbar over the app, to show Claude what to change.', style: small),
          value: marks.on,
          onChanged: marks.set,
        ),
      ),
      if (_saved.isNotEmpty) ...[
        Text(_saved.length == 1 ? '1 screen with marks is saved on this phone.' : '${_saved.length} screens with marks are saved on this phone.', style: small),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _delete,
          style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
          child: const Text('Delete saved marks', textAlign: TextAlign.center),
        ),
      ],
    ]);
  }
}
