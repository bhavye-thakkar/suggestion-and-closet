// The pictures a piece's 360° is built from, the body built from them, and the widget that shows it turned.
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'garment.dart';
import 'outfit.dart' show loadedImage;
import 'perf.dart';
import 'spin.dart';

typedef _Pictures = ({String front, String? back, String? right, String? left, int w, int h, double round, double depth, bool flipped, bool hook});

final _off = RegExp(r'^assets/art/(shoe|watch)-(.+)-hang-front\.webp$');

/// Shoes and watches come off their hanger for it.
bool standsAlone(RailGarment g) => _off.hasMatch(g.image);

/// A shoe: wider than it is tall.
bool liesAlong(RailGarment g) => _off.firstMatch(g.image)?[1] == 'shoe';

_Pictures _pictures(RailGarment g) {
  if (_off.firstMatch(g.image) case final m?) {
    String at(String view) => 'assets/art/${m[1]}-${m[2]}-$view.webp';
    return m[1] == 'shoe'
        ? (front: at('front'), back: at('back'), right: at('side'), left: at('side2'), w: 768, h: 480, round: 3.2, depth: 0.1, flipped: false, hook: false)
        : (front: at('front'), back: at('back'), right: at('side'), left: null, w: 350, h: 700, round: 6, depth: 0.1, flipped: false, hook: false);
  }
  // the drawn trousers' side has its front to the right; the photographed tops' to the left
  if (g.sideImage case final side?) {
    return (
      front: g.image,
      back: g.backImage,
      right: side,
      left: null,
      w: 451,
      h: 700,
      round: 2.4,
      depth: 0.1,
      flipped: g.image.startsWith('assets/art/'),
      hook: true
    );
  }
  // the owner's photo: one picture, so a board of it on its hook
  return (front: g.image, back: g.backImage, right: null, left: null, w: 451, h: 700, round: 8, depth: 0.022, flipped: false, hook: true);
}

/// The picture at the body's own size, so nothing is sampled twice.
Future<Pixels?> _pixels(String url, int w, int h, ImageConfiguration at, {bool cutout = false, bool top = false, Face face = Face.front}) async {
  final image = await loadedImage(imageOf(url).resolve(at));
  if (image == null) return null;
  final rec = ui.PictureRecorder(), canvas = Canvas(rec), size = Size(w.toDouble(), h.toDouble());
  if (isOwnPhoto(url) && cutout && top) {
    ShoulderHanger(face).paint(canvas, size);
    paintImage(canvas: canvas, rect: onHangerBox(size), image: image, fit: BoxFit.contain, alignment: Alignment.topCenter, filterQuality: FilterQuality.medium);
  } else if (isOwnPhoto(url)) {
    HookPainter(face).paint(canvas, size);
    final box = onHookBox(size);
    canvas.save();
    if (!cutout) canvas.clipRRect(RRect.fromRectAndRadius(box, Radius.circular(size.width * 0.05)));
    paintImage(
        canvas: canvas,
        rect: box,
        image: image,
        fit: cutout ? BoxFit.contain : BoxFit.cover,
        alignment: cutout ? Alignment.topCenter : Alignment.center, // as photo() crops it, so front and back match the picture
        filterQuality: FilterQuality.medium);
    canvas.restore();
    ClipsPainter(face).paint(canvas, size);
  } else {
    paintImage(canvas: canvas, rect: Offset.zero & size, image: image, fit: BoxFit.contain, filterQuality: FilterQuality.medium);
  }
  final picture = rec.endRecording(), drawn = await picture.toImage(w, h);
  picture.dispose();
  image.dispose(); // the stream gave us our own handle: left open, it kept the decoded picture past the image cache
  final bytes = await drawn.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  drawn.dispose();
  return bytes == null ? null : Pixels(w, h, bytes.buffer.asUint8List());
}

final _bodies = <String, Spin>{}; // the last two (6-8 MB each), so going back and forth on a piece's page is instant

/// Lets the bodies go once a piece's page closes.
void forgetBodies() {
  _bodies.clear();
  _era++; // a body still being built when the page closed is not kept
}

var _era = 0;

/// The piece's body, or null when a picture will not load. Built on its own isolate: it takes a moment.
Future<Spin?> spinBody(BuildContext context, RailGarment g) async {
  if (_bodies[g.image] case final known?) return known;
  final era = _era;
  final config = createLocalImageConfiguration(context), p = _pictures(g);
  Future<Pixels?> get(String? url, [Face face = Face.front]) async =>
      url == null ? null : _pixels(url, p.w, p.h, config, cutout: g.cutout, top: isTopType(g.type), face: face);
  final (front, back, right, left) = await (get(p.front), get(p.back, Face.back), get(p.right, Face.side), get(p.left, Face.side)).wait;
  if (front == null) return null;
  final body = await compute(
    buildSpin,
    SpinSource(front: front, back: back, right: right, left: left, round: p.round, sideFlipped: p.flipped, depth: p.depth, hook: p.hook),
  );
  if (era == _era) {
    _bodies[g.image] = body;
    if (_bodies.length > 2) _bodies.remove(_bodies.keys.first);
  }
  return body;
}

/// [body] turned by [angle] degrees, filling its box. The frames are drawn on a worker isolate (drawSpin took
/// 10-25 ms of every frame on the phone's UI thread); until the first one is there, [placeholder] shows.
class SpinView extends StatefulWidget {
  const SpinView(
      {super.key,
      required this.body,
      required this.angle,
      this.alignment = Alignment.topCenter,
      this.scale = 1,
      this.placeholder,
      this.fade = Duration.zero});

  final Spin body;
  final Animation<double> angle;
  final Alignment alignment;

  /// Of the body only, not of [placeholder] (a shoe off its hanger is drawn larger than the hanging picture).
  final double scale;

  /// Shown until the first frame is there, so the piece never blinks out.
  final Widget? placeholder;

  /// How long [placeholder] takes to fade into the body: zero when they are the same picture.
  final Duration fade;

  @override
  State<SpinView> createState() => _SpinViewState();
}

/// The worker: keeps its own copy of the body and draws each angle it is sent, handing the pixels back without a copy.
void _drawFrames((SendPort, Spin) start) {
  final (out, body) = start;
  final inbox = ReceivePort(), px = Uint32List(body.w * body.h);
  out.send(inbox.sendPort);
  inbox.listen((deg) {
    drawSpin(body, deg as double, px);
    out.send(TransferableTypedData.fromList([px]));
  });
}

class _SpinViewState extends State<SpinView> {
  ui.Image? _image;
  ReceivePort? _inbox;
  Isolate? _worker;
  SendPort? _ask;
  Uint32List? _here; // drawn on this isolate instead: the web has no isolates, or the worker would not start
  bool _asked = false, _showing = false; // one frame asked of the worker; one on its way to the screen
  double? _sent;
  Uint8List? _next; // drawn, waiting for the frame before it to reach the screen

  @override
  void initState() {
    super.initState();
    widget.angle.addListener(_want);
    _start();
  }

  @override
  void didUpdateWidget(SpinView old) {
    super.didUpdateWidget(old);
    if (old.angle != widget.angle) {
      old.angle.removeListener(_want);
      widget.angle.addListener(_want);
    }
    if (old.body != widget.body) {
      _stop();
      _start();
    }
  }

  void _start() {
    final body = widget.body;
    _sent = _next = null;
    _asked = false;
    if (kIsWeb || !perfOn('spinworker')) return _drawHere(body); // (the measuring switch: drawn here, as before)
    final inbox = _inbox = ReceivePort();
    inbox.listen((message) {
      if (message is SendPort) {
        _ask = message;
      } else if (message is TransferableTypedData) {
        _asked = false;
        _next = message.materialize().asUint8List();
        _upload();
      }
      _want(); // the worker draws the next frame while this one goes to the screen
    });
    // ponytail: the body is copied into each new worker (about 7 MB, a few ms on the UI thread, once per piece shown);
    // build it in the worker itself if that ever shows on the phone
    Isolate.spawn(_drawFrames, (inbox.sendPort, body)).then((worker) {
      if (identical(inbox, _inbox)) {
        _worker = worker;
      } else {
        worker.kill(priority: Isolate.immediate); // closed, or another body, while it was starting
      }
    }, onError: (Object _) {
      if (!identical(inbox, _inbox)) return;
      inbox.close();
      _inbox = null;
      _drawHere(body);
    });
  }

  void _drawHere(Spin body) {
    _here = Uint32List(body.w * body.h);
    _want();
  }

  void _stop() {
    _worker?.kill(priority: Isolate.immediate);
    _inbox?.close();
    _worker = _inbox = _ask = _here = null;
  }

  /// Asks for the frame at the angle it is turned to now, unless that one is already on its way.
  void _want() {
    final deg = widget.angle.value % 360;
    if (_asked || deg == _sent) return;
    if (_here case final px?) {
      if (_showing) return; // drawn here, into one buffer: one frame at a time, as before
      _sent = deg;
      drawSpin(widget.body, deg, px);
      _next = px.buffer.asUint8List();
      return _upload();
    }
    final ask = _ask;
    if (ask == null) return; // the worker is still starting; it asks for the first frame itself
    _asked = true;
    _sent = deg;
    ask.send(deg);
  }

  /// The newest frame drawn, to the screen, one at a time (older ones waiting are skipped).
  void _upload() {
    final bytes = _next, body = widget.body;
    if (_showing || bytes == null) return;
    _next = null;
    _showing = true;
    ui.decodeImageFromPixels(bytes, body.w, body.h, ui.PixelFormat.rgba8888, (image) {
      _showing = false;
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
      });
      _upload();
      _want();
    });
  }

  @override
  void dispose() {
    widget.angle.removeListener(_want);
    _stop();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    // the key changes once, from the placeholder to the body: later frames only swap the picture
    return AnimatedSwitcher(
      duration: widget.fade,
      layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
      child: image == null
          ? KeyedSubtree(key: const ValueKey(false), child: widget.placeholder ?? const SizedBox.shrink())
          : Transform.scale(
              key: const ValueKey(true),
              scale: widget.scale,
              child: RawImage(image: image, fit: BoxFit.contain, alignment: widget.alignment, filterQuality: FilterQuality.medium),
            ),
    );
  }
}

/// The ring under a piece: where its front faces.
class SpinRing extends CustomPainter {
  SpinRing(this.angle, this.color) : super(repaint: angle);

  final Animation<double> angle;
  final Color color;

  Float32List? _dots; // its 90 short strokes, worked out once for its size: only the knob moves
  Size? _dotsFor;

  @override
  void paint(Canvas canvas, Size size) {
    final oval = Rect.fromCenter(center: size.center(Offset.zero), width: size.width - 10, height: size.height - 10);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.24);
    if (_dots == null || _dotsFor != size) {
      const dots = 90, sweep = 0.02;
      final a = oval.width / 2, b = oval.height / 2, c = oval.center, list = Float32List(dots * 4);
      for (var i = 0; i < dots; i++) {
        final t = i * 2 * math.pi / dots;
        list
          ..[i * 4] = c.dx + a * math.cos(t)
          ..[i * 4 + 1] = c.dy + b * math.sin(t)
          ..[i * 4 + 2] = c.dx + a * math.cos(t + sweep)
          ..[i * 4 + 3] = c.dy + b * math.sin(t + sweep);
      }
      _dots = list;
      _dotsFor = size;
    }
    canvas.drawRawPoints(ui.PointMode.lines, _dots!, line); // one call, where 90 arcs were drawn one by one
    final r = rad(angle.value);
    canvas.drawCircle(oval.center + Offset(oval.width / 2 * _sin(r), oval.height / 2 * _cos(r)), 4.5, Paint()..color = color);
  }

  static double _sin(double r) => Offset.fromDirection(r).dy;
  static double _cos(double r) => Offset.fromDirection(r).dx;

  @override
  bool shouldRepaint(SpinRing oldDelegate) => oldDelegate.color != color || oldDelegate.angle != angle;
}
