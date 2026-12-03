// A look shown as it is worn: the top over the trousers, the watch at the wrist, the socks and shoes on
// the feet; and the picture of it that "Share today's look" sends.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'garment.dart';
import 'nav.dart';
import 'sky.dart';
import 'stylist.dart';
import 'weather.dart';

/// The hanger-free picture of a hanging one (web/scripts/draw-art.mjs makes them into assets/worn/).
String wornImage(String url) {
  final m = RegExp(r'^assets/(garments|art)/(.+)\.webp$').firstMatch(url);
  if (m == null) return url;
  final name = m[2]!;
  if (name.endsWith('-hang-front')) return 'assets/art/${name.replaceFirst('-hang-front', '-front')}.webp';
  return 'assets/worn/${name.replaceFirst(RegExp(r'-front$'), '')}.webp';
}

/// The same piece on the body (web/scripts/worn.mts): socks on the legs, shoes on the feet, the watch round the wrist.
String bodyImage(String url) {
  final m = RegExp(r'^assets/art/(shoe|watch|socks)-(.+?)(-hang)?-front\.webp$').firstMatch(url);
  if (m == null) return wornImage(url);
  return 'assets/worn/${m[1]}-${m[2]}-${switch (m[1]) { 'shoe' => 'feet', 'watch' => 'wrist', _ => 'legs' }}.webp';
}

/// Names for the five slots, as headings and in a sentence.
const kSlotTitles = {kTop: 'Shirt', kBottom: 'Bottoms', kWatch: 'Watch', kSocks: 'Socks', kShoes: 'Shoes'};
const kSlotNames = {kTop: 'top', kBottom: 'bottoms', kSocks: 'socks', kShoes: 'shoes', kWatch: 'watch'};

// The figure is laid out on the tops' own canvas (645 wide): the collar at 96, the waist tucked under the
// hem at 690, the trousers (drawn smaller than the tops) scaled up 1.4 from their waist at 168.
const _cw = 645.0, _collar = 96.0, _waist = 690.0, _scale = 1.4, _bottomWaist = 168.0, _end = 1970.0;

/// Width by height. The same for every look, so another idea never moves or resizes anything: shorts
/// simply end sooner.
const kFigureAspect = _cw / (_end - _collar);

/// The parts of the figure, back to front: where the picture stands, and where in that (as fractions) the
/// owner's own photo does.
const _parts = [
  (slot: kSocks, box: Rect.fromLTWH(0, 1500, _cw, 400), own: Rect.fromLTRB(0, 0.15, 0.19, 0.55), from: Offset(0, 0.05)),
  (slot: kShoes, box: Rect.fromLTWH(0, 1730, _cw, 240), own: Rect.fromLTRB(0.31, 0.29, 0.69, 0.98), from: Offset(0, 0.05)),
  (
    slot: kBottom,
    box: Rect.fromLTWH((_cw - _cw * _scale) / 2, _waist - _bottomWaist * _scale, _cw * _scale, 1000 * _scale),
    own: Rect.fromLTRB(0.27, 0.168, 0.73, 0.94),
    from: Offset(0, 0.05),
  ),
  (slot: kTop, box: Rect.fromLTWH(0, 0, _cw, 1000), own: Rect.fromLTRB(0.16, 0.13, 0.84, 0.83), from: Offset(0, -0.05)),
  (slot: kWatch, box: Rect.fromLTWH(519, 842, 128, 167), own: Rect.fromLTRB(0, 0.1, 1, 0.86), from: Offset(0.15, 0)),
];

/// Where each piece is tapped, in the order it is read, and where an empty place offers to fill it.
const _hits = [
  (slot: kTop, box: Rect.fromLTWH(20, _collar, 605, 734), add: Offset(322, 420)),
  (slot: kBottom, box: Rect.fromLTWH(145, 830, 355, 790), add: Offset(322, 1200)),
  (slot: kWatch, box: Rect.fromLTWH(505, 800, 140, 230), add: Offset(560, 925)),
  (slot: kSocks, box: Rect.fromLTWH(130, 1620, 385, 195), add: Offset(80, 1660)),
  (slot: kShoes, box: Rect.fromLTWH(60, 1815, 525, 155), add: Offset(322, 1880)),
];

/// The whole outfit, as large as its box allows.
class OutfitFigure extends StatelessWidget {
  const OutfitFigure({super.key, required this.look, this.onTap, this.onAdd, this.dark = false});

  final Look look;

  /// Called with the slot of the piece that was tapped; null while nothing can be changed.
  final ValueChanged<String>? onTap;

  /// Called with the slot of an empty place; null = empty places show nothing.
  final ValueChanged<String>? onAdd;
  final bool dark;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const tall = _end - _collar;
        final k = math.min(box.maxWidth / _cw, box.maxHeight / tall);
        Widget at(Rect r, Widget child) => Positioned(left: r.left * k, top: (r.top - _collar) * k, width: r.width * k, height: r.height * k, child: child);
        const spot = 46.0; // an empty place keeps its size, however small the figure
        return Center(
          child: SizedBox(
            width: _cw * k,
            height: tall * k,
            child: Stack(clipBehavior: Clip.none, children: [
              for (final p in _parts)
                if (look[p.slot] case final g?) at(p.box, IgnorePointer(child: _worn(context, g, p.own, p.from))),
              for (final h in _hits)
                if (look[h.slot] case final g?)
                  at(h.box, _hit(h.slot, g))
                else if (onAdd case final add?)
                  Positioned(
                    left: h.add.dx * k - spot / 2,
                    top: (h.add.dy - _collar) * k - spot / 2,
                    width: spot,
                    child: _AddPlace(slot: h.slot, dark: dark, onAdd: () => add(h.slot), size: spot),
                  ),
            ]),
          ),
        );
      });

  Widget _hit(String slot, RailGarment g) => Semantics(
        button: onTap != null,
        label: onTap == null ? g.name : '${g.name}. Change ${kSlotNames[slot]}',
        excludeSemantics: true,
        onTap: onTap == null ? null : () => onTap!(slot),
        child: MouseRegion(
          cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap == null ? null : () => onTap!(slot)),
        ),
      );

  /// The piece, changing into the next one with a short slide. [at] is where an owner's photo (a plain
  /// rectangle) stands on the canvas, as fractions of it.
  Widget _worn(BuildContext context, RailGarment g, Rect at, Offset from) => AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        // the old piece stays solid while the new one comes in, then fades: a different shape (shorts for
        // jeans, a tee for a shirt) never vanishes in one frame
        switchOutCurve: const Interval(0, 0.5),
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(position: Tween(begin: from, end: Offset.zero).animate(a), child: child),
        ),
        child: SizedBox.expand(key: ValueKey(g.id), child: WornPhoto(g, at: at, onBody: true)),
      );
}

/// One piece without its hanger, filling its box.
class WornPhoto extends StatelessWidget {
  const WornPhoto(this.piece, {super.key, this.at, this.fit = BoxFit.contain, this.onBody = false, this.cacheWidth});

  final RailGarment piece;
  final Rect? at;
  final BoxFit fit;

  /// As the figure wears it, not as the piece alone.
  final bool onBody;

  /// Decode a built-in picture at this many pixels wide (a small tile need not hold a 645 px picture).
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    if (!isOwnPhoto(piece.image)) {
      return Image(
        image: ResizeImage.resizeIfNeeded(cacheWidth, null, imageOf(onBody ? bodyImage(piece.image) : wornImage(piece.image))),
        fit: fit,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, __, ___) => photo(piece.image), // no worn picture: the hanging one
      );
    }
    final cut = piece.cutout;
    final image =
        Image(image: imageOf(piece.image), fit: cut ? fit : BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox.shrink());
    final a = at;
    if (a == null) return cut ? image : ClipRRect(borderRadius: BorderRadius.circular(8), child: image);
    return LayoutBuilder(
      builder: (_, box) => Stack(children: [
        Positioned(
          left: a.left * box.maxWidth,
          top: a.top * box.maxHeight,
          width: a.width * box.maxWidth,
          height: a.height * box.maxHeight,
          child: cut ? image : ClipRRect(borderRadius: BorderRadius.circular(box.maxWidth * 0.05), child: image),
        ),
      ]),
    );
  }
}

/// A place the closet has nothing for: it stays, and offers to add one.
class _AddPlace extends StatelessWidget {
  const _AddPlace({required this.slot, required this.dark, required this.onAdd, required this.size});

  final String slot;
  final bool dark;
  final VoidCallback onAdd;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ink = inkOn(dark);
    return GlassButton(
      label: 'Add ${kSlotNames[slot]}',
      onTap: onAdd,
      dark: dark,
      radius: size / 2,
      child: SizedBox.square(dimension: size, child: Icon(Icons.add_rounded, size: size * 0.42, color: ink.withValues(alpha: 0.7))),
    );
  }
}

/// Takes all the height there is, and asks for [min] when a scroll view wants to know how much that is:
/// a page built on it fills the screen exactly, and scrolls only when it truly can't fit.
class AtLeast extends SingleChildLayoutDelegate {
  const AtLeast(this.min);
  final double min;

  @override
  Size getSize(BoxConstraints constraints) =>
      Size(constraints.maxWidth.isFinite ? constraints.maxWidth : 0, constraints.maxHeight.isFinite ? constraints.maxHeight : min);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.hasBoundedHeight ? BoxConstraints.tight(constraints.biggest) : constraints;

  @override
  bool shouldRelayout(AtLeast oldDelegate) => oldDelegate.min != min;
}

/// "MAKE / TUESDAY / YOURS", big and faint, as wide as its box.
class DayHeadline extends StatelessWidget {
  const DayHeadline(this.day, {super.key, required this.ink, this.words});

  final DateTime day;
  final Color ink;

  /// Other words in its place ("YOUR / FIRST / LOOK").
  final String? words;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: FittedBox(
          child: Text(
            words ?? headlineFor(day),
            textAlign: TextAlign.center,
            textScaler: TextScaler.noScaling, // it is sized by its box
            style: headlineStyle.copyWith(color: ink.withValues(alpha: 0.085)),
          ),
        ),
      );
}

const headlineStyle = TextStyle(fontSize: 100, height: 1, fontWeight: FontWeight.w900, letterSpacing: -1);
const kWeekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const kMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String weekday(DateTime d) => kWeekdays[d.weekday - 1];
String headlineFor(DateTime d) => 'MAKE\n${weekday(d).toUpperCase()}\nYOURS';

/// The look in one line, for the shared text: "Piqué polo · Forest, Chinos · Khaki …".
String lookInWords(Look look) => [
      for (final s in kSlots)
        if (look[s] case final g?) g.name.replaceAll(' · ', ', ')
    ].join(' + ');

/// A 1080 x 1350 picture of the look on its sky, as PNG bytes.
Future<Uint8List> lookPicture(BuildContext context,
    {required Look look, required DateTime day, required Sky sky, required bool isDay, required String caption}) async {
  final at = createLocalImageConfiguration(context);
  final images = <String, ui.Image?>{
    for (final e in look.entries) e.key: await loadedImage(imageOf(bodyImage(e.value.image)).resolve(at)),
  };
  const size = Size(1080, 1350);
  final rec = ui.PictureRecorder(), canvas = Canvas(rec), tone = skyLook(sky, isDay);
  SkyPainter(sky, isDay, ValueNotifier(3), flash: false).paint(canvas, size);

  void text(String s, TextStyle style, Offset centre, double maxWidth) {
    final tp = TextPainter(text: TextSpan(text: s, style: style), textAlign: TextAlign.center, textDirection: TextDirection.ltr)..layout(maxWidth: maxWidth);
    tp.paint(canvas, centre - Offset(tp.width / 2, tp.height / 2));
  }

  text(headlineFor(day), headlineStyle.copyWith(fontSize: 210, color: tone.ink.withValues(alpha: 0.085)), const Offset(540, 640), 1080);
  void draw(ui.Image? img, Rect to, {bool own = false}) {
    if (img == null) return;
    if (own) canvas.saveLayer(null, Paint());
    if (own) canvas.clipRRect(RRect.fromRectAndRadius(to, const Radius.circular(24)));
    paintImage(canvas: canvas, rect: to, image: img, fit: own ? BoxFit.cover : BoxFit.contain, filterQuality: FilterQuality.medium);
    if (own) canvas.restore();
  }

  const k = 0.58, left = 540 - _cw * k / 2, top = 110.0;
  Rect on(Rect r) => Rect.fromLTRB(left + r.left * k, top + (r.top - _collar) * k, left + r.right * k, top + (r.bottom - _collar) * k);
  for (final p in _parts) {
    final g = look[p.slot], b = p.box, o = p.own;
    if (g == null) continue;
    final own = isOwnPhoto(g.image);
    final to = own ? Rect.fromLTRB(b.left + o.left * b.width, b.top + o.top * b.height, b.left + o.right * b.width, b.top + o.bottom * b.height) : b;
    draw(images[p.slot], on(to), own: own && !g.cutout);
  }
  text(caption, TextStyle(fontSize: 38, fontWeight: FontWeight.w600, color: tone.ink), const Offset(540, 1275), 980);
  final image = await rec.endRecording().toImage(size.width.round(), size.height.round());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

/// The picture, decoded; null when it will not load.
Future<ui.Image?> loadedImage(ImageStream stream) {
  final done = Completer<ui.Image?>();
  late final ImageStreamListener listener;
  void finish(ui.Image? i) {
    if (done.isCompleted) return;
    stream.removeListener(listener);
    done.complete(i);
  }

  listener = ImageStreamListener((info, _) => finish(info.image), onError: (_, __) => finish(null));
  stream.addListener(listener);
  return done.future;
}
