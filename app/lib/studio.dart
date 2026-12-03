// A new top or bottom in the closet's own studio look (ADR-56, ADR-58): its photo gives the colour, the pattern and, on a
// top, the print on the chest; the closet's own pictures give the shape, the light and the three sides (assets/studio: the
// tops baked by web/scripts/studio-templates.py, the bottoms drawn by web/scripts/draw-art.mjs). The website runs the same rules (web/components/closet/studio.ts); both are
// pinned by test/studio_cases.json, so plain + - * / and whole numbers only. Nothing leaves the phone.
import 'dart:math' as math;
import 'dart:typed_data';

import 'cutout.dart';
import 'garment.dart' show Face;

/// A top's studio picture's size: the part of the rail's 645 x 1000 canvas from y 112 that a top can fill. A bottom's is its template's.
const kStudioW = 645, kStudioH = 764;

/// Where a template's sleeve meets its body, going down: [y, x] on its left; the right is the mirror of it. One line fits them all.
const _line = [(0, 0), (95, 60), (105, 95), (145, 125), (180, 133), (300, 127), (500, 112), (kStudioH, 105)];
final Int16List _seam = () {
  final out = Int16List(kStudioH);
  for (var y = 0, i = 0; y < kStudioH; y++) {
    while (_line[i + 1].$1 < y) {
      i++;
    }
    final (y0, x0) = _line[i];
    final (y1, x1) = _line[i + 1];
    out[y] = x0 + (x1 - x0) * (y - y0) ~/ (y1 - y0);
  }
  return out;
}();

/// The first and the last row of [m].
(int, int) _rows(Mask m, int w, int h) {
  var y0 = h, y1 = 0;
  for (var k = 0; k < m.length; k++) {
    if (m[k] == 0) continue;
    y0 = math.min(y0, k ~/ w);
    y1 = k ~/ w;
  }
  return (y0, y1);
}

/// The bare arms beside and below the garment, in hundredths of it: 16 and more on a short sleeve, under 14 on a long one, pushed up or not.
int _bareArms(Mask m, int w, int h, Classes cls) {
  final (y0, y1) = _rows(m, w, h);
  var skin = 0;
  for (var y = y0 + (y1 - y0) * 3 ~/ 10; y < math.min(h, y1 + (y1 - y0) ~/ 4); y++) {
    for (var x = 0; x < w; x++) {
      if (cls[y * w + x] == 2) skin++;
    }
  }
  return skin * 100 ~/ math.max(1, maskArea(m));
}

/// Laid flat or hanging alone: a short sleeve leaves the garment much narrower further down, a long one hangs beside it.
bool _longAlone(Mask m, int w, int h) {
  final (y0, y1) = _rows(m, w, h);
  int span(int from, int to) {
    var a = w, b = 0;
    for (var y = y0 + (y1 - y0) * from ~/ 100; y < y0 + (y1 - y0) * to ~/ 100; y++) {
      for (var x = 0; x < w; x++) {
        if (m[y * w + x] == 0) continue;
        a = math.min(a, x);
        b = math.max(b, x);
      }
    }
    return math.max(1, b - a);
  }

  return span(65, 75) * 100 >= span(5, 45) * 85;
}

/// Whether the sleeves look short: how a new photo of a top is first taken for a T-shirt rather than a shirt.
bool shortSleeves(Mask m, int w, int h, Classes? cls) => cls != null && hasPerson(cls) ? _bareArms(m, w, h, cls) >= 16 : !_longAlone(m, w, h);

final _none = RegExp(r'sleeve-?less|\bvest\b|\btank\b|\bgilet\b', caseSensitive: false),
    _half = RegExp(r'\b(half|short)[\s-]+sleeve', caseSensitive: false),
    _full = RegExp(r'\b(full|long)[\s-]+sleeve', caseSensitive: false);

/// The template for a top of [type], or null when the closet has none like it (a jacket, a kurta, a vest): its photo
/// hangs then. The name's own words about the sleeves count first, then the photo, then what the type usually has.
String? studioCut(String? type, String name, Mask m, int w, int h, [Classes? cls]) {
  if (_none.hasMatch(name)) return null;
  final says = _half.hasMatch(name) ? false : (_full.hasMatch(name) ? true : null);
  final bare = cls != null && hasPerson(cls) ? _bareArms(m, w, h, cls) : (_longAlone(m, w, h) ? 0 : 100);
  bool long(int most) => says ?? bare < most; // a shirt's long sleeves are often rolled up
  return switch (type) {
    'T-shirt' => long(14) ? 'sweatshirt' : 'tee',
    'Polo' => 'polo',
    'Shirt' => long(26) ? 'shirt' : 'shirt-short',
    'Henley' => long(26) ? 'henley' : 'henley-short',
    'Sweater' || 'Sweatshirt' => 'sweatshirt',
    'Hoodie' => 'hoodie',
    _ => null,
  };
}

final _slim = RegExp(r'\b(slim|skinny|tapered)\b', caseSensitive: false),
    _wide = RegExp(r'\b(baggy|wide|loose|relaxed|over-?sized?|balloon|parachute)\b', caseSensitive: false),
    _even = RegExp(r'\b(straight|regular)\b', caseSensitive: false),
    _cargo = RegExp(r'\bcargos?\b', caseSensitive: false);

/// The template for a bottom of [type], or null when the closet has none like it (a skirt). How wide its legs are: its
/// name's own words, else its fit.
String? legsCut(String? type, String name, [String? fit]) {
  final slim = _slim.hasMatch(name), wide = _wide.hasMatch(name), said = slim || wide || _even.hasMatch(name);
  final loose = wide || (!said && (fit == 'Relaxed' || fit == 'Oversized'));
  return switch (type) {
    'Jeans' => loose ? 'jeans-wide' : (slim || (!said && fit == 'Fitted') ? 'jeans-slim' : 'jeans'),
    'Chinos' || 'Trousers' => loose ? 'chinos-wide' : 'chinos',
    'Cargo pants' => loose ? 'cargo-wide' : 'cargo',
    'Joggers' => 'joggers',
    'Pyjama' => 'pyjama',
    'Shorts' => _cargo.hasMatch(name) ? 'shorts-cargo' : 'shorts',
    _ => null,
  };
}

/// What the photo says of the cloth. [on]: the mask ([w] x [h]) pulled in a little, [scale]: photo pixels to one of its;
/// [cx], [cy]: the middle of its top, in photo pixels, [lean]: how far that middle moves for each one down; [k]: photo
/// pixels to one of the template's; [base]: its main colour; [light]: how much brighter it is drawn.
typedef _Cloth = ({Pix p, Mask on, int w, int h, double scale, double cx, double lean, double cy, double k, List<int> base, double light});

_Cloth? _readCloth(Pix p, Mask m, int w, int h, Classes? cls, int exposure, bool legs) {
  final rows = _rows(m, w, h), y0 = rows.$1, tall = rows.$2 + 1 - y0;
  if (tall < 20) return null;
  final ls = <int>[], rs = <int>[], spans = <int>[]; // the longest run of each row from 45% to 90% down
  for (var y = y0 + tall * 45 ~/ 100; y < y0 + tall * 90 ~/ 100; y++) {
    var a = 0, b = 0, first = -1, last = 0;
    for (var x = 0, from = 0; x <= w; x++) {
      if (x < w && m[y * w + x] == 1) {
        if (first < 0) first = x;
        last = x + 1;
        continue;
      }
      if (x - from > b - a) {
        a = from;
        b = x;
      }
      from = x + 1;
    }
    if (b > a) {
      ls.add(a);
      rs.add(b);
      spans.add(last - first);
    }
  }
  if (ls.isEmpty) return null;
  int mid(List<int> v) => (v..sort())[v.length ~/ 2];
  var l = mid(ls).toDouble(), r = mid(rs).toDouble();
  final person = cls != null && hasPerson(cls), bare = person ? _bareArms(m, w, h, cls) : 100;
  // long sleeves hanging against the body: the run is both
  if ((person ? bare < 14 : _longAlone(m, w, h)) && mid(spans) * 100 < (r - l) * 112) {
    final c = (l + r) / 2, half = (r - l) * 0.36;
    l = c - half;
    r = c + half;
  }
  // the neck: skin and hair just over the shoulders, else the middle
  var n = 0, sum = 0;
  if (person) {
    for (var y = math.max(0, y0 - tall ~/ 12); y < y0 + tall ~/ 12; y++) {
      for (var x = 0; x < w; x++) {
        if (cls[y * w + x] != 2 && cls[y * w + x] != 3) continue;
        n++;
        sum += x;
      }
    }
  }
  final bottom = (l + r) / 2, top = n > 20 ? sum / n : bottom, scale = p.w / w;
  // on a body the sides of the flat garment are round the back: what shows is about nine tenths of it
  final k = ((r - l) * scale) / (person ? 350 : 395);
  // the mask pulled in by 2: no halo of what was behind
  final on = Uint8List(m.length);
  for (var y = 2; y < h - 2; y++) {
    for (var x = 2; x < w - 2; x++) {
      final i = y * w + x;
      if (m[i] == 1 && m[i - 2] == 1 && m[i + 2] == 1 && m[i - 2 * w] == 1 && m[i + 2 * w] == 1) on[i] = 1;
    }
  }
  // the main colour: the middle value of the body, then of what is near it a little to the light side; of legs all of
  // them, and more to the light side (one is mostly in the other's shadow)
  final from = legs ? 0 : (l + (r - l) * 0.2).floor(), to = legs ? w.toDouble() : l + (r - l) * 0.8;
  List<int> pick(List<int>? near, int part) {
    final hist = [Int32List(256), Int32List(256), Int32List(256)];
    var count = 0;
    for (var y = y0 + tall ~/ 5; y < y0 + tall * 9 ~/ 10; y++) {
      for (var x = from; x < to; x++) {
        if (x < 0 || x >= w || on[y * w + x] == 0) continue;
        final i = (((y + 0.5) * scale).floor() * p.w + ((x + 0.5) * scale).floor()) * 4;
        if (i + 2 >= p.rgba.length) continue;
        if (near != null &&
            ((p.rgba[i] - near[0]).abs() > 40 || (p.rgba[i + 1] - near[1]).abs() > 40 || (p.rgba[i + 2] - near[2]).abs() > 40)) {
          continue;
        }
        count++;
        for (var a = 0; a < 3; a++) {
          hist[a][p.rgba[i + a]]++;
        }
      }
    }
    int at(Int32List v) {
      var s = 0;
      for (var i = 0; i < 256; i++) {
        s += v[i];
        if (s * 100 > count * part) return i;
      }
      return 0;
    }

    return [for (final v in hist) at(v)];
  }

  return (
    p: p,
    on: on,
    w: w,
    h: h,
    scale: scale,
    cx: top * scale,
    lean: ((bottom - top) * scale) / (tall * scale * 0.67),
    cy: y0 * scale,
    k: k,
    base: pick(pick(null, 50), legs ? 70 : 60),
    light: exposure / 100,
  );
}

/// The photo's colour at ([x], [y]), smoothly; over a template pixel of [k] of its own. Into [out].
void _sample(Pix p, double x, double y, double k, Float64List out) {
  final n = k > 1.3 ? 2 : 1, rgba = p.rgba, d = p.w * 4;
  out[0] = out[1] = out[2] = 0;
  for (var i = 0; i < n * n; i++) {
    final px = math.min(p.w - 1.001, math.max(0.0, x + (n == 1 ? 0 : ((i % 2) - 0.5) * k * 0.5)));
    final py = math.min(p.h - 1.001, math.max(0.0, y + (n == 1 ? 0 : (i ~/ 2 - 0.5) * k * 0.5)));
    final ix = px.floor(), iy = py.floor(), fx = px - ix, fy = py - iy, j = (iy * p.w + ix) * 4;
    for (var c = 0; c < 3; c++) {
      out[c] += (rgba[j + c] * (1 - fx) * (1 - fy) +
              rgba[j + 4 + c] * fx * (1 - fy) +
              rgba[j + d + c] * (1 - fx) * fy +
              rgba[j + d + 4 + c] * fx * fy) /
          (n * n);
    }
  }
}

/// The largest rectangle of clothes in [c].on (x0, y0, x1, y1), left or right of the middle when [split] (a shirt's buttons stay out of it).
(int, int, int, int)? _plainPart(_Cloth c, bool split) {
  final (:on, :w, :h, p: _, :scale, :cx, :lean, :cy, k: _, base: _, light: _) = c;
  final up = Int32List(w), gap = math.max(2, w ~/ 60);
  var best = 0;
  (int, int, int, int)? box;
  for (var y = 0; y < h; y++) {
    final middle = ((cx + lean * (y * scale - cy)) / scale + 0.5).floor(), open = <int>[];
    for (var x = 0; x <= w; x++) {
      if (x < w) up[x] = on[y * w + x] == 1 && !(split && (x - middle).abs() <= gap) ? up[x] + 1 : 0;
      final now = x < w ? up[x] : 0;
      while (open.isNotEmpty && up[open.last] >= now) {
        final tall = up[open.removeLast()], from = open.isNotEmpty ? open.last + 1 : 0;
        if (tall * (x - from) > best) {
          best = tall * (x - from);
          box = (from, y + 1 - tall, x, y + 1);
        }
      }
      if (x < w) open.add(x);
    }
  }
  return best * 20 >= maskArea(on) ? box : null;
}

/// 1: the part's stripes run down, 2: they run across, 0: neither (the colour changes both ways).
int _stripes(_Cloth c, (int, int, int, int) part) {
  final p = c.p, scale = c.scale;
  final x0 = (part.$1 * scale).ceil(), y0 = (part.$2 * scale).ceil(), x1 = (part.$3 * scale).floor(), y1 = (part.$4 * scale).floor();
  final d = math.max(1, (c.k * 2 + 0.5).floor());
  var across = 0, down = 0;
  for (var y = y0; y < y1 - d; y += d) {
    for (var x = x0; x < x1 - d; x += d) {
      final i = (y * p.w + x) * 4, r = i + d * 4, b = i + d * p.w * 4;
      for (var a = 0; a < 3; a++) {
        across += (p.rgba[i + a] - p.rgba[r + a]).abs();
        down += (p.rgba[i + a] - p.rgba[b + a]).abs();
      }
    }
  }
  return across > 3 * down ? 1 : (down > 3 * across ? 2 : 0);
}

/// [v] folded back and forth into [a]..[b], so a pattern goes on past where the photo shows it.
double _fold(double v, double a, double b) {
  final len = b - a, t = (v - a) / (2 * len), f = (t - t.floorToDouble()) * 2 * len;
  return a + (f < len ? f : 2 * len - f);
}

/// Only what is printed or sewn on in [a] (0 to 255 a pixel, how far it is from the cloth's own colour): patches with
/// sharp edges, away from the body's sides (small ones only on the chest: a slit beside an arm is small too); a fold, a
/// light or a shadow is neither.
void _printOnly(Uint8List a, int w, int h, Uint8List edge) {
  // patches within 5 pixels are one print (letters), through a coarse grid
  const reach = 5;
  final gw = w ~/ reach + 1, gh = h ~/ reach + 1, n = gw * gh;
  final seen = Uint8List(n), todo = Int32List(n), cell = Int32List(n), side = Uint8List(n), steep = Int32List(n), rim = Int32List(n);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x, g = y ~/ reach * gw + x ~/ reach;
      if (edge[i] == 1) side[g] = 1;
      if (a[i] < 110) continue;
      cell[g]++;
      if (a[i - 1] < 110 || a[i + 1] < 110 || a[i - w] < 110 || a[i + w] < 110) {
        rim[g]++;
        final low = math.min(math.min(a[math.max(0, i - 3)], a[math.min(w * h - 1, i + 3)]),
            math.min(a[math.max(0, i - 3 * w)], a[math.min(w * h - 1, i + 3 * w)]));
        if (low < 12) steep[g]++;
      }
    }
  }
  final keep = Uint8List(n);
  for (var s = 0; s < n; s++) {
    if (cell[s] == 0 || seen[s] == 1) continue;
    var from = 0, to = 0, area = 0, touch = 0, rims = 0, sharp = 0, mid = false;
    todo[to++] = s;
    seen[s] = 1;
    while (from < to) {
      final g = todo[from++], gx = g % gw, gy = g ~/ gw;
      area += cell[g];
      touch += side[g];
      rims += rim[g];
      sharp += steep[g];
      if (gx * reach > w * 0.32 && gx * reach < w * 0.68) mid = true;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final nx = gx + dx, ny = gy + dy, q = ny * gw + nx;
          if (nx < 0 || ny < 0 || nx >= gw || ny >= gh || seen[q] == 1 || cell[q] == 0) continue;
          seen[q] = 1;
          todo[to++] = q;
        }
      }
    }
    if (area >= (mid ? 40 : 600) && touch == 0 && sharp * 100 >= rims * 55) {
      for (var i = 0; i < to; i++) {
        keep[todo[i]] = 1;
      }
    }
  }
  for (var g = 0; g < n; g++) {
    final gx = g % gw, gy = g ~/ gw;
    var near = 0; // the soft rim of a kept patch stays too
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        if (gx + dx >= 0 && gy + dy >= 0 && gx + dx < gw && gy + dy < gh) near |= keep[(gy + dy) * gw + gx + dx];
      }
    }
    if (near == 1) continue;
    for (var y = gy * reach; y < math.min(h, (gy + 1) * reach); y++) {
      for (var x = gx * reach; x < math.min(w, (gx + 1) * reach); x++) {
        a[y * w + x] = 0;
      }
    }
  }
}

/// [t] (a template: a top's is [kStudioW] wide, a bottom's narrower) in the cloth of the photo [p], whose piece is [m]
/// ([w] x [h] over the whole photo). [cut]: the template's name; [own]: the photo shows this very side, so its print comes
/// too (the front; a back with its own photo; never a bottom's: a knee or a pocket is no print). Null when the photo says too little. [exposure] as cutoutPng's.
Pix? studio(Pix t, String cut, Face view, Pix p, Mask m, int w, int h, {Classes? cls, int exposure = 100, bool? own}) {
  final W = t.w, H = t.h, legs = W != kStudioW;
  var c = _readCloth(p, m, w, h, cls, exposure, legs);
  if (c == null) return null;
  if (legs) {
    // the legs stand, sit or walk in the photo: only how large they are in it counts
    final (x0, y0, x1, y1) = maskBox(m, w, h)!;
    c = (
      p: p,
      on: c.on,
      w: w,
      h: h,
      scale: c.scale,
      cx: ((x0 + x1) * c.scale) / 2,
      lean: 0,
      cy: y0 * c.scale,
      k: ((y1 - y0) * c.scale) / (cut.startsWith('shorts') ? 398 : H),
      base: c.base,
      light: c.light,
    );
  }
  return _draw(t, cut, view, c, own ?? view == Face.front, legs);
}

Pix? _draw(Pix t, String cut, Face view, _Cloth c, bool own, bool legs) {
  final W = t.w, H = t.h, p = c.p, w = c.w, h = c.h, n = W * H, out = Uint8List(n * 4), px = Float64List(3), seam = _seam;
  final br = c.base[0], bg = c.base[1], bb = c.base[2], by = br * 0.299 + bg * 0.587 + bb * 0.114;
  final up = math.max(0.0, 34 - by); // black cloth as the built-in black jeans: its folds show, and it shows on a dark page
  final buttons = cut.startsWith('shirt') || cut.startsWith('henley') || cut == 'polo', short = cut == 'tee' || cut == 'polo' || cut.endsWith('-short');
  double sx(int x, int y) => c.cx + c.lean * (y - 18) * c.k + (x - W / 2) * c.k;
  double sy(int y) => c.cy + (y - 18) * c.k;
  // how far the photo is from the plain cloth, over the body
  final a = Uint8List(n), edge = Uint8List(n), cells = Int32List(16), of = Int32List(16);
  final from = cut == 'hoodie' ? 125 : 60, to = H - 60, rim = legs ? 30 : 133;
  for (var y = from; y < to; y++) {
    for (var x = (legs ? 24 : seam[y]) + 6, end = W - x; x < end; x++) {
      final i = y * W + x, X = sx(x, y), Y = sy(y), mx = (X / c.scale).floor(), my = (Y / c.scale).floor();
      if (mx < 0 || my < 0 || mx >= w || my >= h || c.on[my * w + mx] == 0) {
        edge[i] = 1;
        continue;
      }
      if (mx < 3 || mx >= w - 3 || c.on[my * w + mx - 2] == 0 || c.on[my * w + mx + 2] == 0) edge[i] = 1;
      if (!legs && (x < seam[y] + 10 || x >= W - seam[y] - 10)) edge[i] = 1;
      _sample(p, X, Y, c.k, px);
      final r = px[0], g = px[1], b = px[2], l = r * 0.299 + g * 0.587 + b * 0.114, f = math.min(1.6, math.max(0.5, l / math.max(1, by)));
      final tint = math.max((r - l - (br - by) * f).abs(), math.max((g - l - (bg - by) * f).abs(), (b - l - (bb - by) * f).abs()));
      final far = tint * 1.6 + math.max(0, (l - by).abs() - (0.35 * by + 12));
      final v = (math.min(1, math.max(0, (far - 18) / 24)) * 255).floor();
      a[i] = v;
      if (x < rim || x >= W - rim) continue;
      final cell = math.min<int>(3, (y - from) * 4 ~/ (to - from)) * 4 + math.min<int>(3, (x - rim) * 4 ~/ (W - 2 * rim));
      of[cell]++;
      if (v > 127) cells[cell]++;
    }
  }
  var full = 0, seen = 0;
  for (var i = 0; i < 16; i++) {
    if (of[i] < 200) continue;
    seen++;
    if (cells[i] * 100 >= of[i] * 8) full++;
  }
  final all = seen > 0 && full * 100 >= seen * 75, part = all ? _plainPart(c, buttons) : null;
  if (all && part == null) return null;
  if (!all) {
    if (!legs && own) {
      if (view == Face.front && buttons) {
        // the template has its own buttons
        final half = cut.startsWith('shirt') ? 24 : 28, end = cut.startsWith('shirt') ? H : 250, mid = (W - 1) ~/ 2;
        for (var y = 0; y < end; y++) {
          a.fillRange(y * W + mid - half, y * W + mid + half + 1, 0);
        }
      }
      a.fillRange(0, (view == Face.front ? 105 : 40) * W, 0); // the collar
      _printOnly(a, W, H, edge);
    } else {
      a.fillRange(0, n, 0);
    }
  }
  // stripes: one clean line across them, drawn out straight (a body bends them)
  final way = part == null ? 0 : _stripes(c, part);
  final (u0, v0, u1, v1) = part == null ? (0.0, 0.0, 0.0, 0.0) : (part.$1 * c.scale, part.$2 * c.scale, part.$3 * c.scale, part.$4 * c.scale);
  for (var y = 0; y < H; y++) {
    for (var x = 0; x < W; x++) {
      final i = y * W + x, q = i * 4, alpha = t.rgba[q + 3];
      if (alpha == 0) continue;
      final shade = t.rgba[q] / 128;
      var r = br + up, g = bg + up, b = bb + up;
      if (all) {
        var X = sx(x, y), Y = sy(y);
        final s = legs ? 0 : seam[y], left = !legs && view != Face.side && x < s, right = !legs && view != Face.side && x >= W - s;
        if (left || right) {
          // along the sleeve: 20 degrees out on a short one, 9 on a long one
          final cos = short ? 0.94 : 0.988, sin = short ? 0.342 : 0.156, dx = left ? x - 110 : W - 1 - x - 110, dy = y - 90;
          final along = dx * cos + dy * sin, down = dy * cos - dx * sin;
          X = c.cx + (left ? along - 60 : 60 - along) * c.k;
          Y = c.cy + (down + 90) * c.k;
        }
        _sample(p, way == 2 ? (u0 + u1) / 2 : _fold(X, u0, u1), way == 1 ? (v0 + v1) / 2 : _fold(Y, v0, v1), c.k, px);
        r = px[0];
        g = px[1];
        b = px[2];
      } else if (a[i] > 0) {
        _sample(p, sx(x, y), sy(y), c.k, px);
        final f = a[i] / 255;
        r += (px[0] - r) * f;
        g += (px[1] - g) * f;
        b += (px[2] - b) * f;
      }
      final lift = math.max(0, shade - 1) * 14;
      out[q] = math.min(255, r * c.light * shade + lift).floor();
      out[q + 1] = math.min(255, g * c.light * shade + lift).floor();
      out[q + 2] = math.min(255, b * c.light * shade + lift).floor();
      out[q + 3] = alpha;
    }
  }
  return Pix(W, H, out);
}
