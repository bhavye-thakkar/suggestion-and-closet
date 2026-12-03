// Flutter port of the 21st.dev "Product Rail Gallery" (ClothingRailHero).
// Same physics, sizes and interactions as web/components/ui/product-rail-gallery.tsx, plus:
// a hanger you drag lifts off the rail and passes its neighbours, and stays where you drop it
// (on a phone: press and hold a piece first); lifting a piece opens the 360° detail.
import 'perf.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'garment.dart';
import 'outfit.dart' show loadedImage;
import 'piece_detail.dart';

const double kRest = -70; // degrees a resting piece is turned away
const double _gap = 0.035;
const double _maxH = 400;
const double _minWideH = 200;
const double _carouselH = 340;

double _clamp(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);
double _sideWidth(RailGarment g) => g.sideImage != null ? 0.3 : 0.4;

/// Width a piece takes on the rail at [angle] degrees (0 = facing you).
double footprint(double h, double angle, [double sideW = 0.4]) {
  final e = _clamp(1 - angle / kRest, 0, 1);
  final ease = e * e * (3 - 2 * e);
  return h * kAspect * (sideW + (0.94 - sideW) * ease);
}

/// Garment height for a stage [width], and whether it falls back to a carousel.
({double h, bool carousel}) railSize(double width, List<double> sideWidths) {
  // An empty rail is sized like a full one, so switching category doesn't make the page jump.
  if (sideWidths.isEmpty) return railSize(width, List.filled(10, 0.3));
  final n = sideWidths.length;
  final sideW = sideWidths.reduce((a, b) => a + b) / n;
  final restK = footprint(1, kRest, sideW) + _gap;
  final activeK = footprint(1, 0, sideW) + _gap;
  final fit = (width - 24) / (n * restK + (activeK - restK));
  final carousel = fit < _minWideH;
  final h = carousel ? math.min(_carouselH, math.max(220.0, width * 0.86)) : math.min(_maxH, fit);
  return (h: h.roundToDouble(), carousel: carousel);
}

/// Resting centre x of every piece; [front] is the piece turned to face you.
List<double> railTargets(double h, double width, bool carousel, int? front, List<double> sideWidths) {
  final feet = [
    for (var i = 0; i < sideWidths.length; i++) footprint(h, i == front ? 0 : kRest, sideWidths[i]) + h * _gap,
  ];
  if (feet.isEmpty) return [];
  if (carousel) {
    final c = front ?? 0;
    final xs = List.filled(feet.length, 0.0);
    xs[c] = width / 2;
    for (var i = c + 1; i < feet.length; i++) {
      xs[i] = xs[i - 1] + (feet[i - 1] + feet[i]) / 2;
    }
    for (var i = c - 1; i >= 0; i--) {
      xs[i] = xs[i + 1] - (feet[i + 1] + feet[i]) / 2;
    }
    return xs;
  }
  var cursor = (width - feet.reduce((a, b) => a + b)) / 2;
  return [
    for (final f in feet) (cursor += f) - f / 2,
  ];
}

/// Where a lifted piece at [i] should move to: past a neighbour once it is beyond the middle
/// of their two resting places (plus [slack], so it doesn't flicker back and forth).
int passTo(int i, double x, List<double> tx, double slack) {
  if (i < tx.length - 1 && x > (tx[i] + tx[i + 1]) / 2 + slack) return i + 1;
  if (i > 0 && x < (tx[i] + tx[i - 1]) / 2 - slack) return i - 1;
  return i;
}

/// One-dimensional rail physics: sliding hangers that push their neighbours,
/// the turn towards the viewer and the swing on the hook.
/// The piece being dragged ([drag]) is lifted: it passes over the others.
class RailSim {
  RailSim(int n) {
    resize(n);
  }

  late List<double> x, vx, tx, turn, vturn, tturn, swing, vswing;

  /// 0 on the rail, 1 lifted off it: eased, so a piece picked up or put down never jumps (the site's lift).
  late List<double> lift;
  List<double> sideW = [];
  int drag = -1;
  double grab = 0;

  int get n => x.length;

  void resize(int n) {
    List<double> z() => List.filled(n, 0.0);
    x = z();
    vx = z();
    tx = z();
    vturn = z();
    swing = z();
    vswing = z();
    turn = List.filled(n, kRest);
    tturn = List.filled(n, kRest);
    lift = z();
  }

  /// What moves with a piece ([sideW] is given anew with each list of pieces).
  List<List<double>> get _motion => [x, vx, tx, turn, vturn, tturn, swing, vswing, lift];
  List<List<double>> get _all => [..._motion, sideW];

  /// Swaps two pieces' places in every list (their motion goes with them).
  void swap(int a, int b) {
    for (final l in _all) {
      final t = l[a];
      l[a] = l[b];
      l[b] = t;
    }
  }

  /// A new sim for a new list of pieces, keeping the motion of every piece found in [from] by id.
  RailSim remap(List<String> oldIds, List<String> newIds, List<double> newSideW) {
    final s = RailSim(newIds.length)..sideW = newSideW;
    final at = {for (var i = 0; i < oldIds.length; i++) oldIds[i]: i};
    final from = _motion, to = s._motion;
    for (var j = 0; j < newIds.length; j++) {
      final i = at[newIds[j]];
      if (i == null) continue;
      for (var k = 0; k < from.length; k++) {
        to[k][j] = from[k][i];
      }
    }
    return s;
  }

  void snap() {
    for (var i = 0; i < n; i++) {
      x[i] = tx[i];
      vx[i] = 0;
      turn[i] = tturn[i];
      vturn[i] = 0;
      swing[i] = 0;
      vswing[i] = 0;
      lift[i] = i == drag ? 1.0 : 0.0;
    }
  }

  void settle() {
    for (var i = 0; i < n; i++) {
      x[i] = tx[i];
      swing[i] = 0;
      vswing[i] = 0;
      lift[i] = 0;
    }
  }

  /// Advances [dt] seconds; returns true while anything is still moving.
  bool step(double dt, double h, double width, bool carousel) {
    if (dt <= 0) return true; // two frames with one timestamp: no time, so no acceleration (0 / 0)
    const sub = 2;
    final sdt = dt / sub;
    for (var k = 0; k < sub; k++) {
      for (var i = 0; i < n; i++) {
        final before = vx[i];
        if (i != drag) {
          const stiff = 130.0;
          final damp = 2 * math.sqrt(130) * 0.86;
          vx[i] = before + (-stiff * (x[i] - tx[i]) - damp * before) * sdt;
          x[i] += vx[i] * sdt;
        }
        final accel = (vx[i] - before) / sdt;
        vturn[i] += (-150 * (turn[i] - tturn[i]) - 2 * math.sqrt(150) * 0.78 * vturn[i]) * sdt;
        turn[i] += vturn[i] * sdt;
        vswing[i] += (-24 * swing[i] - 2.1 * vswing[i] - _clamp(accel, -6000, 6000) * 0.0045) * sdt;
        swing[i] = _clamp(swing[i] + vswing[i] * sdt, -12, 12);
        lift[i] += ((i == drag ? 1.0 : 0.0) - lift[i]) * math.min(1.0, sdt * 18);
      }
      for (var pass = 0; pass < 2; pass++) {
        for (var i = 0; i < n - 1; i++) {
          if (i == drag || i + 1 == drag) continue; // the lifted piece passes over
          final a = x[i], b = x[i + 1];
          final minGap = (footprint(h, turn[i], sideW[i]) + footprint(h, turn[i + 1], sideW[i + 1])) / 2 + h * 0.012;
          final overlap = minGap - (b - a);
          if (overlap <= 0) continue;
          x[i] = a - overlap / 2;
          x[i + 1] = b + overlap / 2;
          if (vx[i] > vx[i + 1]) {
            final shared = (vx[i] + vx[i + 1]) / 2;
            vx[i] = shared;
            vx[i + 1] = shared;
          }
        }
      }
      if (!carousel && n > 0) {
        final edge = h * 0.06;
        final first = edge + footprint(h, turn[0], sideW[0]) / 2;
        final last = width - edge - footprint(h, turn[n - 1], sideW[n - 1]) / 2;
        if (x[0] < first) {
          x[0] = first;
          vx[0] = vx[0].abs() * 0.3;
        }
        if (x[n - 1] > last) {
          x[n - 1] = last;
          vx[n - 1] = -vx[n - 1].abs() * 0.3;
        }
      }
    }
    if (drag >= 0) return true;
    // A swing of 0.05° is a third of a dp at the hem of a 310 dp piece: stop there, not seconds later.
    for (var i = 0; i < n; i++) {
      if (vx[i].abs() > 0.4 ||
          (x[i] - tx[i]).abs() > 0.25 ||
          (turn[i] - tturn[i]).abs() > 0.05 ||
          vturn[i].abs() > 0.05 ||
          swing[i].abs() > 0.05 ||
          vswing[i].abs() > 0.25 ||
          lift[i] > 0.01) {
        return true;
      }
    }
    return false;
  }
}

class ClothingRail extends StatefulWidget {
  const ClothingRail({
    super.key,
    required this.items,
    required this.onMove,
    required this.onDelete,
    this.caption,
    this.action,
    this.autoplay = false,
    this.show,
    this.interval = const Duration(milliseconds: 2600),
    this.actions,
    this.brushIn = true,
  });

  final List<RailGarment> items;

  /// The piece at [from] was dropped at [to].
  final void Function(int from, int to) onMove;
  final ValueChanged<RailGarment> onDelete;

  /// Shown under the rail while nothing faces the front.
  final String? caption;

  /// Call to action under the caption.
  final Widget? action;

  /// The id of a piece to turn to the front (one just added).
  final String? show;

  /// Turns the pieces to the front one by one until the user interacts.
  final bool autoplay;
  final Duration interval;

  /// What a lifted piece's page can do besides turning and deleting.
  final PieceActions? actions;

  /// A hand brushes along the hangers when the rail first appears; false for a rail seen before.
  final bool brushIn;

  @override
  State<ClothingRail> createState() => _ClothingRailState();
}

class _ClothingRailState extends State<ClothingRail> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _focus = FocusNode(debugLabel: 'clothing rail');
  late List<RailGarment> _items = [...widget.items]; // in the order shown (changes live while a piece is dragged)
  late RailSim _sim = RailSim(_items.length)..sideW = _items.map(_sideWidth).toList();
  Duration? _last;

  double _width = 0, _h = 300;
  bool _carousel = false, _reduced = false, _playing = false;
  int? _active, _open;
  int _heroes = 0; // bumped after a piece's page closes (see _openAt)
  int _carouselIndex = 0;
  Timer? _auto, _hold;
  final _brush = <Timer>[];

  // pointer
  int _pid = -1, _pIndex = -1;
  Offset _pStart = Offset.zero;
  bool _moved = false, _slid = false, _pMouse = false;
  bool _keyboard = false; // focus ring only after keyboard use, like :focus-visible
  double _swipe = 0, _lastX = 0, _lastT = 0, _v = 0;
  String? _dragId; // piece lifted off the rail
  int? _frozenFront; // carousel: the slot facing you stays put while a piece is carried

  final _clock = Stopwatch()..start();
  double _now() => _clock.elapsedMicroseconds / 1e6;
  int get _n => _items.length;

  /// Bumped each frame of the physics: only the stage listens, so the words, dots and button under it are
  /// built again only when they change.
  final _frame = ValueNotifier(0);

  // drop shadows blurred once (see _shadowFor), for one rail height, theme and screen
  final _shadows = <String, ({ui.Image image, Rect at})>{};
  final _baking = <String>{};
  String? _shadowsAt;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick); // not lazily: a rail that never moved would make it in dispose()
    _playing = widget.autoplay;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      precacheFaces(context, _items, backs: false);
      _present();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  /// Turns [ClothingRail.show] to the front and stops the parade there.
  void _present() {
    final i = widget.show == null ? -1 : _items.indexWhere((g) => g.id == widget.show);
    if (i < 0) return;
    _stopAuto();
    _choose(i);
  }

  @override
  void didUpdateWidget(ClothingRail old) {
    super.didUpdateWidget(old);
    if (old.show != widget.show) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _present() : null);
    if (identical(old.items, widget.items)) return;
    final activeId = _active == null ? null : _items[_active!].id;
    final next = [...widget.items];
    _sim = _sim.remap([for (final g in _items) g.id], [for (final g in next) g.id], next.map(_sideWidth).toList());
    final fresh = {for (final g in next) g.id}.difference({for (final g in _items) g.id});
    _items = next;
    final a = activeId == null ? -1 : _items.indexWhere((g) => g.id == activeId);
    _active = a < 0 ? null : a;
    _carouselIndex = _carouselIndex.clamp(0, math.max(0, _n - 1));
    if (_width > 0) {
      final s = railSize(_width, _sim.sideW);
      _h = s.h;
      _carousel = s.carousel;
      _retarget();
      for (var i = 0; i < _n; i++) {
        if (fresh.contains(_items[i].id)) {
          _sim.x[i] = _sim.tx[i]; // a piece put back (Undo) appears in its place
          _sim.turn[i] = _sim.tturn[i];
        }
      }
      if (!TickerMode.of(context)) _sim.snap(); // changed while hidden: it is already in place when shown
      _kick();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _auto?.cancel();
    _hold?.cancel();
    for (final t in _brush) {
      t.cancel();
    }
    _focus.dispose();
    _frame.dispose();
    _dropShadows();
    super.dispose();
  }

  void _layout(double width) {
    if ((width - _width).abs() < 0.5) return;
    final first = _width == 0;
    final s = railSize(width, _sim.sideW);
    _width = width;
    _h = s.h;
    _carousel = s.carousel;
    _retarget(snap: first || !TickerMode.of(context)); // hidden (another section is shown): no glide stored up for later
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _kick();
      if (first && widget.brushIn && _brush.isEmpty && !_reduced) {
        for (var i = 0; i < _n; i++) {
          _brush.add(Timer(Duration(milliseconds: 120 + i * 55), () {
            if (!mounted || i >= _n) return;
            _impulse(i, 46 - i * 2.5);
            _kick();
          }));
        }
      }
      if (first) _scheduleAuto();
    });
  }

  void _retarget({bool snap = false}) {
    final front = _carousel ? (_frozenFront ?? _active ?? _carouselIndex) : _active;
    final xs = railTargets(_h, _width, _carousel, front, _sim.sideW);
    for (var i = 0; i < _n; i++) {
      _sim.tx[i] = xs[i] + (_carousel ? _swipe : 0);
      _sim.tturn[i] = i == front ? 0 : kRest;
    }
    if (snap || _reduced) _sim.snap();
  }

  void _kick() {
    if (_reduced) {
      _sim.snap();
      if (mounted) setState(() {});
      return;
    }
    if (!_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _last == null ? 1 / 60 : math.min(0.034, (elapsed - _last!).inMicroseconds / 1e6);
    _last = elapsed;
    if (!_sim.step(dt, _h, _width, _carousel)) {
      _ticker.stop();
      _sim.settle();
    }
    _frame.value++;
  }

  void _impulse(int i, double amount) {
    if (_reduced || i < 0 || i >= _n) return;
    _sim.vswing[i] += amount;
  }

  void _choose(int? i) {
    if (_active == i) return;
    if (i != null) {
      _impulse(i - 1, -30);
      _impulse(i + 1, 30);
      _carouselIndex = i;
    }
    if (_active != null) {
      _impulse(_active! - 1, 14);
      _impulse(_active! + 1, -14);
    }
    setState(() => _active = i);
    _retarget();
    _kick();
  }

  void _scheduleAuto() {
    _auto?.cancel();
    if (!_playing || _reduced || _open != null || _n == 0) return;
    _auto = Timer(_active == null ? const Duration(milliseconds: 1100) : widget.interval, () {
      if (!mounted) return;
      // nothing parades under a sheet or a piece's page: it waits for its own page to be on top again
      // (and not while its section is hidden behind another: TickerMode is off there, main.dart ADR-25)
      if (_n > 0 && TickerMode.of(context) && (ModalRoute.isCurrentOf(context) ?? true)) _choose(_active == null ? 0 : (_active! + 1) % _n);
      _scheduleAuto();
    });
  }

  void _stopAuto() {
    _playing = false;
    _auto?.cancel();
  }

  Future<void> _openAt(int i) async {
    _stopAuto();
    _choose(i);
    _open = i;
    await openPiece(
      context,
      items: _items,
      index: i,
      // keep the rail in step behind the detail, so closing flies the piece to its own hanger
      onShow: (id) {
        final j = _items.indexWhere((g) => g.id == id);
        if (j < 0) return;
        _choose(j);
        _open = j;
      },
      onDelete: widget.onDelete,
      actions: widget.actions,
    );
    if (!mounted) return;
    // A new hero for the pieces: the one the page flew up from keeps its placeholder (the piece hidden) until a flight
    // comes back to it, and none does when the page closed onto another section (the Wardrobe is hidden then, its
    // heroes off: main.dart's HeroMode, ADR-25). Made before the close flight starts, so a normal close lands on it.
    setState(() => _heroes++);
    final last = _open ?? i;
    _open = null;
    _impulse(last, (last.isOdd ? 1 : -1) * 44.0);
    _kick();
    _focus.requestFocus();
  }

  int? _nearest(Offset p) {
    if (p.dy < 0 || p.dy > _h + 46) return null;
    int? best;
    var dist = double.infinity;
    for (var i = 0; i < _n; i++) {
      final half = footprint(_h, _sim.turn[i], _sim.sideW[i]) / 2 + 4;
      final d = (p.dx - _sim.x[i]).abs();
      if (d < half && d < dist) {
        best = i;
        dist = d;
      }
    }
    return best;
  }

  // ---- carrying a piece to a new place ---------------------------------------------------

  void _lift(int i, double atX) {
    _stopAuto();
    _hold?.cancel();
    _frozenFront = _carousel ? (_active ?? _carouselIndex) : null;
    setState(() => _dragId = _items[i].id); // the hint under the rail changes
    _sim.drag = i;
    _sim.grab = atX - _sim.x[i];
    _kick();
  }

  void _carry(double toX) {
    var d = _sim.drag;
    _sim.x[d] = toX - _sim.grab;
    _sim.vx[d] = _v * 1000;
    final slack = footprint(_h, kRest) * 0.25;
    var to = passTo(d, _sim.x[d], _sim.tx, slack);
    if (to != d) setState(() {}); // the dots follow the new order
    while (to != d) {
      HapticFeedback.selectionClick();
      _sim.swap(d, to);
      final t = _items[d];
      _items[d] = _items[to];
      _items[to] = t;
      if (_active == d) {
        _active = to;
      } else if (_active == to) {
        _active = d;
      }
      d = _sim.drag = to;
      _retarget();
      to = passTo(d, _sim.x[d], _sim.tx, slack);
    }
    _kick();
  }

  void _drop() {
    final d = _sim.drag;
    _sim.drag = -1;
    _frozenFront = null;
    final id = _dragId;
    setState(() => _dragId = null);
    if (d < 0 || id == null) return;
    final from = widget.items.indexWhere((g) => g.id == id);
    if (_carousel) _choose(d); // the carried piece comes round to face you
    _retarget();
    _kick();
    if (from >= 0 && from != d) widget.onMove(from, d);
  }

  // ---- pointer ---------------------------------------------------------------------------

  void _onDown(PointerDownEvent e) {
    if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryMouseButton) return;
    _pid = e.pointer;
    _keyboard = false;
    _pIndex = _nearest(e.localPosition) ?? -1;
    _pStart = e.localPosition;
    _moved = _slid = false;
    _pMouse = e.kind == PointerDeviceKind.mouse;
    _swipe = 0;
    _lastX = e.localPosition.dx;
    _lastT = _now();
    _v = 0;
    _focus.requestFocus();
    // On a phone the rail swipes like a carousel, so carrying a piece starts with a long press.
    if (_carousel && !_pMouse && _pIndex >= 0) {
      final i = _pIndex, pointer = e.pointer;
      _hold = Timer(const Duration(milliseconds: 420), () {
        if (!mounted || _moved || _pid != pointer) return;
        HapticFeedback.mediumImpact();
        _moved = true;
        _lift(i, _pStart.dx);
        setState(() {});
      });
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pid) return;
    final p = e.localPosition;
    final dx = p.dx - _pStart.dx;
    final now = _now();
    if (!_moved && dx.abs() > 6 && dx.abs() > (p.dy - _pStart.dy).abs()) {
      _moved = true;
      _hold?.cancel();
      _stopAuto();
      if (!_carousel && _pIndex >= 0) _lift(_pIndex, _pStart.dx); // from where it was pressed: a fast drag loses nothing
    } else if (!_moved && (p - _pStart).distance > 10) {
      _slid = true; // scrolling the page, not holding or tapping a piece (and back again without letting go is no tap either)
      _hold?.cancel();
    }
    if (!_moved) return;
    final before = _v, dt = now - _lastT;
    final v = (p.dx - _lastX) / math.max(1.0, dt * 1000); // px per ms
    _v = _v * 0.6 + v * 0.4;
    _lastX = p.dx;
    _lastT = now;
    if (_sim.drag >= 0) {
      _carry(p.dx);
    } else if (_carousel) {
      // The rail stays under the finger: every piece moves as far as the finger did (chasing its target on the
      // spring, it trailed by 0.15 s of motion) and sways back as the finger speeds up, as step() sways it.
      final by = dx - _swipe, sway = _clamp((_v - before) * 4.5, -27 * dt, 27 * dt);
      for (var i = 0; i < _n; i++) {
        _sim.x[i] += by;
        _impulse(i, -sway);
      }
      _swipe = dx;
      _retarget(); // (with reduced motion this snaps them onto the targets)
      _kick();
    }
  }

  void _onUp(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pid) return;
    _pid = -1;
    _hold?.cancel();
    if (_sim.drag >= 0) {
      _drop();
      return;
    }
    if (_moved && _carousel) {
      if (_n == 0) {
        _swipe = 0; // an empty rail: nothing to turn to (clamp(0, -1) threw)
        return;
      }
      final dx = e.localPosition.dx - _pStart.dx;
      final cur = _active ?? _carouselIndex;
      final step = (dx.abs() > 40 || _v.abs() > 0.45) ? (dx < 0 ? 1 : -1) : 0;
      final fling = _now() - _lastT > 0.1 ? 0.0 : _v * 1000; // a finger that stopped before letting go hands over no speed
      _swipe = 0;
      _choose((cur + step).clamp(0, _n - 1));
      _retarget();
      for (var i = 0; i < _n; i++) {
        _sim.vx[i] += fling; // the rail goes on at the finger's speed, and the spring takes it from there
        _impulse(i, _clamp(-_v * 22, -30, 30));
      }
      _kick();
      return;
    }
    if (cancelled || _moved || _slid || _pIndex < 0) return;
    _stopAuto();
    if (!_pMouse && _active != _pIndex) {
      _choose(_pIndex); // touch: first tap turns it, second tap lifts it
    } else {
      _openAt(_pIndex);
    }
  }

  void _onHover(PointerHoverEvent e) {
    if (_carousel || _open != null || e.kind != PointerDeviceKind.mouse) return;
    final hit = _nearest(e.localPosition);
    final cur = _active;
    if (cur != null && hit != cur) {
      final keep = (e.localPosition.dx - _sim.x[cur]).abs() < footprint(_h, 0) / 2 + 14;
      if (keep && (hit == null || e.localPosition.dy < _h + 40)) return;
    }
    if (hit != null) {
      _stopAuto();
      _choose(hit);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (!_keyboard) setState(() => _keyboard = true);
    final from = _active ?? _carouselIndex;
    int? next;
    if (k == LogicalKeyboardKey.arrowRight) next = math.min(_n - 1, from + 1);
    if (k == LogicalKeyboardKey.arrowLeft) next = math.max(0, from - 1);
    if (k == LogicalKeyboardKey.home) next = 0;
    if (k == LogicalKeyboardKey.end) next = _n - 1;
    if ((k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space) && _n > 0) {
      _openAt(_active ?? from);
      return KeyEventResult.handled;
    }
    if (next == null || _n == 0) return KeyEventResult.ignored;
    _stopAuto();
    _choose(next);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = cs.onSurface;
    return LayoutBuilder(builder: (context, c) {
      _layout(c.maxWidth);
      final current = _active == null ? null : _items[_active!];
      final hint = _dragId != null
          ? 'Let go to hang it here'
          : _carousel
              ? 'Swipe along the rail · tap to lift · hold a piece to move it'
              : 'Brush along the rail · drag a hanger to move it · click to lift';
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: _carousel ? 8 : 20), // a phone needs the room for the words under the rail
          // the only part built each frame; no 360° button over it any more (owner, 1 Dec 2026: ADR-18)
          ListenableBuilder(listenable: _frame, builder: (context, _) => _stage(context)),
          if (_carousel && _n > 1) _dots(fg),
          Padding(
            padding: EdgeInsets.fromLTRB(24, _carousel ? 10 : 16, 24, 32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // The name and two lines of description always take the same room, and the hint sits under that room,
              // outside the fade: it moved by a line whenever a piece's description had one line instead of two.
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(64)),
                child: Semantics(
                  liveRegion: true,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    // new caption fades in, old one leaves at once (no overlapping text)
                    layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
                    child: Column(
                      key: ValueKey(current?.id ?? '_caption'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(current?.name ?? widget.caption ?? '',
                            maxLines: current == null ? null : 1, // a piece's name on one line (its page has the whole of it)
                            overflow: current == null ? null : TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: fg)),
                        if (current?.description != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 360),
                              child: Text(current!.description!,
                                  maxLines: 2, // the whole of it is on the piece's page
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13, height: 1.5, color: cs.onSurfaceVariant)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_n > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, letterSpacing: 0.3, color: cs.onSurfaceVariant.withValues(alpha: 0.8))),
                ),
              if (widget.action != null) ...[const SizedBox(height: 16), widget.action!],
            ]),
          ),
        ],
      );
    });
  }

  Widget _stage(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final railY = (_h * 0.07).roundToDouble() + 10;
    final railR = math.max(3.0, ((4.6 / 310) * _h * 10).roundToDouble() / 10);
    final d = _sim.drag;
    final order = [
      for (var i = 0; i < _n; i++)
        if (i != _active && i != d) i,
      if (_active != null && _active != d) _active!,
      if (d >= 0) d,
    ];
    return Semantics(
      label: 'Clothing rail',
      container: true,
      child: Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        onFocusChange: (_) => setState(() {}),
        child: MouseRegion(
          cursor: d >= 0 ? SystemMouseCursors.grabbing : SystemMouseCursors.click,
          onHover: _onHover,
          onExit: (_) {
            if (!_carousel && _pid < 0 && _open == null) _choose(null);
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: (e) => _onUp(e, cancelled: true),
            child: SizedBox(
              width: _width,
              height: (railY + _h * 1.05 + 12).roundToDouble(),
              child: Stack(clipBehavior: Clip.hardEdge, children: [
                _rail(cs, railY, railR),
                // the shadows first, under all the pieces: in its piece's own box the front piece's shadow darkened its
                // neighbour while it turned. A carried piece keeps its own right under itself, over the others.
                if (perfOn('shadow'))
                  for (final i in order)
                    if (i != d && (i == _active || _onScreen(i))) _shadow(i, railY),
                for (final i in order) ...[
                  if (i == d && perfOn('shadow')) _shadow(i, railY),
                  if (i == _active || i == d || _onScreen(i)) _piece(cs, i, railY) else _offScreen(i, railY),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rail(ColorScheme cs, double railY, double railR) {
    final muted = cs.onSurfaceVariant;
    final fg = cs.onSurface;
    Widget bracket() => Container(
          width: 16,
          height: 28,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            gradient: LinearGradient(colors: [
              Color.lerp(muted, Colors.white, 0.4)!,
              muted,
              Color.lerp(muted, Colors.black, 0.4)!,
            ], stops: const [
              0,
              0.55,
              1
            ]),
            boxShadow: [BoxShadow(color: fg.withValues(alpha: 0.18), blurRadius: 6, offset: const Offset(0, 3))],
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (var k = 0; k < 2; k++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, color: fg.withValues(alpha: 0.35))),
              ),
          ]),
        );
    return Positioned(
      left: 0,
      right: 0,
      top: railY - railR,
      height: railR * 2,
      child: IgnorePointer(
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0,
            right: 0,
            top: railR * 2,
            height: 16,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient:
                    LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [fg.withValues(alpha: 0.12), fg.withValues(alpha: 0)]),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(muted, Colors.white, 0.65)!,
                    Colors.white,
                    Color.lerp(muted, Colors.white, 0.3)!,
                    muted,
                    Color.lerp(muted, Colors.black, 0.45)!,
                  ],
                  stops: const [0, 0.18, 0.38, 0.62, 1],
                ),
                boxShadow: [BoxShadow(color: fg.withValues(alpha: 0.18), offset: const Offset(0, 1))],
              ),
            ),
          ),
          Positioned(left: 6, top: railR - 14, child: bracket()),
          Positioned(right: 6, top: railR - 14, child: bracket()),
        ]),
      ),
    );
  }

  /// Whether piece [i], swung and with its shadow, can reach the screen. A phone's carousel shows three
  /// pieces of ten or more, and every piece painted costs the GPU a blurred shadow and its layers each frame.
  bool _onScreen(int i) {
    final reach = _h * kAspect * 0.75; // half its width, plus a swing and the shadow
    return _sim.x[i] + reach > 0 && _sim.x[i] - reach < _width;
  }

  /// A piece off the screen: not painted, but still in its place for TalkBack (and tests).
  Widget _offScreen(int i, double railY) {
    final it = _items[i], w = _h * kAspect;
    return Positioned(
      key: ValueKey(it.id),
      left: _sim.x[i] - w / 2,
      top: railY - kHookTop * _h,
      width: w,
      height: _h,
      child: Semantics(button: true, selected: _active == i, label: it.name, onTap: () => _openAt(i), child: const SizedBox.expand()),
    );
  }

  /// [it]'s drop shadow blurred once into a small picture, so a resting piece costs no blur pass a frame on the
  /// phone's GPU; null until it is made, and the live blur stands in meanwhile, so nothing pops.
  ({ui.Image image, Rect at})? _shadowFor(RailGarment it, bool dark, double sigma) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final at = '$_h $dark $dpr';
    if (at != _shadowsAt) {
      _dropShadows(); // another height or theme: other pictures
      _shadowsAt = at;
    }
    final key = '${it.image} ${it.cutout} ${isTopType(it.type)}';
    final have = _shadows[key];
    if (have != null || !_baking.add(key)) return have;
    // ponytail: a quarter of the screen's pixels is plenty under a blur; a photo that will not load is not
    // tried again until the height or theme changes (its live shadow is empty too).
    _bakeShadow(it, _shadowTint(dark), _h * kAspect, _h, sigma, math.max(0.5, dpr / 4), createLocalImageConfiguration(context)).then((s) {
      if (s == null) return;
      if (!mounted || at != _shadowsAt) {
        s.image.dispose();
        return;
      }
      _shadows[key] = s;
      _frame.value++;
    });
    return null;
  }

  void _dropShadows() {
    for (final s in _shadows.values) {
      s.image.dispose();
    }
    _shadows.clear();
    _baking.clear();
  }

  /// Piece [i]'s soft drop shadow, narrowing as it turns edge-on (deeper while lifted). It moves as its piece does.
  Widget _shadow(int i, double railY) {
    final it = _items[i];
    final h = _h, w = h * kAspect;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final blur = math.max(3.0, h * 0.022) / 2;
    final lift = _sim.lift[i];
    // at rest the shadow is a picture blurred once; picked up, it grows, so it is blurred live (one piece at most)
    final baked = perfOn('bake') && lift < 0.01 ? _shadowFor(it, dark, blur) : null;
    return Positioned(
      key: ValueKey('shadow-${it.id}'),
      left: _sim.x[i] - w / 2,
      top: railY - kHookTop * h - h * 0.045 * lift,
      width: w,
      height: h,
      child: IgnorePointer(
        child: Transform.rotate(
          angle: rad(_sim.swing[i]),
          alignment: const Alignment(0, -1 + 2 * kHookTop),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.translationValues(w * 0.05, h * (0.035 + 0.035 * lift), 0)
              ..multiply(Matrix4.diagonal3Values(math.max(0.12, math.cos(rad(_sim.turn[i])).abs()), 1, 1)),
            child: baked != null
                ? Stack(clipBehavior: Clip.none, children: [
                    Positioned.fromRect(rect: baked.at, child: RawImage(image: baked.image, fit: BoxFit.fill, filterQuality: FilterQuality.low)),
                  ])
                : ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: blur * (1 + 0.8 * lift), sigmaY: blur * (1 + 0.8 * lift)),
                    child: photo(it.image, tint: _shadowTint(dark), mode: BlendMode.srcIn, cutout: it.cutout, top: isTopType(it.type)),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _piece(ColorScheme cs, int i, double railY) {
    final it = _items[i];
    final h = _h, w = h * kAspect;
    final angle = _sim.turn[i];
    final e = _clamp(1 - angle / kRest, 0, 1);
    // The side picture and the front change places outright, just after the turn starts, where they are nearly as wide
    // as each other. Cross-faded half way, both were see-through for a frame, one a thin line and the other almost full
    // width: the grey flash in the owner's recording (docs/scroll-qa). Far above the turn spring's leftover wobble at rest.
    final side = it.sideImage != null, front = !side || e > 0.06;
    final lag = _clamp(-_sim.vswing[i] * 0.018, -5, 5);
    final ring = _keyboard && _focus.hasFocus && _active == i;
    final lift = _sim.lift[i];

    return Positioned(
      key: ValueKey(it.id),
      left: _sim.x[i] - w / 2,
      top: railY - kHookTop * h - h * 0.045 * lift,
      width: w,
      height: h,
      child: Semantics(
        button: true,
        selected: _active == i,
        label: it.name,
        onTap: () => _openAt(i),
        child: Transform.rotate(
          angle: rad(_sim.swing[i]),
          alignment: const Alignment(0, -1 + 2 * kHookTop),
          child: Stack(clipBehavior: Clip.none, children: [
            if (it.sideImage != null)
              Positioned.fill(
                child: Opacity(
                  opacity: front ? 0 : 1,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: perspective(math.min(1, e * 2) * -84),
                    child: photo(it.sideImage!, cutout: it.cutout, top: isTopType(it.type), face: Face.side),
                  ),
                ),
              ),
            Positioned.fill(
              child: Opacity(
                opacity: front ? 1 : 0,
                child: Transform(
                  alignment: Alignment.center,
                  transform: perspective(angle),
                  child: Transform(
                    alignment: Alignment.topCenter,
                    transform: Matrix4.skewX(rad(lag)),
                    // the side picture has no shade, so the front takes its own on as it comes round: no jump at the swap
                    child: Hero(
                      key: ValueKey(_heroes),
                      tag: 'piece-${it.id}',
                      createRectTween: (a, b) => MaterialRectArcTween(begin: a, end: b),
                      child: photo(it.image, tint: Colors.black.withValues(alpha: (1 - shade(angle)) * (side ? e : 1)), cutout: it.cutout, top: isTopType(it.type)),
                    ),
                  ),
                ),
              ),
            ),
            if (ring)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: cs.primary, width: 2),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _dots(Color fg) {
    final current = _active ?? _carouselIndex;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < _n; i++)
          Semantics(
            button: true,
            selected: current == i,
            label: 'Show ${_items[i].name}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _stopAuto();
                _choose(i);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: current == i ? 24 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    color: current == i ? fg : fg.withValues(alpha: 0.25),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

Color _shadowTint(bool dark) => Colors.black.withValues(alpha: dark ? 0.6 : 0.16);

/// [it]'s silhouette in [tint], placed on its [w] x [h] box as photo() places it (garment.dart), blurred by
/// [sigma] dp, drawn once at [k] pixels a dp with room round it for the blur; [at] is where it goes on the box.
Future<({ui.Image image, Rect at})?> _bakeShadow(
    RailGarment it, Color tint, double w, double h, double sigma, double k, ImageConfiguration config) async {
  final src = await loadedImage(imageOf(it.image).resolve(config));
  if (src == null) return null;
  try {
    final bw = math.max(1, (w * k).round()), bh = math.max(1, (h * k).round()), m = (sigma * k * 3).ceil();
    final size = Size(bw.toDouble(), bh.toDouble());
    final own = isOwnPhoto(it.image), plain = own && !it.cutout;
    final rec = ui.PictureRecorder(), canvas = Canvas(rec);
    canvas.saveLayer(Rect.fromLTWH(0, 0, bw + 2.0 * m, bh + 2.0 * m), Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma * k, sigmaY: sigma * k));
    canvas.translate(m.toDouble(), m.toDouble());
    var box = Offset.zero & size;
    if (own && it.cutout && isTopType(it.type)) {
      box = onHangerBox(size); // _OnHanger(hanger: false): the top alone
    } else if (own) {
      HookPainter().paint(canvas, size); // _OnHook: its hook and bar cast a shadow too
      box = onHookBox(size);
      if (plain) canvas.clipRRect(RRect.fromRectAndRadius(box, Radius.circular(size.width * 0.05)));
    }
    paintImage(
      canvas: canvas,
      rect: box,
      image: src,
      fit: plain ? BoxFit.cover : BoxFit.contain,
      alignment: plain ? Alignment.center : Alignment.topCenter,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
      filterQuality: FilterQuality.medium,
    );
    canvas.restore();
    final picture = rec.endRecording();
    final image = await picture.toImage(bw + 2 * m, bh + 2 * m);
    picture.dispose();
    final mx = m * w / bw, my = m * h / bh;
    return (image: image, at: Rect.fromLTRB(-mx, -my, w + mx, h + my));
  } catch (_) {
    return null;
  } finally {
    src.dispose(); // the listener's own handle (the cache keeps its own)
  }
}
