// One piece in the closet, and the small drawing helpers every display shares.
import 'dart:io' show File;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'nav.dart' show svgPath;

/// Canvas of the hanging photos and drawings: 200 x 310, hook tip at the top centre.
const double kAspect = 200 / 310;
const double kHookTop = 4 / 310;

/// The kinds of piece each category offers (by category id); the first is the one assumed.
const kTypes = {
  'tees-shirts': ['Shirt', 'T-shirt', 'Polo', 'Henley', 'Sweater', 'Sweatshirt', 'Hoodie', 'Jacket', 'Kurta', 'Top'],
  'bottom-wear': ['Jeans', 'Chinos', 'Trousers', 'Shorts', 'Joggers', 'Cargo pants', 'Skirt', 'Pyjama'],
  'socks': ['Crew socks', 'Ankle socks', 'Wool socks'],
  'shoes': ['Sneakers', 'Running shoes', 'Boots', 'Loafers', 'Formal shoes', 'Sandals', 'Juttis'],
  'watches': ['Analog watch', 'Smartwatch', 'Diver', 'Dress watch', 'Chronograph'],
};

/// A top (worn on a shoulder hanger), by its type.
bool isTopType(String? type) => kTypes['tees-shirts']!.contains(type);

/// Where a piece is: in the closet, worn and waiting (on the chair), in the wash, away, or bought and on its way.
/// An older version, or one that doesn't know a word, reads it as available.
const kStatuses = ['available', 'worn', 'washing', 'unavailable', 'arriving'];

/// [v] as a product page's address a piece may keep: https, with a host and nothing before it, 300 letters at most.
String? httpsLink(Object? v) {
  if (v is! String || v.length > 300 || RegExp(r'[\s"<>\\]').hasMatch(v)) return null;
  final u = Uri.tryParse(v);
  return u != null && u.scheme == 'https' && u.host.contains('.') && u.userInfo.isEmpty ? v : null;
}

/// Occasions offered as tags; the owner can add their own.
const kOccasions = ['Office', 'Weekend', 'Date night', 'Party', 'Special occasion', 'Day', 'Night'];

class RailGarment {
  const RailGarment({
    required this.id,
    required this.name,
    required this.image,
    this.backImage,
    this.sideImage,
    this.description,
    this.tag,
    this.details = const [],
    this.type,
    this.colour,
    this.pattern,
    this.fit,
    this.tags = const [],
    this.status,
    this.cutout = false,
    this.original,
    this.link,
  });

  final String id;
  final String name;

  /// Front: a transparent cut-out (asset path or URL), or the owner's own photo (a file path).
  final String image;
  final String? backImage;

  /// Seen from its side (90°); mirrored, it is the other side (270°).
  final String? sideImage;
  final String? description;

  /// A price typed in an earlier version: carried through the saved closet, shown nowhere.
  final String? tag;
  final List<String> details;

  /// "Shirt", "Jeans"… (see kTypes in add_piece.dart).
  final String? type;

  /// A name from cutout.dart's kColours ("Navy").
  final String? colour;

  /// Solid, Striped, Checked or Printed.
  final String? pattern;

  /// Fitted, Regular, Relaxed or Oversized.
  final String? fit;

  /// Occasions ([kOccasions] and the owner's own).
  final List<String> tags;

  /// One of [kStatuses]; null = available.
  final String? status;

  /// The owner's photo with its background taken away: it hangs and is worn like a built-in piece.
  final bool cutout;

  /// The photo a cut-out was made from, so it can be cut again.
  final String? original;

  /// The store's page for it ([httpsLink]): "View on store", and asking before the same thing is added twice.
  final String? link;

  bool get available => status == null || status == 'available';

  RailGarment copyWith({
    String? name,
    String? image,
    String? backImage,
    String? sideImage,
    String? description,
    List<String>? details,
    String? type,
    String? colour,
    String? pattern,
    String? fit,
    List<String>? tags,
    String? status,
    bool? cutout,
    String? original,
  }) =>
      RailGarment(
        id: id,
        name: name ?? this.name,
        image: image ?? this.image,
        backImage: backImage ?? (image == null ? this.backImage : null),
        sideImage: sideImage ?? (image == null ? this.sideImage : null),
        description: description ?? this.description,
        tag: tag,
        details: details ?? this.details,
        type: type ?? this.type,
        colour: colour ?? this.colour,
        pattern: pattern ?? this.pattern,
        fit: fit ?? this.fit,
        tags: tags ?? this.tags,
        status: status ?? this.status,
        cutout: cutout ?? this.cutout,
        original: original ?? this.original,
        link: link,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'image': image,
        if (backImage != null) 'backImage': backImage,
        if (sideImage != null) 'sideImage': sideImage,
        if (description != null) 'description': description,
        if (tag != null) 'tag': tag,
        if (details.isNotEmpty) 'details': details,
        if (type != null) 'type': type,
        if (colour != null) 'colour': colour,
        if (pattern != null) 'pattern': pattern,
        if (fit != null) 'fit': fit,
        if (tags.isNotEmpty) 'tags': tags,
        if (status != null && status != 'available') 'status': status,
        if (cutout) 'cutout': true,
        if (original != null) 'original': original,
        if (link != null) 'link': link,
      };

  static RailGarment fromJson(Map<String, dynamic> j) => RailGarment(
        id: j['id'] as String,
        name: j['name'] as String,
        image: j['image'] as String,
        backImage: j['backImage'] as String?,
        sideImage: j['sideImage'] as String?,
        description: j['description'] as String?,
        tag: j['tag'] as String?,
        details: [for (final d in (j['details'] as List?) ?? const []) d as String],
        type: j['type'] as String?,
        colour: j['colour'] as String?,
        pattern: j['pattern'] as String?,
        fit: j['fit'] as String?,
        tags: [for (final d in (j['tags'] as List?) ?? const []) d as String],
        status: kStatuses.contains(j['status']) ? j['status'] as String : null,
        cutout: j['cutout'] == true,
        original: j['original'] as String?,
        link: httpsLink(j['link']),
      );
}

/// The owner's own photos are plain pictures, not cut-outs: they hang on a drawn hook.
bool isOwnPhoto(String url) => !url.startsWith('assets/') && !url.startsWith('http');

ImageProvider imageOf(String url) {
  if (url.startsWith('http') || (kIsWeb && isOwnPhoto(url))) return NetworkImage(url); // web photos are blob: URLs
  // Own photos and cut-outs can be 1400 px or more (a pasted one has no cap); nothing shows them larger than
  // the phone's 1080 px width, so decode them no bigger (never upscaled; every user goes through here, so one cache key).
  if (isOwnPhoto(url)) return ResizeImage(FileImage(File(url)), width: 1080, height: 1080, policy: ResizeImagePolicy.fit);
  return AssetImage(url);
}

double rad(double deg) => deg * math.pi / 180;
double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// Which way round a piece is seen: its hanger turns with it.
enum Face { front, back, side }

/// [cutout]: the owner's photo without its background, hung whole: a [top] on a wooden shoulder hanger
/// like the built-in pieces, anything else from the clips. [face]: what the photo shows.
Widget photo(String url,
    {Color? tint,
    BlendMode mode = BlendMode.srcATop,
    bool flip = false,
    Alignment alignment = Alignment.topCenter,
    bool cutout = false,
    bool top = false,
    Face face = Face.front}) {
  final plain = isOwnPhoto(url) && !cutout;
  Widget img = Image(
    image: imageOf(url),
    fit: plain ? BoxFit.cover : BoxFit.contain,
    alignment: plain ? Alignment.center : alignment,
    gaplessPlayback: true,
    filterQuality: FilterQuality.medium,
    color: tint,
    colorBlendMode: mode,
    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
  );
  if (isOwnPhoto(url)) {
    img = cutout && top ? _OnHanger(hanger: mode != BlendMode.srcIn, face: face, child: img) : _OnHook(clip: plain, clips: mode != BlendMode.srcIn, face: face, child: img);
  }
  return flip ? Transform.flip(flipX: true, child: img) : img;
}

/// A photo held by two clips under a wooden bar that hangs from a chrome hook, on the same
/// 200 x 310 canvas as the cut-outs (hook tip at the top centre).
class _OnHook extends StatelessWidget {
  const _OnHook({required this.child, this.clip = true, this.clips = true, this.face = Face.front});
  final Widget child;

  /// A plain photo: its corners rounded.
  final bool clip;

  /// False for the rail's drop shadow: the steel would show in it.
  final bool clips;
  final Face face;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        return Stack(children: [
          Positioned.fill(child: CustomPaint(painter: HookPainter(face))),
          Positioned.fromRect(rect: onHookBox(size), child: clip ? ClipRRect(borderRadius: BorderRadius.circular(size.width * 0.05), child: child) : child),
          if (clips) Positioned.fill(child: CustomPaint(painter: ClipsPainter(face))),
        ]);
      });
}

/// A cut-out top on its wooden hanger, placed as the built-in tops are on their 200 x 310 canvas: the hook
/// at the top, the shoulders about 15% down, the sleeves to the edges.
class _OnHanger extends StatelessWidget {
  const _OnHanger({required this.child, this.hanger = true, this.face = Face.front});
  final Widget child;
  final Face face;

  /// False for the rail's drop shadow (a silhouette of the piece): no hanger in it.
  final bool hanger;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        return Stack(children: [
          if (hanger) Positioned.fill(child: CustomPaint(painter: ShoulderHanger(face))),
          Positioned.fromRect(rect: onHangerBox(size), child: child),
        ]);
      });
}

/// Where a cut-out top hangs on the 200 x 310 canvas: where the studio look's pictures (studio.dart) fill it exactly.
Rect onHangerBox(Size size) => Rect.fromLTRB(0, size.height * 0.112, size.width, size.height * 0.876);

/// The wooden hanger the built-in tops hang on in their pictures, drawn (the site's WoodHanger: the same paths on the same
/// 200 x 310 canvas): a wire hook and pale wood, its arms inside the top. Drawn behind the top, it shows in the collar. From
/// behind its hook opens the other way; from the side both are seen edge on.
class ShoulderHanger extends CustomPainter {
  ShoulderHanger([this.face = Face.front]);
  final Face face;

  static final _wood = svgPath('M100 22.3 C92.4 22.3 88.6 25.8 85.6 31.4 C82.4 37.4 79.6 40 75.2 42 L74.2 49.2 L100 35.4 L125.8 49.2 L124.8 42 C120.4 40 117.6 37.4 114.4 31.4 C111.4 25.8 107.6 22.3 100 22.3 Z');
  static final _hook = svgPath('M90.2 6 C92 2.6 95 0.9 98.8 0.9 C103.6 0.9 106.9 4.4 106.9 8.4 C106.9 14.6 100 15 100 20 L100 23.5');
  static final _edgeHook = svgPath('M95.2 6.6 C96 3 98.4 0.9 100.8 0.9 C103.4 0.9 104.2 4.2 103.2 8.4 C102.2 12.4 100.1 14.8 100.2 23.5');
  static final _edgeWood = RRect.fromRectAndRadius(const Rect.fromLTWH(96.6, 22.3, 7.5, 28), const Radius.circular(1.6));

  @override
  void paint(Canvas canvas, Size size) {
    final side = face == Face.side, hook = side ? _edgeHook : _hook;
    // the colours of the built-in tops' own wood (garments/1485…, 8384…): its light, and the darker rim of its front
    final wood = Paint()
      ..shader = (side
              ? const LinearGradient(colors: [Color(0xFFC8AC9C), Color(0xFFF4CFB2), Color(0xFFF8DBC4), Color(0xFFD9C2B3)], stops: [0, 0.35, 0.65, 1])
              : const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFCF9F72), Color(0xFFDAAD81), Color(0xFFD5A87A)], stops: [0, 0.45, 1]))
          .createShader(side ? _edgeWood.outerRect : _wood.getBounds());
    canvas.save();
    canvas.scale(size.width / 200, size.height / 310);
    if (face == Face.back) {
      canvas.translate(200, 0);
      canvas.scale(-1, 1);
    }
    Paint line(double w, int colour) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = Color(colour);
    canvas.drawPath(hook, line(1.3, 0xFF3A3A3E));
    canvas.drawPath(hook.shift(const Offset(-0.2, 0.1)), line(0.35, 0xFFC4C4CA));
    if (side) {
      canvas.drawRRect(_edgeWood, wood);
    } else {
      canvas.drawPath(_wood, wood);
      canvas.clipPath(_wood);
      canvas.drawPath(_wood, line(0.9, 0x66936B42));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ShoulderHanger oldDelegate) => oldDelegate.face != face;
}

/// Where a photo hangs on the 200 x 310 canvas: where the built-in trousers do (their waist at 168 of 1000, their hems at 940).
Rect onHookBox(Size size) => Rect.fromLTRB(size.width * 0.1, size.height * 0.168, size.width * 0.9, size.height * 0.94);

/// The built-in trousers' hanger (web/scripts/draw-art.mjs; the site's ClipBar, the same shapes on the same 200 x 310
/// canvas): a chrome hook over a straight wooden bar, drawn behind the piece; turned as [ShoulderHanger] is. [ClipsPainter]
/// goes in front of it.
class HookPainter extends CustomPainter {
  HookPainter([this.face = Face.front]);
  final Face face;

  static final _hook = svgPath('M99.85 32.9 L99.85 24.8 C99.85 19.8 106.7 18 106.7 11.8 C106.7 4.3 102.3 0.95 97.4 0.95 C93 0.95 90.2 4 90.2 7.75');

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 310);
    if (face == Face.back) {
      canvas.translate(200, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawPath(
      _hook,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFB3B8BF),
    );
    // from the side, the bar's end
    final bar = face == Face.side
        ? RRect.fromRectAndRadius(const Rect.fromLTWH(93.3, 30.4, 13, 11.8), const Radius.circular(3.7))
        : RRect.fromRectAndRadius(const Rect.fromLTWH(46.5, 31, 107, 10.85), const Radius.circular(5.4));
    canvas.drawRRect(bar.shift(const Offset(0, 1.5)), Paint()..color = const Color(0x2E000000));
    canvas.drawRRect(
      bar,
      Paint()
        ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFECC08A), Color(0xFFCC9659), Color(0xFF93622F)],
            stops: [0, 0.4, 1]).createShader(bar.outerRect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(HookPainter oldDelegate) => oldDelegate.face != face;
}

/// The steel clips over the piece they hold: two, from the side one thin one (the site's Clips).
class ClipsPainter extends CustomPainter {
  ClipsPainter([this.face = Face.front]);
  final Face face;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 200, size.height / 310);
    final side = face == Face.side, w = side ? 3.8 : 11.2; // the two stand alike either side of the middle: no mirror needed
    void box(Rect r, double round, Paint paint) => canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(round)), paint);
    for (final x in side ? const [98.0] : const [61.1, 127.4]) {
      final clip = Rect.fromLTWH(x, 46.5, w, 11.8);
      box(Rect.fromLTWH(x + (w - 3.8) / 2, 41.5, 3.8, 6), 0.9, Paint()..color = const Color(0xFF9EA4AB));
      box(clip.translate(0, 0.8), 2.2, Paint()..color = const Color(0x40000000));
      box(
          clip,
          2.2,
          Paint()
            ..shader = const LinearGradient(
                colors: [Color(0xFF6B7178), Color(0xFFF1F3F5), Color(0xFFAAB0B7), Color(0xFF5A6068)], stops: [0, 0.35, 0.65, 1]).createShader(clip));
      canvas.drawRect(Rect.fromLTWH(x, 54.3, w, 0.7), Paint()..color = const Color(0xB32B3036));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ClipsPainter oldDelegate) => oldDelegate.face != face;
}

/// Decode every face of [pieces] ahead, so turning one never shows a face popping in. The rail never shows
/// backs ([backs] false): decoding them there only filled the image cache (2.6 MB a face).
void precacheFaces(BuildContext context, Iterable<RailGarment> pieces, {bool backs = true}) {
  for (final g in pieces) {
    for (final url in [g.image, if (backs) g.backImage, g.sideImage]) {
      if (url == null) continue;
      precacheImage(imageOf(url), context, onError: (_, __) {});
    }
  }
}

Matrix4 perspective(double deg, [double d = 1100]) => Matrix4.identity()
  ..setEntry(3, 2, 1 / d)
  ..rotateY(rad(deg));

/// Darkening for a face turned [deg] away from a light at the upper left.
double shade(double deg) {
  final r = rad(deg);
  final diffuse = math.max(0.0, math.sin(r) * 0.42 + math.cos(r) * 0.91);
  return 0.66 + 0.34 * diffuse;
}

/// The piece turned to [deg] (0 = front, 90 = its side, 180 = back), drawn from its
/// two to four photos: each face shows near its own angle and cross-fades into the next.
class TurnedPiece extends StatelessWidget {
  const TurnedPiece({super.key, required this.piece, required this.deg, this.alignment = Alignment.topCenter, this.lit = true});

  final RailGarment piece;
  final double deg;
  final Alignment alignment;

  /// Darken faces that turn away from the light.
  final bool lit;

  static double _wrap(double a) => (a + 180) % 360 - 180;

  @override
  Widget build(BuildContext context) {
    final p = piece;
    final a = _wrap(deg);
    final hasSide = p.sideImage != null;
    // (photo, mirrored, centre angle): without side photos the front and back meet at ±90°.
    final faces = <(String, bool, double)>[
      (p.image, false, 0),
      (p.backImage ?? p.image, p.backImage == null, 180),
      if (hasSide) (p.sideImage!, false, 90),
      if (hasSide) (p.sideImage!, true, -90),
    ];
    final reach = hasSide ? 45.0 : 90.0; // half the arc each face owns
    final shown = [
      for (final (url, flip, centre) in faces)
        if (clamp01((reach + 9 - _wrap(a - centre).abs()) / 18) case final o when o > 0) (url, flip, centre, o),
    ]..sort((x, y) => y.$4.compareTo(x.$4));
    final layers = <Widget>[];
    for (final (k, (url, flip, centre, o)) in shown.indexed) {
      final d = _wrap(a - centre);
      final side = centre.abs() == 90;
      layers.add(Opacity(
        // the stronger face stays solid underneath; the other fades over it (no see-through midpoint)
        opacity: k == 0 ? 1 : o,
        child: Transform(
          alignment: Alignment.center,
          transform: perspective(side ? d * 0.5 : d, 1400),
          child: photo(url,
              flip: flip,
              alignment: alignment,
              tint: lit ? Colors.black.withValues(alpha: 1 - shade(d)) : null,
              cutout: p.cutout,
              top: isTopType(p.type),
              // the front mirrored (no back of its own) turns its hanger with it
              face: side ? Face.side : (centre == 180 && !flip ? Face.back : Face.front)),
        ),
      ));
    }
    return Stack(fit: StackFit.expand, children: layers);
  }
}
