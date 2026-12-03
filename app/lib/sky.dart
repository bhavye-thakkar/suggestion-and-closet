// The sky behind Today and Stylist: its colours for the weather, and the rain, snow, sun or stars in it.
// Only falling weather moves; everything else is a still picture (no battery spent on a clear day).
import 'perf.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'nav.dart' show inkOn, kBarGap, kBarHeight;
import 'weather.dart';

class SkyLook {
  const SkyLook(this.colors, {this.dark = false});

  /// Top to bottom.
  final List<Color> colors;

  /// Light text on it.
  final bool dark;

  Color get ink => inkOn(dark);
}

SkyLook skyLook(Sky sky, bool day) => day
    ? switch (sky) {
        Sky.clear => const SkyLook([Color(0xFF7DB7EE), Color(0xFFBBDDF8), Color(0xFFEAF4FC)]),
        Sky.cloudy => const SkyLook([Color(0xFFA6B7CA), Color(0xFFD0DBE6), Color(0xFFECF0F4)]),
        Sky.fog => const SkyLook([Color(0xFFBDC5CC), Color(0xFFDADFE3), Color(0xFFEDEFF0)]),
        Sky.rain => const SkyLook([Color(0xFF8C9BAF), Color(0xFFC1CDDB), Color(0xFFE4E8EE)]),
        Sky.snow => const SkyLook([Color(0xFFB4C6DA), Color(0xFFDCE7F1), Color(0xFFF5F8FB)]),
        Sky.storm => const SkyLook([Color(0xFF262E3C), Color(0xFF414C5E), Color(0xFF5E6A7D)], dark: true),
      }
    : switch (sky) {
        Sky.clear => const SkyLook([Color(0xFF0A1130), Color(0xFF18214D), Color(0xFF333C69)], dark: true),
        Sky.cloudy => const SkyLook([Color(0xFF181E2A), Color(0xFF29323F), Color(0xFF414B5A)], dark: true),
        Sky.fog => const SkyLook([Color(0xFF23282E), Color(0xFF363D44), Color(0xFF4C545C)], dark: true),
        Sky.rain => const SkyLook([Color(0xFF121924), Color(0xFF232D3B), Color(0xFF394554)], dark: true),
        Sky.snow => const SkyLook([Color(0xFF1B2536), Color(0xFF2F3C50), Color(0xFF4A586D)], dark: true),
        Sky.storm => const SkyLook([Color(0xFF0E131C), Color(0xFF1C2431), Color(0xFF303A49)], dark: true),
      };

/// The sky's colour [t] of the way down the screen (the gradient SkyPainter fills it with).
Color skyAt(SkyLook look, double t) {
  final c = look.colors;
  return t < 0.45 ? Color.lerp(c[0], c[1], t / 0.45)! : Color.lerp(c[1], c[2], ((t - 0.45) / 0.55).clamp(0.0, 1.0))!;
}

/// The sky's colours at the floating bar's top and bottom edge, for its glass (SectionBar.ground).
List<Color> skyBehindBar(BuildContext context, SkyLook look) {
  final h = MediaQuery.sizeOf(context).height, bottom = h - math.max(kBarGap, MediaQuery.viewPaddingOf(context).bottom);
  return [skyAt(look, (bottom - kBarHeight) / h), skyAt(look, bottom / h)];
}

class SkyView extends StatefulWidget {
  const SkyView({super.key, required this.sky, required this.day});

  final Sky sky;
  final bool day;

  @override
  State<SkyView> createState() => _SkyViewState();
}

class _SkyViewState extends State<SkyView> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(3);
  late final Ticker _ticker = createTicker((t) => _time.value = 3 + t.inMicroseconds / 1e6);

  void _run() {
    final moves = const {Sky.rain, Sky.storm, Sky.snow}.contains(widget.sky) && !MediaQuery.disableAnimationsOf(context);
    if (moves == _ticker.isActive) return;
    moves ? _ticker.start() : _ticker.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(SkyView old) {
    super.didUpdateWidget(old);
    _run();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: SkyPainter(widget.sky, widget.day, _time,
              flash: !MediaQuery.disableAnimationsOf(context), pixelRatio: MediaQuery.devicePixelRatioOf(context)),
          size: Size.infinite,
        ),
      );
}

class SkyPainter extends CustomPainter {
  SkyPainter(this.sky, this.day, this.time, {this.flash = true, this.pixelRatio}) : super(repaint: time);

  final Sky sky;
  final bool day;

  /// Seconds.
  final ValueNotifier<double> time;

  /// Lightning; off with reduced motion.
  final bool flash;

  /// The screen's: given, the still sky is drawn once into a picture at about this many pixels a dp and reused.
  /// (Not given for the share picture, which is drawn once anyway.)
  final double? pixelRatio;

  // The still sky (gradient, sun, stars, clouds) as pictures: the clouds are wide blurs, and the phone's GPU redraws
  // the whole screen every frame anything on it moves (the bar's droplet, a piece, the rain), ADR-25.
  static final _baked = <(Sky, bool, Size, double), ui.Image>{};

  @override
  void paint(Canvas canvas, Size size) {
    final look = skyLook(sky, day), all = Offset.zero & size, r = pixelRatio;
    if (r != null && !size.isEmpty && perfOn('skybake')) {
      final k = sky == Sky.clear && !day ? r : r / 2; // stars stay sharp; the rest is soft anyway
      final image = _baked[(sky, day, size, k)] ??= _bake(size, k);
      canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), all, Paint()..filterQuality = FilterQuality.low);
    } else {
      _still(canvas, size, look);
    }
    switch (sky) {
      case Sky.clear || Sky.cloudy || Sky.fog:
        break;
      case Sky.snow:
        _snow(canvas, size, look.dark);
      case Sky.rain || Sky.storm:
        _rain(canvas, size, look.dark);
        // a soft double flash every nine seconds
        final t = time.value % 9;
        if (sky == Sky.storm && flash && t < 0.5) {
          canvas.drawRect(all, Paint()..color = Colors.white.withValues(alpha: 0.2 * math.max(0, math.sin(t * 4 * math.pi)) * (1 - t * 2)));
        }
    }
  }

  ui.Image _bake(Size size, double k) {
    if (_baked.length >= 4) {
      for (final i in _baked.values) {
        i.dispose();
      }
      _baked.clear(); // ponytail: Today and Stylist show two skies; this only trims after weather or size changes
    }
    final iw = math.max(1, (size.width * k).round()), ih = math.max(1, (size.height * k).round());
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder)..scale(iw / size.width, ih / size.height);
    _still(canvas, size, skyLook(sky, day));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(iw, ih);
    picture.dispose();
    return image;
  }

  /// Everything that doesn't move: the gradient, and the sun, stars or clouds.
  void _still(Canvas canvas, Size size, SkyLook look) {
    final all = Offset.zero & size;
    canvas.drawRect(
        all,
        Paint()
          ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: look.colors, stops: const [0, 0.45, 1]).createShader(all));
    switch (sky) {
      case Sky.clear:
        day ? _sun(canvas, size) : _stars(canvas, size);
      case Sky.cloudy || Sky.fog:
        if (perfOn('clouds')) _clouds(canvas, size, day ? Colors.white : Colors.black, fog: sky == Sky.fog);
      case Sky.snow || Sky.rain || Sky.storm:
        break;
    }
  }

  void _sun(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.82, size.height * 0.1), r = size.shortestSide * 0.85;
    canvas.drawCircle(c, r, Paint()..shader = ui.Gradient.radial(c, r, const [Color(0xE6FFF6D8), Color(0x66FFF1C4), Color(0x00FFF1C4)], const [0, 0.22, 1]));
  }

  void _stars(Canvas canvas, Size size) {
    final rnd = math.Random(11), p = Paint();
    for (var i = 0; i < 70; i++) {
      p.color = Colors.white.withValues(alpha: 0.25 + rnd.nextDouble() * 0.55);
      canvas.drawCircle(Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height * 0.75), 0.5 + rnd.nextDouble() * 0.9, p);
    }
  }

  void _clouds(Canvas canvas, Size size, Color color, {required bool fog}) {
    final rnd = math.Random(5);
    final p = Paint()..maskFilter = MaskFilter.blur(BlurStyle.normal, size.shortestSide * 0.06);
    for (var i = 0; i < (fog ? 7 : 5); i++) {
      p.color = color.withValues(alpha: (color == Colors.white ? 0.42 : 0.2) * (0.5 + rnd.nextDouble() * 0.5));
      final y = size.height * (fog ? 0.12 + i * 0.13 : 0.04 + rnd.nextDouble() * 0.34);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * rnd.nextDouble(), y),
          width: size.width * (fog ? 1.3 : 0.5 + rnd.nextDouble() * 0.5),
          height: size.shortestSide * (fog ? 0.12 : 0.18),
        ),
        p,
      );
    }
  }

  void _rain(Canvas canvas, Size size, bool dark) {
    // Two sheets, the nearer one longer, faster and darker; each drop falls along its own slanted line.
    for (final (n, len, speed, width, alpha, seed) in const [(46, 13.0, 420.0, 0.9, 0.3, 3), (30, 24.0, 640.0, 1.2, 0.45, 8)]) {
      final rnd = math.Random(seed), pts = Float32List(n * 4), h = size.height + 80;
      const slant = -0.18;
      for (var i = 0; i < n; i++) {
        final x0 = rnd.nextDouble() * (size.width + h * 0.2), y0 = rnd.nextDouble() * h, v = speed * (0.8 + rnd.nextDouble() * 0.4);
        final y = (y0 + time.value * v) % h - 40, l = len * (0.7 + rnd.nextDouble() * 0.6);
        final x = x0 + y * slant;
        pts[i * 4] = x;
        pts[i * 4 + 1] = y;
        pts[i * 4 + 2] = x + l * slant;
        pts[i * 4 + 3] = y + l;
      }
      canvas.drawRawPoints(
        ui.PointMode.lines,
        pts,
        Paint()
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..color = (dark ? const Color(0xFFD5E2F2) : const Color(0xFF4A5A6E)).withValues(alpha: alpha),
      );
    }
  }

  void _snow(Canvas canvas, Size size, bool dark) {
    for (final (n, width, speed, seed) in const [(60, 2.2, 34.0, 2), (34, 3.8, 58.0, 9)]) {
      final rnd = math.Random(seed), pts = Float32List(n * 2), h = size.height + 20;
      for (var i = 0; i < n; i++) {
        final x0 = rnd.nextDouble() * size.width, y0 = rnd.nextDouble() * h, sway = rnd.nextDouble() * 6.28;
        final y = (y0 + time.value * speed * (0.7 + rnd.nextDouble() * 0.6)) % h - 10;
        pts[i * 2] = x0 + math.sin(y * 0.02 + sway) * 14;
        pts[i * 2 + 1] = y;
      }
      canvas.drawRawPoints(
        ui.PointMode.points,
        pts,
        Paint()
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: dark ? 0.75 : 0.95),
      );
    }
  }

  @override
  bool shouldRepaint(SkyPainter oldDelegate) =>
      oldDelegate.sky != sky || oldDelegate.day != day || oldDelegate.flash != flash || oldDelegate.pixelRatio != pixelRatio;
}

/// A small weather glyph for a line of text.
IconData skyIcon(int code, {bool day = true}) => switch (skyOf(code)) {
      Sky.clear => day ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
      Sky.cloudy => code == 2 && day ? Icons.wb_cloudy_outlined : Icons.cloud_outlined,
      Sky.fog => Icons.foggy,
      Sky.rain => Icons.water_drop_outlined,
      Sky.snow => Icons.ac_unit_rounded,
      Sky.storm => Icons.thunderstorm_outlined,
    };
