// The Ambara mark: cloth draped over a hanger. Same path as web/scripts/draw-logo.mjs (MARK, on a 64-unit square),
// web/components/closet/logo.tsx and the launcher's res/drawable/ic_launcher_foreground.xml: change all four together.

import 'package:flutter/material.dart';

/// The mark on its tile, as the launcher icon draws it; ink and paper follow the theme (black tile by day, white by night).
class AmbaraTile extends StatelessWidget {
  const AmbaraTile({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return CustomPaint(size: Size.square(size), painter: _Mark(cs.onSurface, cs.surface));
  }
}

class _Mark extends CustomPainter {
  const _Mark(this.ink, this.paper);

  final Color ink, paper;

  static final _path = Path()
    ..moveTo(27, 13)
    ..arcToPoint(const Offset(32, 18), radius: const Radius.circular(5), largeArc: true)
    ..lineTo(32, 21)
    ..moveTo(32, 21)
    ..lineTo(13, 36)
    ..lineTo(51, 36)
    ..close()
    ..moveTo(19, 36)
    ..quadraticBezierTo(17.5, 43, 15, 50)
    ..quadraticBezierTo(23.5, 54, 32, 50)
    ..quadraticBezierTo(40.5, 46, 49, 50)
    ..quadraticBezierTo(46.5, 43, 45, 36);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 64, 64), const Radius.circular(15)), Paint()..color = ink);
    canvas.translate(0, 2);
    canvas.drawPath(
        _path,
        Paint()
          ..color = paper
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_Mark old) => old.ink != ink || old.paper != paper;
}
