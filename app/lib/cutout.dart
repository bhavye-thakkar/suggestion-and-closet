// Cuts a piece out of its photo on the phone: no model, nothing uploaded. Also names its colour and
// pattern. The website runs the same rules (web/components/closet/cutout.ts); both are pinned by
// test/cutout_cases.json, so every number here is a whole number and every loop runs in the same order.
//
// ponytail: a colour flood, not a learned model. A flat lay or a plain wall comes out clean; a busy room
// needs a tap on the piece (it grows the piece's own colours from there) or the brush. Upgrade path: an
// on-device segmentation model behind the same Mask.
import 'dart:math' as math;
import 'dart:typed_data';

/// Straight (not premultiplied) RGBA pixels.
class Pix {
  const Pix(this.w, this.h, this.rgba);
  final int w, h;
  final Uint8List rgba;
}

/// One byte a pixel: 1 = part of the piece.
typedef Mask = Uint8List;

/// What the on-device clothes model (MediaPipe's multiclass selfie model) says of each pixel, at the mask's
/// own size: 0 background, 1 hair, 2 body skin, 3 face skin, 4 clothes, 5 other (accessories).
typedef Classes = Uint8List;

const kClothes = 4;

/// A person is in the photo when the model sees hair, skin or a face on at least 3% of it: then its
/// clothes are trusted. (On a garment alone, a flat lay, it can mistake a bed for clothes, and a dark
/// crumpled sheet saved as WebP read as 2.5% hair, skin and face; the owner's test photo of a model, 8.2%.)
bool hasPerson(Classes c) {
  var n = 0;
  for (final v in c) {
    if (v >= 1 && v <= 3) n++;
  }
  return n * 100 >= c.length * 3;
}

/// Whether the person in [c] looks to the right of the photo (the face right of the hair): a side photo is kept with
/// its front to the left, as the 360° body reads it.
bool facesRight(Classes? c, int w) {
  var face = 0, faces = 0, hair = 0, hairs = 0;
  for (var k = 0; k < (c?.length ?? 0); k++) {
    if (c![k] == 3) {
      face += k % w;
      faces++;
    } else if (c[k] == 1) {
      hair += k % w;
      hairs++;
    }
  }
  return faces > 0 && hairs > 0 && face / faces > hair / hairs;
}

/// The long side the mask is worked out at; the saved cut-out is the full photo with it scaled up.
const kMaskSide = 448;

// Colours are compared as brightness and two colour axes (YCbCr), the colour counting four times: shade
// on the cloth changes the brightness, another thing changes the colour. Squared distances:
const _near = 1600, _step = 400, _far = 4000;

/// Brightness, blue-ness and red-ness of every pixel.
Int16List _ycc(Pix p) {
  final n = p.w * p.h, px = p.rgba, out = Int16List(n * 3);
  for (var k = 0; k < n; k++) {
    final r = px[k * 4], g = px[k * 4 + 1], b = px[k * 4 + 2];
    out[k * 3] = (77 * r + 150 * g + 29 * b) >> 8;
    out[k * 3 + 1] = (-43 * r - 85 * g + 128 * b) >> 8;
    out[k * 3 + 2] = (128 * r - 107 * g - 21 * b) >> 8;
  }
  return out;
}

int _d2(int dy, int db, int dr) => dy * dy + 4 * (db * db + dr * dr);

int _nearest(Int16List c, int i, List<int> seeds) {
  var best = 1 << 30;
  for (var s = 0; s < seeds.length; s += 3) {
    final d = _d2(c[i] - seeds[s], c[i + 1] - seeds[s + 1], c[i + 2] - seeds[s + 2]);
    if (d < best) best = d;
  }
  return best;
}

/// The commonest colours among the pixels [at], flat as y, cb, cr, y, cb, cr…: bins of 16 levels an RGB
/// channel, the first always, the rest while each holds at least [share]% of them, at most [most].
List<int> _seeds(Pix p, List<int> at, int share, int most) {
  final count = <int, int>{}, sum = <int, List<int>>{};
  for (final k in at) {
    final i = k * 4, r = p.rgba[i], g = p.rgba[i + 1], b = p.rgba[i + 2];
    final key = (r >> 4) << 8 | (g >> 4) << 4 | (b >> 4);
    count[key] = (count[key] ?? 0) + 1;
    final s = sum.putIfAbsent(key, () => [0, 0, 0]);
    s[0] += r;
    s[1] += g;
    s[2] += b;
  }
  final keys = count.keys.toList()..sort((a, b) => count[a] != count[b] ? count[b]! - count[a]! : a - b);
  final out = <int>[];
  for (final key in keys.take(most)) {
    final n = count[key]!;
    if (out.isNotEmpty && n * 100 < at.length * share) break;
    final s = sum[key]!, r = s[0] ~/ n, g = s[1] ~/ n, b = s[2] ~/ n;
    out.addAll([(77 * r + 150 * g + 29 * b) >> 8, (-43 * r - 85 * g + 128 * b) >> 8, (128 * r - 107 * g - 21 * b) >> 8]);
  }
  return out;
}

/// Everything joined to [start] through colours near [seeds], or near the neighbour it was reached from:
/// with [chain] that goes on and on (shading on the cloth is followed), without it only one pixel past the
/// seeds' own colours (the soft edge of a background, never a walk along it into the piece).
/// Only starts near the seeds start it: a tap's whole disc is passed, so a tap on a button or a logo grows
/// from the cloth round it. [allowed]: where it may grow at all (the model's clothes).
Mask _grow(Pix p, List<int> start, List<int> seeds, {bool chain = true, Mask? allowed}) {
  final w = p.w, n = p.w * p.h, c = _ycc(p), out = Uint8List(n), dist = Int32List(n)..fillRange(0, n, -1);
  final queue = Int32List(n);
  var head = 0, tail = 0;
  int d(int k) {
    var v = dist[k];
    if (v < 0) dist[k] = v = _nearest(c, k * 3, seeds);
    return v;
  }

  void visit(int from, int k) {
    if (out[k] == 1 || allowed != null && allowed[k] == 0) return;
    final dk = d(k);
    if (dk > _near) {
      if (dk > _far || !chain && d(from) > _near) return;
      final i = from * 3, j = k * 3;
      if (_d2(c[i] - c[j], c[i + 1] - c[j + 1], c[i + 2] - c[j + 2]) > _step) return;
    }
    if (chain && !_sameWay(c, k * 3, seeds)) return; // through shadow, yes; into another colour (navy into brown wood), no
    out[k] = 1;
    queue[tail++] = k;
  }

  for (final k in start) {
    if (out[k] == 1 || d(k) > _near) continue;
    out[k] = 1;
    queue[tail++] = k;
  }
  while (head < tail) {
    final k = queue[head++], x = k % w;
    if (x > 0) visit(k, k - 1);
    if (x < w - 1) visit(k, k + 1);
    if (k >= w) visit(k, k - w);
    if (k < n - w) visit(k, k + w);
  }
  return out;
}

/// Whether the pixel at [j] is one of the piece's colours. Greys and dark shadows always are. A clearly
/// coloured pixel must point the same way round the colour wheel as at least one seed with any tint (dark
/// navy is still a little blue, so brown wood is out; red and black checks stay whole); a piece with no tint
/// at all (grey, black, white) doesn't grow into clear colour.
bool _sameWay(Int16List c, int j, List<int> seeds) {
  final cb = c[j + 1], cr = c[j + 2], chroma = cb * cb + cr * cr;
  if (chroma < 64) return true;
  var tinted = false;
  for (var i = 0; i < seeds.length; i += 3) {
    final sb = seeds[i + 1], sr = seeds[i + 2];
    if (sb * sb + sr * sr < 4) continue;
    tinted = true;
    if (cb * sb + cr * sr >= 0) return true;
  }
  return !tinted && chroma <= 300;
}

/// The region grown ([grow]) or shrunk by a square of [r] each way: rows, then columns. Past the photo's edge
/// counts as its edge pixel, so a piece the frame cuts off still reaches the frame.
/// (Plain bounds checks rather than int.clamp: a method call per sample, the slowest part of this hot loop.)
Mask _morph(Mask m, int w, int h, int r, bool grow) {
  final want = grow ? 1 : 0, tmp = Uint8List(w * h), out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var v = 1 - want;
      for (var dx = -r; dx <= r; dx++) {
        final xx = x + dx;
        final s = m[y * w + (xx < 0 ? 0 : (xx >= w ? w - 1 : xx))];
        if (s == want) {
          v = want;
          break;
        }
      }
      tmp[y * w + x] = v;
    }
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var v = 1 - want;
      for (var dy = -r; dy <= r; dy++) {
        final yy = y + dy;
        final s = tmp[(yy < 0 ? 0 : (yy >= h ? h - 1 : yy)) * w + x];
        if (s == want) {
          v = want;
          break;
        }
      }
      out[y * w + x] = v;
    }
  }
  return out;
}

/// A 3 x 3 majority vote, then the outline made clean like a studio cut-out: an opening takes off specks
/// and thin strips of background, a closing fills bites out of the edge. Then the one region kept: the one
/// holding [keep] when it survived, else the largest (on a tie, the first met). Its holes are filled when
/// small (a button) or not the colour of the photo's edges (a print); background seen through a gap, as
/// between an arm and the body, stays out. Without [p] every hole is filled.
/// With [cls] (the model's classes) a hole is filled only when it is mostly clothes, however small: a hand,
/// a neck in an open collar or the room between an arm and the body is never pasted into the piece.
Mask _tidy(int w, int h, Mask m, int? keep, [Pix? p, Classes? cls]) {
  final n = w * h, voted = Uint8List(n);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var c = 0;
      for (var dy = -1; dy <= 1; dy++) {
        final yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (var dx = -1; dx <= 1; dx++) {
          final xx = x + dx;
          if (xx >= 0 && xx < w) c += m[yy * w + xx];
        }
      }
      voted[y * w + x] = c >= 5 ? 1 : 0;
    }
  }
  final r = math.max(1, math.max(w, h) ~/ 110);
  // the closing reaches twice as far: shadow bites are wider than the specks the opening takes off
  final s = _morph(_morph(_morph(_morph(voted, w, h, r, false), w, h, r, true), w, h, 2 * r, true), w, h, 2 * r, false);
  // with the model, the closing fills bites in the clothes but never reaches past them: a neck in an open
  // collar or the room between an arm and the body is a dent it would smooth over
  if (cls != null) {
    for (var k = 0; k < n; k++) {
      if (cls[k] != kClothes) s[k] = 0;
    }
  }
  // regions, 8-connected
  final label = Int32List(n), queue = Int32List(n);
  var regions = 0, best = 0, bestSize = 0, held = 0;
  for (var k0 = 0; k0 < n; k0++) {
    if (s[k0] == 0 || label[k0] != 0) continue;
    final id = ++regions;
    var head = 0, tail = 0;
    label[k0] = id;
    queue[tail++] = k0;
    while (head < tail) {
      final k = queue[head++], x = k % w, y = k ~/ w;
      for (var dy = -1; dy <= 1; dy++) {
        final yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (var dx = -1; dx <= 1; dx++) {
          final xx = x + dx;
          if (xx < 0 || xx >= w) continue;
          final j = yy * w + xx;
          if (s[j] == 1 && label[j] == 0) {
            label[j] = id;
            queue[tail++] = j;
          }
        }
      }
    }
    if (tail > bestSize) {
      bestSize = tail;
      best = id;
    }
    if (keep != null && label[keep] == id) held = id;
  }
  final want = held != 0 ? held : best;
  final out = Uint8List(n);
  if (want == 0) return out;
  for (var k = 0; k < n; k++) {
    if (label[k] == want) out[k] = 1;
  }
  // holes: whatever the outside can't reach, 4-connected from the frame
  final outside = Uint8List(n);
  var head = 0, tail = 0;
  void reach(int k) {
    if (out[k] == 1 || outside[k] == 1) return;
    outside[k] = 1;
    queue[tail++] = k;
  }

  for (var x = 0; x < w; x++) {
    reach(x);
    reach((h - 1) * w + x);
  }
  for (var y = 0; y < h; y++) {
    reach(y * w);
    reach(y * w + w - 1);
  }
  while (head < tail) {
    final k = queue[head++], x = k % w;
    if (x > 0) reach(k - 1);
    if (x < w - 1) reach(k + 1);
    if (k >= w) reach(k - w);
    if (k < n - w) reach(k + w);
  }
  final c = p == null ? null : _ycc(p), bg = p == null ? const <int>[] : _seeds(p, _frame(w, h), 4, 6);
  for (var k0 = 0; k0 < n; k0++) {
    if (out[k0] == 1 || outside[k0] == 1) continue;
    // one hole, 4-connected: how big, and its average colour
    head = 0;
    tail = 0;
    outside[k0] = 2;
    queue[tail++] = k0;
    var y = 0, cb = 0, cr = 0, worn = 0;
    while (head < tail) {
      final k = queue[head++], x = k % w;
      if (cls != null && cls[k] >= kClothes) worn++;
      if (c != null) {
        y += c[k * 3];
        cb += c[k * 3 + 1];
        cr += c[k * 3 + 2];
      }
      for (final j in [if (x > 0) k - 1, if (x < w - 1) k + 1, if (k >= w) k - w, if (k < n - w) k + w]) {
        if (out[j] == 0 && outside[j] == 0) {
          outside[j] = 2;
          queue[tail++] = j;
        }
      }
    }
    // with the model: only what it calls clothes (or something worn on them); without: small, or not a colour
    // of the photo's edges
    var fill = cls != null ? worn * 2 >= tail : c == null || tail * 500 <= n;
    if (!fill && cls == null) {
      final mean = [y ~/ tail, cb ~/ tail, cr ~/ tail];
      var near = 1 << 30;
      for (var i = 0; i < bg.length; i += 3) {
        near = math.min(near, _d2(mean[0] - bg[i], mean[1] - bg[i + 1], mean[2] - bg[i + 2]));
      }
      fill = near > _near; // not a colour of the photo's edges: part of the piece (a print)
    }
    if (fill) {
      for (var i = 0; i < tail; i++) {
        out[queue[i]] = 1;
      }
    }
  }
  return out;
}

/// Where the garment at [at] ends and another of nearly its colour begins (a navy T-shirt over navy shorts): the
/// clothes on its own side of the hem, or all of them when no hem shows. A hem is a line across the body, a fifth
/// to nine tenths of the way down, where nine columns in ten step to another shade or colour the same way and the
/// cloth stays that way: a stripe, a pocket or a shadow comes back to the first colour. Steps are measured against
/// the brightness, so dark cloth counts as much as light.
/// ponytail: one hem a photo, the clearest; two garments of truly one colour (black on black) stay one piece.
Mask _ownSide(Pix p, Mask clothes, int at) {
  final w = p.w, h = p.h, c = _ycc(p), sum = Int32List((h + 1) * w * 4); // down each column, over the clothes: how many, y, cb, cr
  var y0 = h, y1 = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final k = y * w + x, i = k * 4, j = i + w * 4, on = clothes[k];
      sum[j] = sum[i] + on;
      for (var a = 0; a < 3; a++) {
        sum[j + 1 + a] = sum[i + 1 + a] + on * c[k * 3 + a];
      }
      if (on == 0) continue;
      if (y < y0) y0 = y;
      y1 = y + 1;
    }
  }
  final tall = y1 - y0, gap = math.max(1, tall ~/ 150), band = math.max(3, tall ~/ 24), part = math.max(3, tall ~/ 15);
  // the clothes' mean colour in columns xa to xb, rows ya to yb; null when under half of that is clothes
  (double, double, double)? mean(int xa, int xb, int ya, int yb) {
    final a = math.max(0, ya), b = math.min(h, yb);
    var n = 0, l = 0, u = 0, v = 0;
    for (var x = xa; x < xb && a < b; x++) {
      final i = (a * w + x) * 4, j = (b * w + x) * 4;
      n += sum[j] - sum[i];
      l += sum[j + 1] - sum[i + 1];
      u += sum[j + 2] - sum[i + 2];
      v += sum[j + 3] - sum[i + 3];
    }
    return n > 0 && n * 2 >= (xb - xa) * (yb - ya) ? (l / n, u / n, v / n) : null;
  }

  (double, double, double) step((double, double, double) a, (double, double, double) b) {
    final s = math.max(a.$1, b.$1) + 12;
    return ((a.$1 - b.$1) / s, (2 * (a.$2 - b.$2)) / s, (2 * (a.$3 - b.$3)) / s);
  }

  double dot((double, double, double) a, (double, double, double) b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;
  var best = 0.0, row = 0, left = 0, right = 0, way = (0.0, 0.0, 0.0);
  for (var y = y0 + tall ~/ 5; y < y1 - tall ~/ 10; y++) {
    var a0 = 0, a1 = 0; // the row's longest run of clothes
    for (var x = 0, from = 0; x <= w; x++) {
      if (x < w && clothes[y * w + x] == 1) continue;
      if (x - from > a1 - a0) {
        a0 = from;
        a1 = x;
      }
      from = x + 1;
    }
    if (a1 - a0 < math.max(8, w ~/ 12)) continue;
    final q = (a1 - a0) ~/ 6, steps = <(double, double, double)>[]; // its middle two thirds: sleeves hang at the sides
    var (u0, u1, u2) = (0.0, 0.0, 0.0);
    for (var x = a0 + q; x < a1 - q; x++) {
      final a = mean(x, x + 1, y - gap - band, y - gap), b = mean(x, x + 1, y + gap, y + gap + band);
      if (a == null || b == null) continue;
      final s = step(a, b);
      steps.add(s);
      u0 += s.$1;
      u1 += s.$2;
      u2 += s.$3;
    }
    if (steps.length * 2 < a1 - a0 - 2 * q) continue;
    final u = (u0 / steps.length, u1 / steps.length, u2 / steps.length), size = dot(u, u);
    if (size < 0.1) continue;
    var same = 0, least = size;
    for (final s in steps) {
      if (dot(s, u) > 0.3 * size) same++;
    }
    if (same * 10 < steps.length * 9) continue;
    for (var i = 0; i < 5; i++) {
      // each of five parts above against each of five below: they all differ the same way
      final a = mean(a0 + q, a1 - q, y - gap - (i + 1) * part, y - gap - i * part);
      for (var j = 0; a != null && j < 5; j++) {
        final b = mean(a0 + q, a1 - q, y + gap + j * part, y + gap + (j + 1) * part);
        if (b != null) least = math.min(least, dot(step(a, b), u));
      }
    }
    if (least < 0.3 * size || least <= best) continue;
    best = least;
    row = y;
    left = a0;
    right = a1;
    way = u;
  }
  if (best == 0) return clothes;
  // the hem's own row in each column (a shirt-tail curves), the nearer to that row the likelier (a crease in the
  // trousers steps too)
  final rows = Int32List(w)..fillRange(0, w, -1), half = math.max(2, band ~/ 2), reach = math.max(band, tall ~/ 12), least = 0.3 * dot(way, way);
  var first = -1, last = -1;
  for (var x = left; x < right; x++) {
    var top = least;
    for (var y = row - reach; y <= row + reach; y++) {
      final a = mean(x, x + 1, y - half, y), b = mean(x, x + 1, y, y + half);
      final s = a != null && b != null ? (dot(step(a, b), way) * (2 * reach - (y - row).abs())) / (2 * reach) : 0.0;
      if (s > top) {
        top = s;
        rows[x] = y;
      }
    }
    if (rows[x] < 0) continue;
    if (first < 0) first = x;
    last = x;
  }
  if (first < 0) return clothes;
  if ((first - left) * 6 <= right - left) first = left; // a sleeve beside the hem is wider than that
  if ((right - 1 - last) * 6 <= right - left) last = right - 1;
  final near = math.max(2, w ~/ 40);
  int hemAt(int x) {
    final r = [
      for (var i = math.max(first, x - near); i <= math.min(last, x + near); i++)
        if (rows[i] >= 0) rows[i],
    ]..sort();
    return r.isNotEmpty ? r[r.length ~/ 2] : row;
  }

  final ax = at % w, above = at ~/ w < (ax >= first && ax <= last ? hemAt(ax) : row), out = Uint8List.fromList(clothes);
  for (var x = 0; x < w; x++) {
    if (x >= first && x <= last) {
      final y = hemAt(x);
      for (var i = above ? y : 0; i < (above ? h : y); i++) {
        out[i * w + x] = 0;
      }
      continue;
    }
    // beside the hem: a stretch of clothes that only begins (or ends) about there is the other garment's (hips wider
    // than the hem), one that runs on past it is a sleeve
    for (var y = 0; y < h; y++) {
      if (clothes[y * w + x] == 0) continue;
      final from = y;
      while (y < h && clothes[y * w + x] == 1) {
        y++;
      }
      if (above ? from < row - reach : y > row + reach) continue;
      for (var i = from; i < y; i++) {
        out[i * w + x] = 0;
      }
    }
  }
  return out;
}

/// With a person in the photo: the piece among the model's clothes at ([x], [y]), or the clothes nearest to
/// it (in rings out to a fifth of the photo), grown by its own colours inside the clothes only, so a shirt
/// comes away from the trousers below it and the bed behind it; with [hem] (a person's clothes), when the
/// colours run past one, only its own side of that (not for an object: a sleeve's shadow on one garment seen
/// from the side looks like a hem). [whole] (nobody tapped): a piece its colours give in patches (checks, a
/// print, a rough weave: it runs at least 80% of its side's height but covers under 90% of it, or is a scrap)
/// is all the clothes on its side. Null when there are no clothes near.
Mask? _worn(Pix p, Classes cls, int x, int y, {required bool hem, bool whole = false}) {
  final w = p.w, h = p.h, n = w * h, clothes = Uint8List(n);
  for (var k = 0; k < n; k++) {
    clothes[k] = cls[k] == kClothes ? 1 : 0;
  }
  var at = -1;
  for (var r = 0; r <= math.max(w, h) ~/ 5 && at < 0; r++) {
    for (var dy = -r; dy <= r && at < 0; dy++) {
      for (var dx = -r; dx <= r; dx++) {
        if (dx.abs() != r && dy.abs() != r) continue; // the ring only
        final xx = x + dx, yy = y + dy;
        if (xx < 0 || xx >= w || yy < 0 || yy >= h || clothes[yy * w + xx] == 0) continue;
        at = yy * w + xx;
        break;
      }
    }
  }
  if (at < 0) return null;
  final ax = at % w, ay = at ~/ w, r = math.max(3, math.max(w, h) ~/ 40);
  final disc = <int>[
    for (var dy = -r; dy <= r; dy++)
      for (var dx = -r; dx <= r; dx++)
        if (dx * dx + dy * dy <= r * r && ax + dx >= 0 && ax + dx < w && ay + dy >= 0 && ay + dy < h && clothes[(ay + dy) * w + ax + dx] == 1)
          (ay + dy) * w + ax + dx,
  ];
  final seeds = _seeds(p, disc, 15, 3), side = hem ? _ownSide(p, clothes, at) : clothes;
  var own = _grow(p, disc, seeds, allowed: clothes), past = 0;
  for (var k = 0; k < n; k++) {
    if (own[k] == 1 && side[k] == 0) past++;
  }
  if (past * 100 >= maskArea(own) * 6) own = _grow(p, disc, seeds, allowed: side);
  final piece = _tidy(w, h, own, at, p, cls);
  if (!whole) return piece;
  final all = _tidy(w, h, side, at, p, cls), area = maskArea(piece), a = maskBox(piece, w, h), b = maskBox(all, w, h);
  if (b == null || area * 100 >= maskArea(all) * 90) return piece;
  return a == null || area * 100 < n * 3 || (a.$4 - a.$2) * 100 >= (b.$4 - b.$2) * 80 ? all : piece;
}

/// How many of the photo's sides [m] reaches: a tenth of the 2% band along that side.
int _sidesOf(Mask m, int w, int h) {
  final b = math.max(2, math.min(w, h) ~/ 50);
  var sides = 0;
  for (final (x0, y0, x1, y1) in [(0, 0, w, b), (0, h - b, w, h), (0, 0, b, h), (w - b, 0, w, h)]) {
    var on = 0;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        on += m[y * w + x];
      }
    }
    if (on * 10 >= (x1 - x0) * (y1 - y0)) sides++;
  }
  return sides;
}

/// The object model's mask (MagicTouch) is a thing in the photo, not the photo itself: at least 1% of it
/// and short of all four sides (a point on the bed gives the bed).
bool _isObject(Mask s, int w, int h) => maskArea(s) * 100 >= w * h && _sidesOf(s, w, h) < 4;

/// Where to look in a region: its middle across, [aim] percent of the way down (a top high up, trousers low).
(int, int) _aimAt(Mask m, int w, int h, int aim) {
  final (x0, y0, x1, y1) = maskBox(m, w, h) ?? (0, 0, w, h);
  return ((x0 + x1) ~/ 2, math.min(h - 1, y0 + (y1 - y0) * aim ~/ 100));
}

/// The piece at ([x], [y]) in the object model's mask [subject] (a photo with no person in it), grown by its
/// own colours inside it as [_worn] does in clothes: the whole object when that piece runs at least 80% of
/// its height (one garment: its sleeves, print and trims sit beside or inside its own colours), else the
/// piece alone (pieces stacked, as a shirt over trousers on a figure, gives the shirt). Null when no object
/// is near.
Mask? _lift(Pix p, Mask subject, int x, int y) {
  final w = p.w, h = p.h, cls = Uint8List(subject.length);
  for (var k = 0; k < subject.length; k++) {
    cls[k] = subject[k] == 0 ? 0 : kClothes;
  }
  final piece = _worn(p, cls, x, y, hem: false);
  if (piece == null) return null;
  final whole = _tidy(w, h, subject, y * w + x, p, cls), a = maskBox(piece, w, h), b = maskBox(whole, w, h);
  return b != null && (a == null || (a.$4 - a.$2) * 100 >= (b.$4 - b.$2) * 80) ? whole : piece;
}

/// A photo that is already a cut-out (a piece copied out of a photo on an iPhone, a PNG with a clear
/// background): its own see-through background is the mask, when at least 5% of it is clear and so is most
/// of its frame. Null for an ordinary photo.
Mask? alreadyCut(Pix p) {
  final n = p.w * p.h, m = Uint8List(n);
  var clear = 0;
  for (var k = 0; k < n; k++) {
    if (p.rgba[k * 4 + 3] >= 128) {
      m[k] = 1;
    } else {
      clear++;
    }
  }
  if (clear * 20 < n) return null;
  final edge = _frame(p.w, p.h);
  var open = 0;
  for (final k in edge) {
    if (m[k] == 0) open++;
  }
  return open * 2 >= edge.length ? m : null;
}

/// The pixels along the photo's edges, a 2% band.
List<int> _frame(int w, int h) {
  final b = math.max(2, math.min(w, h) ~/ 50);
  return [
    for (var y = 0; y < h; y++)
      for (var x = 0; x < w; x++)
        if (x < b || x >= w - b || y < b || y >= h - b) y * w + x,
  ];
}

int maskArea(Mask m) {
  var a = 0;
  for (final v in m) {
    a += v;
  }
  return a;
}

/// The piece without what surrounds it. With the clothes model's [cls] and a person in the photo, the
/// clothes in the middle of it; with no person and the object model's [subject] (the thing at the middle
/// of the photo), the piece in that object. [aim] (percent) looks that far down the clothes or object
/// instead of at the middle: a top high up, trousers low. Otherwise the colours along the photo's edges are
/// taken for the background and flooded away, and when what is left runs off a side, the piece in the
/// middle is taken instead. [found] is false when nothing sensible was left (then all is kept).
({Mask mask, bool found}) autoMask(Pix p, [Classes? cls, Mask? subject, int? aim]) {
  if (alreadyCut(p) case final m?) return (mask: m, found: true);
  final w = p.w, h = p.h, n = w * h, border = _frame(w, h);
  if (cls != null && hasPerson(cls)) {
    final (x, y) = aim == null ? (w ~/ 2, h ~/ 2) : _aimAt(Uint8List.fromList([for (final v in cls) v == kClothes ? 1 : 0]), w, h, aim);
    final m = _worn(p, cls, x, y, hem: true, whole: true);
    if (m != null && maskArea(m) * 100 >= n * 3) return (mask: m, found: true);
  }
  if (subject != null && _isObject(subject, w, h)) {
    final (x, y) = _aimAt(subject, w, h, aim ?? 50);
    final m = _lift(p, subject, x, y);
    if (m != null && maskArea(m) * 100 >= n * 3) return (mask: m, found: true);
  }
  final bg = _grow(p, border, _seeds(p, border, 4, 6), chain: false);
  final fg = Uint8List(n);
  for (var k = 0; k < n; k++) {
    fg[k] = 1 - bg[k];
  }
  final m = _tidy(w, h, fg, null, p), area = maskArea(m);
  if (_sidesOf(m, w, h) >= 1) {
    final mid = tapMask(p, w ~/ 2, h ~/ 2), a = maskArea(mid);
    if (a * 100 >= n * 6 && a * 100 <= n * 70) return (mask: mid, found: true);
  }
  if (area * 25 < n || area * 50 > n * 49) return (mask: Uint8List(n)..fillRange(0, n, 1), found: false);
  return (mask: m, found: true);
}

/// Only the piece at ([x], [y]): its own colours, sampled round the tap, grown out from there; inside the
/// model's clothes when [cls] shows a person and the tap is on clothes, unless those come to under 3% of the
/// photo (a scrap the model saw of them, as autoMask); inside the object model's [subject] when the tap is
/// on it.
Mask tapMask(Pix p, int x, int y, [Classes? cls, Mask? subject]) {
  if (alreadyCut(p) case final m?) return m; // a cut-out already: nothing to choose
  final w = p.w, h = p.h, r = math.max(3, math.max(w, h) ~/ 40);
  if (cls != null && cls[y * w + x] == kClothes && hasPerson(cls)) {
    if (_worn(p, cls, x, y, hem: true) case final m? when maskArea(m) * 100 >= w * h * 3) return m;
  }
  if (subject != null && subject[y * w + x] == 1 && _isObject(subject, w, h)) {
    if (_lift(p, subject, x, y) case final m?) return m;
  }
  final disc = <int>[
    for (var dy = -r; dy <= r; dy++)
      for (var dx = -r; dx <= r; dx++)
        if (dx * dx + dy * dy <= r * r && x + dx >= 0 && x + dx < w && y + dy >= 0 && y + dy < h) (y + dy) * w + x + dx,
  ];
  final at = y * w + x;
  return _tidy(w, h, _grow(p, disc, _seeds(p, disc, 15, 3)), at, p);
}

/// Whether a model (or the photo's own clear background) saw a thing at ([x], [y]): what a touch and hold may
/// lift. [tapMask] there then takes the model's path; without one it would keep whatever colour is under the
/// finger, the floor too.
bool liftable(Pix p, int x, int y, [Classes? cls, Mask? subject]) {
  final k = y * p.w + x;
  if (alreadyCut(p) case final m?) return m[k] == 1;
  if (cls != null && cls[k] == kClothes && hasPerson(cls)) return true;
  return subject != null && subject[k] == 1 && _isObject(subject, p.w, p.h);
}

/// [mask] with a round brush of [radius] dabbed at ([x], [y]): [keep] paints the piece back, else wipes it.
void brush(Mask mask, int w, int h, int x, int y, int radius, bool keep) {
  for (var dy = -radius; dy <= radius; dy++) {
    final yy = y + dy;
    if (yy < 0 || yy >= h) continue;
    for (var dx = -radius; dx <= radius; dx++) {
      final xx = x + dx;
      if (xx >= 0 && xx < w && dx * dx + dy * dy <= radius * radius) mask[yy * w + xx] = keep ? 1 : 0;
    }
  }
}

/// The smallest box round the piece as (left, top, right, bottom), right and bottom exclusive; null when empty.
(int, int, int, int)? maskBox(Mask m, int w, int h) {
  var x0 = w, y0 = h, x1 = -1, y1 = -1;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (m[y * w + x] == 0) continue;
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }
  }
  return x1 < 0 ? null : (x0, y0, x1 + 1, y1 + 1);
}

/// The mask as alpha with a soft edge just inside it (shrunk a pixel, then a 3 x 3 average): no halo of
/// background, no stair-steps once it is stretched over the full photo.
Uint8List softAlpha(Mask m, int w, int h) {
  final inner = _morph(m, w, h, 1, false), a = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var c = 0;
      for (var dy = -1; dy <= 1; dy++) {
        final yy = y + dy;
        if (yy < 0 || yy >= h) continue;
        for (var dx = -1; dx <= 1; dx++) {
          final xx = x + dx;
          if (xx >= 0 && xx < w) c += inner[yy * w + xx];
        }
      }
      a[y * w + x] = c * 255 ~/ 9;
    }
  }
  return a;
}

/// How much a dim photo is brightened (in hundredths, 100 = as it is, at most 150): from the brightness
/// 98% of the whole photo stays under, so a dark piece in good light keeps its own colour.
int exposureOf(Pix p) {
  final n = p.w * p.h, hist = Int32List(256);
  for (var k = 0; k < n; k++) {
    hist[(77 * p.rgba[k * 4] + 150 * p.rgba[k * 4 + 1] + 29 * p.rgba[k * 4 + 2]) >> 8]++;
  }
  var seen = 0, top = 255;
  for (var v = 255; v >= 0; v--) {
    seen += hist[v];
    if (seen * 50 >= n) {
      top = v;
      break;
    }
  }
  final gain = 24000 ~/ math.max(1, top);
  return gain <= 105 ? 100 : math.min(150, gain);
}

/// FNV-1a over the mask, so two versions can be compared in a few characters.
String maskHash(Mask m) {
  var h = 2166136261;
  for (final v in m) {
    h = ((h ^ v) * 16777619) & 0xFFFFFFFF;
  }
  return h.toRadixString(16);
}

// ---- colour and pattern ------------------------------------------------------------------------

/// The names a colour can have, with a swatch for each.
const kColours = <String, int>{
  'Black': 0xFF1A1A1A,
  'Charcoal': 0xFF3F3F44,
  'Grey': 0xFF8C8C8C,
  'Light grey': 0xFFB4B4B4,
  'White': 0xFFF7F7F5,
  'Cream': 0xFFEFE6D2,
  'Beige': 0xFFD8C3A0,
  'Khaki': 0xFF96875A,
  'Tan': 0xFFC08A55,
  'Brown': 0xFF6E4B2D,
  'Maroon': 0xFF6E1923,
  'Red': 0xFFC0222E,
  'Pink': 0xFFE896B4,
  'Orange': 0xFFE6781E,
  'Mustard': 0xFFC8A028,
  'Yellow': 0xFFF0D23C,
  'Olive': 0xFF6E6E32,
  'Green': 0xFF2E8B46,
  'Dark green': 0xFF1E4B2D,
  'Sage': 0xFF9CAF8C,
  'Teal': 0xFF0F7878,
  'Light blue': 0xFFA0C3E6,
  'Blue': 0xFF2D5AB4,
  'Navy': 0xFF1C2850,
  'Purple': 0xFF6E3C8C,
  'Lilac': 0xFFBEAAD7,
  'Plum': 0xFF5A2346,
  'Multicolour': 0xFF9E9E9E,
};

const kPatterns = ['Solid', 'Striped', 'Checked', 'Printed'];

bool _neutral(int c, int v) => c < 18 || c * 100 < v * 14;

/// Looser for telling tones apart: a shadow on navy is still navy, not black.
bool _grey(int c, int v) => c < 8 || c * 100 < v * 14;

int _hue(int r, int g, int b, int mx, int c) {
  final h = mx == r ? (60 * (g - b)) ~/ c : (mx == g ? (60 * (b - r)) ~/ c + 120 : (60 * (r - g)) ~/ c + 240);
  return (h % 360 + 360) % 360;
}

/// The everyday name of a colour.
String colourName(int r, int g, int b) {
  final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b)), c = mx - mn, v = mx;
  if (_neutral(c, v)) {
    if (v < 50) return 'Black';
    if (v < 95) return 'Charcoal';
    if (v < 150) return 'Grey';
    if (v < 190) return 'Light grey';
    return r - b > 10 ? 'Cream' : 'White';
  }
  final h = _hue(r, g, b, mx, c), s = c * 100 ~/ mx;
  if (h >= 20 && h < 65 && s < 50) return v >= 220 ? 'Cream' : (v >= 160 ? 'Beige' : (v >= 95 ? 'Khaki' : 'Brown'));
  if (h < 12 || h >= 345) return v < 125 ? 'Maroon' : (v >= 170 && s < 45 ? 'Pink' : 'Red');
  if (h < 35) return v < 120 ? 'Brown' : (s < 60 ? 'Tan' : 'Orange');
  if (h < 68) return v < 120 ? 'Olive' : (s >= 60 && v < 225 ? 'Mustard' : 'Yellow');
  if (h < 165) return s < 35 ? 'Sage' : (h < 100 ? (v < 130 ? 'Olive' : 'Green') : (v < 100 ? 'Dark green' : 'Green'));
  if (h < 200) return v >= 170 && s < 50 ? 'Light blue' : 'Teal';
  if (h < 250) return v < 110 ? 'Navy' : (v >= 160 && s < 45 ? 'Light blue' : 'Blue');
  if (h < 290) return v >= 170 && s < 45 ? 'Lilac' : 'Purple';
  return v < 110 ? 'Plum' : 'Pink';
}

/// A coarse tone: 4 lightness steps for greys, else 15 hue steps.
int _tone(int r, int g, int b) {
  final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b)), c = mx - mn;
  return _grey(c, mx) ? 100 + mx ~/ 64 : _hue(r, g, b, mx, c) ~/ 24;
}

/// Tones that count as the same colour: the next hue step either way, or the next lightness step.
bool _sameTone(int a, int b) {
  if ((a >= 100) != (b >= 100)) return false;
  if (a >= 100) return (a - b).abs() <= 1;
  final d = (a - b).abs();
  return d <= 1 || d == 14;
}

/// Fine, faint stripes (pinstripes) the jump count misses: thin lines more than 10 brighter (or darker) than
/// the pixels two either side, one way, on at least 6% of the piece, with under a third as many of the other
/// kind that way (knit ribbing dips as often as it rises) and under a quarter as many the other way.
bool _fineStripes(Int16List c, Mask m, int w, int h) {
  var inside = 0, xb = 0, xd = 0, yb = 0, yd = 0; // lines across (x) and down (y), bright and dark
  for (var y = 2; y < h - 2; y++) {
    for (var x = 2; x < w - 2; x++) {
      final k = y * w + x;
      if (m[k] == 0 || m[k - 2] == 0 || m[k + 2] == 0 || m[k - 2 * w] == 0 || m[k + 2 * w] == 0) continue;
      inside++;
      final v = c[k * 3], l = c[(k - 2) * 3], r = c[(k + 2) * 3], u = c[(k - 2 * w) * 3], d = c[(k + 2 * w) * 3];
      if (v - l > 10 && v - r > 10) xb++;
      if (l - v > 10 && r - v > 10) xd++;
      if (v - u > 10 && v - d > 10) yb++;
      if (u - v > 10 && d - v > 10) yd++;
    }
  }
  final s = [xb, xd, yb, yd]; // i ^ 1: the other kind the same way; i ^ 2: the same kind the other way
  var i = 0;
  for (var j = 1; j < 4; j++) {
    if (s[j] > s[i]) i = j;
  }
  final n = s[i];
  return n > 0 && n * 100 >= inside * 6 && s[i ^ 1] * 3 <= n && s[i ^ 2] * 4 <= n;
}

/// The piece's main colour and pattern, from the pixels the mask keeps. The colour is the commonest tone
/// (a coloured one when at least 30% are coloured, so shadow on navy stays navy); the pattern comes from
/// how often a pixel jumps to another colour from its neighbour: hardly ever = solid (unless faint fine lines
/// run one way: pinstripes), one way = stripes, both ways in two colours = checks, else printed.
({String colour, String pattern}) readPiece(Pix p, Mask m) {
  final w = p.w, n = w * p.h, px = p.rgba, tone = Int16List(n)..fillRange(0, n, -1), count = <int, int>{};
  var total = 0, coloured = 0;
  for (var k = 0; k < n; k++) {
    if (m[k] == 0) continue;
    final t = _tone(px[k * 4], px[k * 4 + 1], px[k * 4 + 2]);
    tone[k] = t;
    count[t] = (count[t] ?? 0) + 1;
    total++;
    if (t < 100) coloured++;
  }
  if (total == 0) return (colour: 'Multicolour', pattern: 'Solid');
  int top(bool Function(int t) skip) {
    var best = -1, most = 0;
    for (final MapEntry(:key, :value) in count.entries) {
      if (skip(key)) continue;
      if (value > most || value == most && key < best) {
        most = value;
        best = key;
      }
    }
    return best;
  }

  int share(bool Function(int t) inside) {
    var s = 0;
    for (final MapEntry(:key, :value) in count.entries) {
      if (inside(key)) s += value;
    }
    return s;
  }

  final a = coloured * 100 >= total * 30 ? top((t) => t >= 100) : top((_) => false), inA = share((t) => _sameTone(t, a));
  // the main colour: the average of its own pixels, so stripes don't mix into a third colour
  var r = 0, g = 0, b = 0;
  for (var k = 0; k < n; k++) {
    if (tone[k] < 0 || !_sameTone(tone[k], a)) continue;
    r += px[k * 4];
    g += px[k * 4 + 1];
    b += px[k * 4 + 2];
  }
  final colour = inA * 100 < total * 30 ? 'Multicolour' : colourName(r ~/ inA, g ~/ inA, b ~/ inA);
  final c = _ycc(p);
  var across = 0, down = 0, pairs = 0;
  bool jump(int i, int j) => _d2(c[i * 3] - c[j * 3], c[i * 3 + 1] - c[j * 3 + 1], c[i * 3 + 2] - c[j * 3 + 2]) > 2500;
  for (var k = 0; k < n; k++) {
    if (m[k] == 0) continue;
    if ((k + 1) % w != 0 && m[k + 1] == 1) {
      pairs++;
      if (jump(k, k + 1)) across++;
    }
    if (k + w < n && m[k + w] == 1) {
      pairs++;
      if (jump(k, k + w)) down++;
    }
  }
  if ((across + down) * 100 < pairs * 4) return (colour: colour, pattern: _fineStripes(c, m, w, p.h) ? 'Striped' : 'Solid');
  if (math.min(across, down) * 100 < math.max(across, down) * 35) return (colour: colour, pattern: 'Striped');
  final bt = top((t) => _sameTone(t, a)), inB = bt < 0 ? 0 : share((t) => _sameTone(t, bt) && !_sameTone(t, a));
  return (colour: colour, pattern: (inA + inB) * 100 >= total * 75 ? 'Checked' : 'Printed');
}
