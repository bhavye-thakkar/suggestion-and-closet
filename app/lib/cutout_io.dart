// The cut-out on real photos: read a photo small for the mask (cutout.dart) and at full size for the
// result, and save the piece without its background as a PNG beside the other photos.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show MethodChannel, rootBundle;

import 'closet_store.dart';
import 'cutout.dart';
import 'garment.dart';
import 'studio.dart';
import 'stylist.dart' show kBottom, kTop;

/// The photo decoded with its long side at most [side] pixels (null: full size).
Future<ui.Image> decodePhoto(String url, {int? side}) async {
  final bytes = kIsWeb || url.startsWith('blob:') || url.startsWith('http') ? await _fetch(url) : await File(url).readAsBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final desc = await ui.ImageDescriptor.encoded(buffer);
  final k = side == null ? 1.0 : math.min(1.0, side / math.max(desc.width, desc.height));
  final codec = await desc.instantiateCodec(targetWidth: math.max(1, (desc.width * k).round()), targetHeight: math.max(1, (desc.height * k).round()));
  final frame = await codec.getNextFrame();
  codec.dispose();
  desc.dispose();
  buffer.dispose();
  return frame.image;
}

Future<Uint8List> _fetch(String url) async {
  final stream = NetworkImage(url).resolve(ImageConfiguration.empty);
  final done = Completer<Uint8List>();
  // ponytail: the web build only ever holds blob: photos of this visit; read them back through the image cache
  late final ImageStreamListener l;
  l = ImageStreamListener((info, _) async {
    stream.removeListener(l);
    final data = await info.image.toByteData(format: ui.ImageByteFormat.png);
    done.complete(data!.buffer.asUint8List());
  }, onError: (e, _) {
    stream.removeListener(l);
    done.completeError(e);
  });
  stream.addListener(l);
  return done.future;
}

/// Straight RGBA pixels of an image.
Future<Pix> pixelsOf(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  return Pix(image.width, image.height, data!.buffer.asUint8List());
}

/// What the first look at a photo finds, worked out off the screen's thread.
/// [exposure]: how much the photo is brightened, in hundredths (exposureOf). [classes]: what the clothes
/// model saw; [subject]: the object model's mask; both for taps later (null when it did not run).
typedef FirstLook = ({Mask mask, bool found, String colour, String pattern, int exposure, Classes? classes, Mask? subject});

FirstLook _firstLook((Pix, Classes?, Mask?, int?) job) {
  final (p, cls, subject, aim) = job;
  final a = autoMask(p, cls, subject, aim), read = readPiece(p, a.mask);
  return (mask: a.mask, found: a.found, colour: read.colour, pattern: read.pattern, exposure: exposureOf(p), classes: cls, subject: subject);
}

/// How far down the clothes or object the first look aims, in percent: a top high up, trousers low.
int aimFor(String category) => category == kTop ? 30 : category == kBottom ? 65 : 50;

// ---- the models ---------------------------------------------------------------------------------
// On the phone, over the 'closet/vision' channel (MainActivity.kt): MediaPipe's multiclass selfie segmenter
// (what each pixel of a person is), and for a photo with no person two object models, MagicTouch
// (MediaPipe, as the website) and ML Kit's subject segmentation (Android's own). Nothing leaves the phone.

const _vision = MethodChannel('closet/vision');

/// What [method] says of [p], a byte a pixel at [p]'s size; null when it can't run here (a desktop test, the
/// web build, a phone without it): then the colours decide.
/// [at]: the pixel the object models look at (null: the middle).
Future<Uint8List?> _ask(String method, Pix p, [(int, int)? at]) async {
  if (kIsWeb) return null;
  try {
    final out = await _vision.invokeMethod<Uint8List>(method, {
      'rgba': p.rgba,
      'w': p.w,
      'h': p.h,
      if (at != null) ...{'x': (at.$1 + 0.5) / p.w, 'y': (at.$2 + 0.5) / p.h},
    });
    return out != null && out.length == p.w * p.h ? out : null;
  } catch (_) {
    return null;
  }
}

/// What the clothes model says of every pixel of [p] (cutout.dart's Classes).
Future<Classes?> classesOf(Pix p) => _ask('classes', p);

/// The object at the middle of [p], or at the pixel [at], 1 where it is, from both object models (bothOf).
Future<Mask?> subjectOf(Pix p, {(int, int)? at}) async => bothOf(await _ask('subject', p, at), await _ask('subjectKit', p, at));

/// MagicTouch's mask trimmed to ML Kit's where the two agree (they share at least 70% of what either holds:
/// each trims the other's stray edge); MagicTouch's alone where they don't, as the website has it; or
/// whichever answered.
Mask? bothOf(Mask? magic, Mask? kit) {
  if (magic == null || kit == null) return magic ?? kit;
  var both = 0, either = 0;
  for (var k = 0; k < magic.length; k++) {
    both += magic[k] & kit[k];
    either += magic[k] | kit[k];
  }
  if (both == 0 || both * 10 < either * 7) return magic;
  return Uint8List.fromList([for (var k = 0; k < magic.length; k++) magic[k] & kit[k]]);
}

/// Draws the photo [exposure] hundredths as bright (a dim room's photo comes up to studio light).
Paint exposed(int exposure) {
  final g = exposure / 100;
  return Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = exposure <= 100 ? null : ColorFilter.matrix([g, 0, 0, 0, 0, 0, g, 0, 0, 0, 0, 0, g, 0, 0, 0, 0, 0, 1, 0]);
}

/// The first look at a photo: the clothes model, and with no person in it the object model, then the
/// cut-out rules looking [aim] percent down (aimFor) in a background isolate.
Future<FirstLook> firstLook(Pix p, {int? aim}) async {
  if (alreadyCut(p) != null) return compute(_firstLook, (p, null, null, aim)); // cut out already: no models
  final cls = await classesOf(p);
  final subject = cls != null && hasPerson(cls) ? null : await subjectOf(p);
  return compute(_firstLook, (p, cls, subject, aim));
}

/// What [job]'s mask reads as (readPiece); null when it keeps nothing, so the colour and pattern stay.
({String colour, String pattern})? _readLook((Pix, Mask) job) => maskArea(job.$2) == 0 ? null : readPiece(job.$1, job.$2);

/// readPiece in a background isolate, as [firstLook]: tens of milliseconds of the phone's time a photo.
Future<({String colour, String pattern})?> readLook(Pix p, Mask m) => compute(_readLook, (p, m));

(Mask, ({String colour, String pattern})?) _tapLook((Pix, int, int, Classes?, Mask?) job) {
  final (p, x, y, cls, subject) = job;
  final m = tapMask(p, x, y, cls, subject);
  return (m, _readLook((p, m)));
}

/// A tap on the piece at ([x], [y]): tapMask and what it reads as, in a background isolate, as [firstLook]
/// (the whole cut-out again, a few hundred milliseconds on the phone).
Future<(Mask, ({String colour, String pattern})?)> tapLook(Pix p, int x, int y, [Classes? cls, Mask? subject]) =>
    compute(_tapLook, (p, x, y, cls, subject));

/// What a touch and hold lifts: a piece and what it reads as, as [tapLook] gives.
typedef Lifted = (Mask, ({String colour, String pattern})?);

Lifted? _liftLook((Pix, int, int, Classes?, Mask?) job) {
  if (!liftable(job.$1, job.$2, job.$3, job.$4, job.$5)) return null;
  final got = _tapLook(job);
  return got.$2 == null ? null : got; // it kept nothing
}

/// A touch and hold at ([x], [y]): the tap's own path (tapMask), but only where a model sees a thing. First with
/// what the first look saw ([cls], [subject]: the object at the photo's middle), then with the object models
/// pointed at the finger. Null when they see nothing there, or the clothes model sees skin or hair.
Future<Lifted?> liftLook(Pix p, int x, int y, [Classes? cls, Mask? subject]) async {
  if (await compute(_liftLook, (p, x, y, cls, subject)) case final got?) return got;
  final seen = cls == null ? 0 : cls[y * p.w + x];
  if (seen >= 1 && seen <= 3 && hasPerson(cls!)) return null;
  final there = await subjectOf(p, at: (x, y));
  return there == null ? null : compute(_liftLook, (p, x, y, null, there));
}

/// How far [glowOf]'s picture reaches past the mask on every side, in the mask's own pixels.
const kGlow = 12;

/// The lifted piece's soft outline: its shape ([mask], maskImage) spread and blurred in [colour], under the piece.
/// Drawn once into a picture and reused (ADR-24).
ui.Image glowOf(ui.Image mask, Color colour) {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawImage(
      mask,
      Offset(kGlow.toDouble(), kGlow.toDouble()),
      Paint()
        ..colorFilter = ColorFilter.mode(colour, BlendMode.srcIn)
        ..imageFilter = ui.ImageFilter.compose(outer: ui.ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5), inner: ui.ImageFilter.dilate(radiusX: 3, radiusY: 3)));
  final picture = rec.endRecording(), image = picture.toImageSync(mask.width + 2 * kGlow, mask.height + 2 * kGlow);
  picture.dispose();
  return image;
}

/// The mask as a picture with a soft edge just inside it (softAlpha), drawn over the photo with dstIn:
/// clean edges, no halo of background. [soft] false: the hard edge, cheap enough for every move of a brush.
Future<ui.Image> maskImage(Mask m, int w, int h, {bool soft = true}) {
  final rgba = Uint8List(w * h * 4), a = soft ? softAlpha(m, w, h) : null;
  for (var k = 0; k < m.length; k++) {
    final v = a == null ? (m[k] == 0 ? 0 : 255) : a[k];
    if (v == 0) continue;
    final i = k * 4;
    rgba[i] = rgba[i + 1] = rgba[i + 2] = 255;
    rgba[i + 3] = v;
  }
  return imageFrom(Pix(w, h, rgba));
}

/// The pixels of [p] (premultiplied) as a picture.
Future<ui.Image> imageFrom(Pix p) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(p.rgba, p.w, p.h, ui.PixelFormat.rgba8888, done.complete);
  return done.future;
}

/// Where a cut-out is cropped: round the piece in [m] with a little air, in fractions of the photo.
Rect cropOf(Mask m, int mw, int mh) {
  final box = maskBox(m, mw, mh) ?? (0, 0, mw, mh);
  final pad = math.max(box.$3 - box.$1, box.$4 - box.$2) * 0.04;
  return Rect.fromLTRB(
      math.max(0, (box.$1 - pad) / mw), math.max(0, (box.$2 - pad) / mh), math.min(1, (box.$3 + pad) / mw), math.min(1, (box.$4 + pad) / mh));
}

/// The full photo with only the piece left, cropped round it with a little air, [exposure] hundredths as
/// bright: PNG bytes. [crop] (fractions of the photo): a crop it shares with the piece's other views, so they keep one
/// scale; [mirror]: turned left to right.
Future<Uint8List> cutoutPng(ui.Image photo, Mask m, int mw, int mh, {int exposure = 100, Rect? crop, bool mirror = false}) async {
  final part = crop ?? cropOf(m, mw, mh);
  crop = Rect.fromLTRB(part.left * photo.width, part.top * photo.height, part.right * photo.width, part.bottom * photo.height);
  final alpha = await maskImage(m, mw, mh);
  final rec = ui.PictureRecorder(), canvas = Canvas(rec), out = Offset.zero & crop.size;
  if (mirror) {
    canvas.translate(crop.width, 0);
    canvas.scale(-1, 1);
  }
  canvas.saveLayer(out, Paint());
  canvas.translate(-crop.left, -crop.top);
  final whole = Offset.zero & Size(photo.width.toDouble(), photo.height.toDouble());
  canvas.drawImageRect(photo, whole, whole, exposed(exposure));
  // the small mask, stretched smoothly over the photo: soft, not stair-stepped, edges
  canvas.drawImageRect(
      alpha,
      Rect.fromLTWH(0, 0, mw.toDouble(), mh.toDouble()),
      whole,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..filterQuality = FilterQuality.medium);
  canvas.restore();
  final image = await rec.endRecording().toImage(crop.width.round(), crop.height.round());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  alpha.dispose();
  return png!.buffer.asUint8List();
}

// ---- the studio look (studio.dart) ----------------------------------------------------------------

/// A cut-out as the studio needs it: its photo, its mask and what the clothes model saw.
typedef Shot = ({ui.Image full, Mask m, int w, int h, Classes? cls});

/// The picture in [bytes], at its own size.
Future<ui.Image> pictureOf(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes), frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// The template for a piece of [type] called [name]: a bottom's by its [fit], a top's by its photo; null: its photo hangs.
String? templateFor(String? type, String name, Shot s, [String? fit]) =>
    kTypes[kBottom]!.contains(type) ? legsCut(type, name, fit) : studioCut(type, name, s.m, s.w, s.h, s.cls);

/// The closet's own piece [cut] seen from [face], plain and grey.
Future<Pix> templateOf(String cut, Face face) async {
  final data = await rootBundle.load('assets/studio/$cut-${face.name}.webp');
  final image = await pictureOf(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)), p = await pixelsOf(image);
  image.dispose();
  return p;
}

Pix? _studio((Pix, String, Face, Pix, Mask, int, int, Classes?, int, bool) job) {
  final (t, cut, view, p, m, w, h, cls, exposure, own) = job;
  final made = studio(t, cut, view, p, m, w, h, cls: cls, exposure: exposure, own: own);
  if (made == null) return null;
  final px = made.rgba; // a picture is made from premultiplied pixels
  for (var i = 0; i < px.length; i += 4) {
    final a = px[i + 3];
    if (a == 255 || a == 0) continue;
    for (var c = i; c < i + 3; c++) {
      px[c] = (px[c] * a + 127) ~/ 255;
    }
  }
  return made;
}

/// A new top or bottom of [type], called [name], as the closet's own look, seen from each of [faces]: PNG bytes. Null when the
/// closet has none like it or the photo says too little: then its photo hangs. [back]: a photo of its back, for what is
/// printed there (a top's only: a bottom's is only another light on the same cloth). [exposure] as cutoutPng's. Worked out in background isolates.
Future<List<Uint8List>?> studioPngs(String? type, String name, Shot front,
    {Shot? back, String? fit, int exposure = 100, List<Face> faces = Face.values}) async {
  final cut = templateFor(type, name, front, fit), out = <Uint8List>[];
  if (cut == null) return null;
  final photo = await pixelsOf(front.full);
  for (final face in faces) {
    final its = face == Face.back && !kTypes[kBottom]!.contains(type) ? back : null, shot = its ?? front;
    final made = await compute(_studio, (
      await templateOf(cut, face),
      cut,
      face,
      its == null ? photo : await pixelsOf(its.full),
      shot.m,
      shot.w,
      shot.h,
      shot.cls,
      exposure,
      face == Face.front || its != null,
    ));
    if (made == null) return null;
    final image = await imageFrom(made), png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    out.add(png!.buffer.asUint8List());
  }
  return out;
}

/// Saves a cut-out and returns where it is; on the web, a blob: address for this visit.
Future<String> keepCutout(Uint8List png) async {
  if (kIsWeb) return Uri.dataFromBytes(png, mimeType: 'image/png').toString();
  return keepPhoto(png, '.png', folder: 'cutouts');
}

/// The owner's photo of [g] that a cut-out can be made from, or null.
String? photoOf(RailGarment g) => g.original ?? (isOwnPhoto(g.image) && !g.cutout ? g.image : null);
