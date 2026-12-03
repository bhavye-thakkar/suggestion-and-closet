// A real 360°: a solid body built from a piece's front, back and side pictures, turned and lit on the CPU.
// Seen from the front, the back or a side it is exactly that picture.
// web/components/closet/spin.ts is the same code; test/spin_test.dart and web/scripts/check-spin.mts pin both.
import 'dart:math' as math;
import 'dart:typed_data';

/// Straight RGBA, 4 bytes a pixel.
class Pixels {
  const Pixels(this.w, this.h, this.data);
  final int w, h;
  final Uint8List data;
}

class SpinSource {
  const SpinSource({required this.front, this.back, this.right, this.left, this.round = 2.4, this.sideFlipped = false, this.depth = 0.1, this.hook = false});

  final Pixels front;
  final Pixels? back;

  /// Seen from the piece's right (the viewer's), its front to the left. Used for both sides when there is no [left].
  final Pixels? right;

  /// Seen from its left, when that differs (a shoe's heel).
  final Pixels? left;

  /// How boxy it is seen from above: 2 an ellipse, 6 almost a box.
  final double round;

  /// The side picture has its front to the right instead.
  final bool sideFlipped;

  /// Half its depth, in front-picture widths, when there is no side picture.
  final double depth;

  /// A piece on a hanger: the wire hook at its top is no deeper than it is thick.
  final bool hook;
}

class Spin {
  const Spin(this.w, this.h, this.rows, this.x, this.z, this.rgb, this.facing, this.lit);
  final int w, h;

  /// Row y's points are rows[y] … rows[y + 1] - 1.
  final Uint32List rows;

  /// From the axis, and towards the viewer, in 1/16 px.
  final Int16List x, z;

  /// 0xBBGGRR.
  final Uint32List rgb;

  /// Which way the surface faces (256 to the turn, 0 at the viewer, 64 to the right), and the light already in the picture there.
  final Uint8List facing, lit;
}

int _round(double v) => (v + 0.5).floor();

/// How bright a surface is by the way it faces: a soft light from the upper left, dimmer towards the edges.
final Uint8List _light = Uint8List.fromList([
  for (var i = 0; i < 256; i++)
    _round(255 * (0.72 + 0.2 * math.max(0.0, math.cos(i / 256 * 2 * math.pi + 0.5)) + 0.08 * math.max(0.0, math.cos(i / 256 * 2 * math.pi)))),
]);

const _solid = 110; // alpha from which a pixel belongs to the piece

/// The left and right end of everything solid in a row, or null.
(int, int)? _extent(Pixels p, int y) {
  var a = -1, b = -1;
  for (var x = 0, i = y * p.w * 4 + 3; x < p.w; x++, i += 4) {
    if (p.data[i] < _solid) continue;
    if (a < 0) a = x;
    b = x;
  }
  return a < 0 ? null : (a, b + 1);
}

/// A picture's colour at (u, v) in body pixels, 0xBBGGRR; -1 where it is clear.
int _at(Pixels p, double u, int v, int w, int h) {
  final x = math.min(p.w - 1, math.max(0, (u * (p.w / w)).floor())), y = math.min(p.h - 1, ((v + 0.5) * (p.h / h)).floor());
  final i = (y * p.w + x) * 4;
  return p.data[i + 3] < _solid ? -1 : p.data[i] | (p.data[i + 1] << 8) | (p.data[i + 2] << 16);
}

class _Run {
  _Run(this.a, this.b);
  final int a, b;
  int left = 0;
  double c = 0, r = 0, d = 0;
  bool meets(_Run q) => a < q.b && q.a < b;
}

/// One body at [height] rows.
Spin buildSpin(SpinSource src, [int height = 700]) {
  final front = src.front, back = src.back, right = src.right, left = src.left, round = src.round;
  final w = _round(front.w * (height / front.h)), h = height;
  final cx = w / 2;

  // half its depth and the middle of it, row by row, from the side picture (a shoe: the wider of its two ends)
  final half = Float32List(h)..fillRange(0, h, -1), mid = Float32List(h);
  for (final side in [right, left]) {
    if (side == null) continue;
    for (var y = 0; y < h; y++) {
      final e = _extent(side, math.min(side.h - 1, ((y + 0.5) * (side.h / h)).floor()));
      if (e == null) continue;
      final s = w / side.w, from = e.$1 * s - cx, to = e.$2 * s - cx;
      if ((to - from) / 2 <= half[y]) continue;
      half[y] = (to - from) / 2;
      mid[y] = ((from + to) / 2) * (src.sideFlipped || identical(side, left) ? 1 : -1);
    }
  }
  // it ends as deep as it is a little before its ends (a shirt tail seen from the side is a sliver),
  // and the rows no side picture reaches take the nearest one's
  var first = half.indexWhere((v) => v >= 0), last = half.lastIndexWhere((v) => v >= 0);
  if (first < 0) {
    half.fillRange(0, h, src.depth * w);
    first = 0;
    last = h - 1;
  }
  final end = math.max(first, last - _round(h * 0.03));
  if (left != null) {
    final widest = half.reduce(math.max);
    first = half.indexWhere((v) => v >= widest * 0.45); // not a boot's pull tab
  }
  for (var y = 0; y < h; y++) {
    final from = y < first ? first : (y > end ? end : y);
    half[y] = half[from];
    mid[y] = mid[from];
  }

  // a cut-out's edge wavers by a pixel from row to row: even it out
  final even = math.max(1, _round(h / 200));
  for (final list in [half, mid]) {
    final was = Float32List.fromList(list);
    for (var y = first + even; y <= end - even; y++) {
      var sum = 0.0;
      for (var d = -even; d <= even; d++) {
        sum += was[y + d];
      }
      list[y] = sum / (2 * even + 1);
    }
  }

  // the runs of each row
  final runs = <List<_Run>>[], deep = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    final list = <_Run>[];
    var from = -1;
    for (var x = 0; x <= w; x++) {
      final on = x < w && _at(front, x + 0.5, y, w, h) >= 0;
      if (on && from < 0) {
        from = x;
      } else if (!on && from >= 0) {
        if (x - from > 1) list.add(_Run(from, x));
        from = -1;
      }
    }
    runs.add(list);
  }
  // how many rows each goes on for, and from that its outline seen from above: a run about to end (the corner
  // of a hem, the slant of a cuff) keeps the outline it came from, so ends stay open instead of closing to a point
  for (var y = h - 1; y >= 0; y--) {
    for (final run in runs[y]) {
      var on = 0;
      if (y + 1 < h) {
        for (final q in runs[y + 1]) {
          if (run.meets(q) && q.left > on) on = q.left;
        }
      }
      run.left = on + 1;
    }
  }
  final ending = h * 0.035;
  for (var y = 0; y < h; y++) {
    var widest = 0;
    for (final q in runs[y]) {
      widest = math.max(widest, q.b - q.a);
    }
    for (final run in runs[y]) {
      _Run? over;
      if (run.left < ending && y > 0) {
        for (final q in runs[y - 1]) {
          if (run.meets(q)) {
            over = q;
            break;
          }
        }
      }
      final r = (run.b - run.a) / 2;
      if (over != null && over.r >= r) {
        run
          ..c = over.c
          ..r = over.r
          ..d = over.d;
      } else {
        final wire = src.hook && (y < h * 0.06 || r < w * 0.015);
        run
          ..c = (run.a + run.b) / 2
          ..r = r
          ..d = wire ? math.min(r, w * 0.007) : math.min(half[y] * math.pow(2 * r / widest, 0.6).toDouble(), r * 1.6);
      }
      for (var x = run.a; x < run.b; x++) {
        final t = math.min(1.0, (x + 0.5 - run.c).abs() / run.r);
        deep[y * w + x] = math.max(0.2, run.d * math.pow(1 - math.pow(t, round), 1 / round));
      }
    }
  }
  // smooth downwards, inside the piece only: where a sleeve leaves the body the depth must not jump
  final reach = _round(h / 90), soft = Float32List(w * h);
  for (var pass = 0; pass < 2; pass++) {
    for (var x = 0; x < w; x++) {
      for (var y = 0; y < h; y++) {
        if (!(deep[y * w + x] > 0)) continue;
        var sum = 0.0, n = 0;
        for (var yy = math.max(0, y - reach); yy <= math.min(h - 1, y + reach); yy++) {
          final v = deep[yy * w + x];
          if (!(v > 0)) continue;
          sum += v;
          n++;
        }
        soft[y * w + x] = sum / n;
      }
    }
    deep.setAll(0, soft);
  }

  var room = w * h * 2, n = 0;
  var xs = Int16List(room), zs = Int16List(room), rgb = Uint32List(room), facing = Uint8List(room), lit = Uint8List(room);
  void grow() {
    room *= 2;
    xs = Int16List(room)..setAll(0, xs);
    zs = Int16List(room)..setAll(0, zs);
    rgb = Uint32List(room)..setAll(0, rgb);
    facing = Uint8List(room)..setAll(0, facing);
    lit = Uint8List(room)..setAll(0, lit);
  }

  final rows = Uint32List(h + 1);
  for (var y = 0; y < h; y++) {
    rows[y] = n;
    // a picture is read inside its edges: not from the dark rim of the cut-out
    double inside(double u, double from, double to) {
      final inset = math.min((to - from) / 2 - 0.5, w * 0.006);
      return math.max(from + inset, math.min(to - inset, u));
    }

    (double, double)? ends(Pixels? p) {
      if (p == null) return null;
      final e = _extent(p, math.min(p.h - 1, ((y + 0.5) * (p.h / h)).floor()));
      return e == null ? null : (e.$1 * (w / p.w), e.$2 * (w / p.w));
    }

    final onRight = ends(right), onLeft = ends(left);
    for (final run in runs[y]) {
      final a = run.a, b = run.b, m = mid[y];
      double within(double u) => inside(u, a.toDouble(), b.toDouble());
      // once round: the front from left to right, then the back from right to left
      final count = 2 * (b - a);
      final px = Float64List(count), pz = Float64List(count);
      for (var x = a; x < b; x++) {
        final d = deep[y * w + x];
        px[x - a] = x + 0.5 - cx;
        pz[x - a] = m + d;
        px[count - 1 - (x - a)] = x + 0.5 - cx;
        pz[count - 1 - (x - a)] = m - d;
      }
      for (var i = 0; i < count; i++) {
        final j = (i + 1) % count, dx = px[j] - px[i], dz = pz[j] - pz[i], len = math.sqrt(dx * dx + dz * dz);
        if (len == 0) continue;
        // which way it faces, over a few points so it shades smoothly
        final p = (i - 2 + count) % count, q = (j + 2) % count, tx = px[q] - px[p], tz = pz[q] - pz[p];
        final angle = math.atan2(-tz, tx), nx = math.sin(angle), nz = math.cos(angle);
        final face = _round(angle / (2 * math.pi) * 256) & 255, frontish = nz >= 0;
        final steps = math.max(1, (len / 0.7).ceil());
        final pic = nx < 0 && left != null ? left : right;
        final v = nx.abs(), share = v < 0.5 ? 0.0 : (v > 0.85 ? 1.0 : (v - 0.5) / 0.35);
        for (var s = 0; s < steps; s++) {
          final t = s / steps, x = px[i] + dx * t, z = pz[i] + dz * t;
          var c = frontish || back == null ? _at(front, within(x + cx), y, w, h) : _at(back, w - within(x + cx), y, w, h);
          if (c < 0) c = _at(front, within(x + cx), y, w, h);
          var light = _light[frontish ? face : (face + 128) & 255];
          if (pic != null && share > 0) {
            final ends = identical(pic, left) ? onLeft : onRight, u = identical(pic, left) || src.sideFlipped ? cx + z : cx - z;
            final g = ends == null ? -1 : _at(pic, inside(u, ends.$1, ends.$2), y, w, h);
            if (g >= 0) {
              int mixed(int sh) => _round(((c >> sh) & 255) * (1 - share) + ((g >> sh) & 255) * share);
              c = c < 0 ? g : mixed(0) | (mixed(8) << 8) | (mixed(16) << 16);
              light = _round(light * (1 - share) + _light[(face + (nx > 0 ? -64 : 64) + 256) & 255] * share);
            }
          }
          if (c < 0) continue;
          if (n == room) grow();
          xs[n] = _round(x * 16);
          zs[n] = _round(z * 16);
          rgb[n] = c;
          facing[n] = face;
          lit[n] = light;
          n++;
        }
      }
    }
  }
  rows[h] = n;
  // copies, not views: only what was filled crosses back from the isolate it is built on
  return Spin(w, h, rows, xs.sublist(0, n), zs.sublist(0, n), rgb.sublist(0, n), facing.sublist(0, n), lit.sublist(0, n));
}

/// The body turned [deg] to the right (90 shows its left side), into [out] (w x h, premultiplied 0xAABBGGRR, cleared first).
void drawSpin(Spin s, double deg, Uint32List out) {
  final w = s.w, h = s.h, rows = s.rows, xs = s.x, zs = s.z, rgb = s.rgb, facing = s.facing, lit = s.lit;
  final r = deg * math.pi / 180, cos = math.cos(r) / 16, sin = math.sin(r) / 16, cx = w / 2;
  final turn = _round(deg / 360 * 256);
  final near = Float32List(w);
  out.fillRange(0, w * h, 0);
  for (var y = 0; y < h; y++) {
    near.fillRange(0, w, -1e9);
    final base = y * w, end = rows[y + 1];
    for (var i = rows[y]; i < end; i++) {
      final f = (facing[i] + turn) & 255;
      if (f > 68 && f < 188) continue; // faces away
      final x = xs[i], z = zs[i], to = (x * cos + z * sin + cx).floor(), d = z * cos - x * sin;
      if (to < 0 || to >= w || d <= near[to]) continue;
      near[to] = d;
      var g = (_light[f] << 8) ~/ lit[i]; // the light now, over the light in the picture
      if (g > 294) g = 294;
      final c = rgb[i];
      var red = ((c & 255) * g) >> 8, green = (((c >> 8) & 255) * g) >> 8, blue = (((c >> 16) & 255) * g) >> 8;
      if (red > 255) red = 255;
      if (green > 255) green = 255;
      if (blue > 255) blue = 255;
      out[base + to] = 0xff000000 | (blue << 16) | (green << 8) | red;
    }
  }
  _feather(out, w, h);
}

/// Soften the outline by a pixel: each edge pixel as solid as the 3 x 3 round it.
void _feather(Uint32List out, int w, int h) {
  int solid(int i) => out[i] >>> 24 == 255 ? 1 : 0;
  final at = <int>[], to = <int>[];
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1, i = y * w + 1; x < w - 1; x++, i++) {
      final me = solid(i);
      if (solid(i - 1) == me && solid(i + 1) == me && solid(i - w) == me && solid(i + w) == me) continue;
      final sum =
          4 * me + 2 * (solid(i - 1) + solid(i + 1) + solid(i - w) + solid(i + w)) + solid(i - w - 1) + solid(i - w + 1) + solid(i + w - 1) + solid(i + w + 1);
      final c = out[me == 1 ? i : (solid(i - 1) == 1 ? i - 1 : (solid(i + 1) == 1 ? i + 1 : (solid(i - w) == 1 ? i - w : i + w)))], a = (sum * 255) >> 4;
      at.add(i);
      to.add((a << 24) | ((((c >> 16) & 255) * a ~/ 255) << 16) | ((((c >> 8) & 255) * a ~/ 255) << 8) | ((c & 255) * a ~/ 255));
    }
  }
  for (var k = 0; k < at.length; k++) {
    out[at[k]] = to[k];
  }
}
