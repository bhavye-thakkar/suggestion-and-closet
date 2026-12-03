// A piece lifted out of the closet: drag it, or press 360°, to turn it all the way round (a solid body, spin.dart);
// arrows or a swipe beside it for the next/previous piece, Delete to take it out.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'cutout.dart' show kColours;
import 'files.dart' show openLink;
import 'garment.dart';
import 'nav.dart';
import 'spin.dart';
import 'spin_view.dart';

/// What can be done to a piece from its page, besides turning and deleting it.
class PieceActions {
  const PieceActions({required this.setStatus, required this.edit, required this.style, this.like});

  /// Moves it to the chair, the wash, away or back; gives the piece as it is now.
  final RailGarment Function(RailGarment g, String status) setStatus;

  /// Opens its review page; gives the piece as saved, or null (cancelled, or moved to another rail).
  final Future<RailGarment?> Function(RailGarment g) edit;

  /// "What goes with this?": a look built round it.
  final void Function(RailGarment g) style;

  /// "Find something like this" (like_flow.dart); null while Shopping is off.
  final void Function(RailGarment g)? like;
}

/// Opens [items][index]. [onShow] gets the id now in hand (so the display behind can follow it);
/// [onDelete] takes a piece out of the closet.
Future<void> openPiece(
  BuildContext context, {
  required List<RailGarment> items,
  required int index,
  required ValueChanged<String> onShow,
  required ValueChanged<RailGarment> onDelete,
  PieceActions? actions,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context).push(PageRouteBuilder<void>(
    // Opaque once it is in: the Wardrobe under it is then neither drawn nor ticking. While it fades in and out the
    // route is see-through (routes.dart), so the fade still shows the Wardrobe and the piece flies home to its hanger.
    opaque: true,
    transitionDuration: Duration(milliseconds: reduced ? 0 : 600),
    reverseTransitionDuration: Duration(milliseconds: reduced ? 0 : 480),
    pageBuilder: (_, opening, ___) =>
        PieceDetail(items: items, index: index, reduced: reduced, onShow: onShow, onDelete: onDelete, actions: actions, opening: opening),
    // drive, not a new CurvedAnimation: this runs every frame of the fade, and each of those stayed listening to the route
    transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim.drive(CurveTween(curve: Curves.easeOut)), child: child),
  ));
}

class PieceDetail extends StatefulWidget {
  const PieceDetail(
      {super.key,
      required this.items,
      required this.index,
      required this.reduced,
      required this.onShow,
      required this.onDelete,
      this.actions,
      this.opening});

  final List<RailGarment> items;
  final int index;
  final bool reduced;
  final ValueChanged<String> onShow;
  final ValueChanged<RailGarment> onDelete;
  final PieceActions? actions;

  /// Its route's own animation: the 360° body is built once the piece is lifted, not during the lift.
  final Animation<double>? opening;

  @override
  State<PieceDetail> createState() => _PieceDetailState();
}

class _PieceDetailState extends State<PieceDetail> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController.unbounded(vsync: this);
  late final List<RailGarment> _items = [...widget.items];
  late int _index = widget.index;
  int _dir = 1; // +1 = moved to the next piece, -1 = previous
  bool _dragging = false;
  double _swipe = 0;

  static const _degPerPx = 0.6;

  int get _total => _items.length;

  Spin? _body;
  Timer? _soon;
  bool _round = false; // turning by itself
  bool _held = false; // the piece itself is being dragged round

  /// The face (0 front, 180 back) the turn rests on, or null while it turns or rests between faces. Not 90 and 270:
  /// there TurnedPiece shows a photographed top's side the other way round from the body.
  final _flat = ValueNotifier<double?>(0);

  @override
  void initState() {
    super.initState();
    _spin.addListener(_rest);
    // after it has been lifted off the rail: its pictures are read here and the body copied to and from its isolate,
    // which cost frames of the lift itself
    final opening = widget.opening;
    if (opening == null || opening.isCompleted) {
      _soon = Timer(Duration.zero, _build);
    } else {
      opening.addStatusListener(_lifted);
    }
  }

  void _lifted(AnimationStatus s) {
    if (s == AnimationStatus.completed && _soon == null && _body == null) _build(); // (unless another piece is on its way)
    if (s == AnimationStatus.reverse) _spin.stop(); // closing: nothing more to turn or draw
  }

  void _rest() {
    final a = _spin.value % 360;
    final face = a < 0.5 || a > 359.5 ? 0.0 : ((a - 180).abs() < 0.5 ? 180.0 : null);
    _flat.value = _held || _spin.isAnimating ? null : face;
  }

  Future<void> _build() async {
    if (!mounted) return;
    final g = _items[_index];
    // this piece and the ones either side, backs too (shoes and watches show their side and back only in here)
    precacheFaces(context, _items.sublist(math.max(0, _index - 1), math.min(_total, _index + 2)));
    final body = await spinBody(context, g);
    if (!mounted || _items.isEmpty || _items[_index].id != g.id || body == null) return;
    setState(() => _body = body);
  }

  /// Another piece is in hand: face it front, flat until its own body is there (built once it has slid in).
  void _fresh() {
    _held = false; // a finger on the last piece may never send its drag end (its detector is gone)
    _spin
      ..stop()
      ..value = 0;
    _round = false;
    _body = null;
    _soon?.cancel();
    _soon = Timer(Duration(milliseconds: widget.reduced ? 0 : 340), _build);
  }

  void _halt() {
    _spin.stop();
    _rest(); // stopping tells no listener
    if (_round) setState(() => _round = false);
  }

  void _springTo(double target, [double velocity = 0]) {
    if (_round) setState(() => _round = false);
    if (widget.reduced) {
      _spin.value = target;
      return;
    }
    _spin.animateWith(SpringSimulation(
      SpringDescription(mass: 1, stiffness: 90, damping: 2 * math.sqrt(90) * 0.82),
      _spin.value,
      target,
      velocity,
    ));
  }

  /// Nearest angle showing [face] (0 front, 180 back) from where it is now.
  void _face(double face) {
    final v = _spin.value;
    var target = (v / 360).roundToDouble() * 360 + face;
    if ((target - v).abs() > 180) target -= 360 * (target - v).sign;
    _springTo(target, _spin.velocity);
  }

  bool get _showingBack {
    final a = _spin.value % 360;
    return a > 90 && a < 270;
  }

  /// The 360° button: round and round until it is touched or pressed again.
  void _turnAround() {
    if (widget.reduced) {
      _spin.value += 45;
      return;
    }
    if (_round) return _halt();
    setState(() => _round = true);
    _spin.animateWith(_Round(_spin.value));
  }

  void _go(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= _total) {
      setState(() => _swipe = 0); // end of the closet: spring back
      return;
    }
    setState(() {
      _dir = delta;
      _index = next;
      _swipe = 0;
      _fresh();
    });
    widget.onShow(_items[next].id);
  }

  void _delete() {
    final gone = _items[_index];
    HapticFeedback.mediumImpact();
    widget.onDelete(gone);
    // always: the page behind says it, with Undo, and this one would cover that
    Navigator.of(context).maybePop();
  }

  void _status(String s) {
    final a = widget.actions;
    if (a == null) return;
    HapticFeedback.selectionClick();
    setState(() => _items[_index] = a.setStatus(_items[_index], s));
  }

  Future<void> _edit() async {
    final a = widget.actions, at = _index, id = _items[at].id;
    if (a == null) return;
    final done = await a.edit(_items[at]);
    if (done == null || !mounted || _items.length <= at || _items[at].id != id) return;
    setState(() {
      _items[at] = done;
      if (at == _index) _fresh();
    });
  }

  void _swipeEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    _dragging = false;
    if (_swipe < -60 || v < -500) {
      _go(1);
    } else if (_swipe > 60 || v > 500) {
      _go(-1);
    } else {
      setState(() => _swipe = 0);
    }
  }

  @override
  void dispose() {
    _soon?.cancel();
    widget.opening?.removeStatusListener(_lifted);
    _spin.dispose();
    _flat.dispose();
    forgetBodies(); // 6-8 MB each: nothing outlives the page
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = cs.onSurface;
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 760;
    const arrowSize = 48.0, arrowGap = 8.0;
    final it = _items[_index];
    var figH = math.min(size.height * (wide ? 0.62 : 0.5), 560.0);
    var figW = figH * kAspect;
    final maxW = math.min(560.0, size.width - 2 * (arrowSize + arrowGap) - 24);
    if (figW > maxW) {
      figW = maxW;
      figH = figW / kAspect;
    }
    final close = Navigator.of(context).maybePop;
    final cramped = size.width < 400 && MediaQuery.textScalerOf(context).scale(1) > 1.1;
    final atEnd = (_swipe < 0 && _index == _total - 1) || (_swipe > 0 && _index == 0);

    // Drag the piece itself to turn it; it keeps turning a little after you let go.
    Widget figureFor(RailGarment g) {
      // its pictures, turned: until its body is there, and while the body's first frame is drawn
      Widget turned() => AnimatedBuilder(animation: _spin, builder: (_, __) => TurnedPiece(piece: g, deg: _spin.value, lit: false));
      void let() {
        _held = false;
        _rest();
      }

      return GestureDetector(
        onTap: () => _face(_showingBack ? 0 : 180),
        onHorizontalDragStart: (_) {
          _held = true;
          _halt();
        },
        onHorizontalDragUpdate: (d) => _spin.value += d.delta.dx * _degPerPx,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (!widget.reduced && v.abs() > 50) {
            _spin.animateWith(FrictionSimulation(0.06, _spin.value, v * _degPerPx));
          }
          let();
        },
        onHorizontalDragCancel: let,
        child: Hero(
          tag: 'piece-${g.id}',
          createRectTween: (a, b) => MaterialRectArcTween(begin: a, end: b),
          // closing: it turns back to its front on the way to its hanger, instead of snapping flat on the first frame
          flightShuttleBuilder: (_, anim, way, __, to) {
            if (way == HeroFlightDirection.push) return (to.widget as Hero).child;
            final from = g.id == _items[_index].id ? (_spin.value + 180) % 360 - 180 : 0.0; // the short way round
            return AnimatedBuilder(animation: anim, builder: (_, __) => TurnedPiece(piece: g, deg: from * anim.value, lit: false));
          },
          child: switch (g.id == it.id ? _body : null) {
            null => turned(),
            // shoes and watches come off their hanger for it: another picture, faded in over the hanging one
            final body when standsAlone(g) => SpinView(
                body: body,
                angle: _spin,
                alignment: Alignment.center,
                scale: liesAlong(g) ? 1.35 : 1,
                placeholder: turned(),
                fade: widget.reduced ? Duration.zero : const Duration(milliseconds: 200),
              ),
            // At rest on its front or back the body is exactly its picture (ADR-9), only softer: 451 x 700 stretched to
            // about 1.5x. So the picture shows there and the body only while it turns; both stay built, neither blinks.
            final body => ValueListenableBuilder<double?>(
                valueListenable: _flat,
                builder: (_, face, __) => Stack(fit: StackFit.expand, children: [
                  Offstage(offstage: face != null, child: SpinView(body: body, angle: _spin, placeholder: turned())),
                  Offstage(offstage: face == null, child: TurnedPiece(piece: g, deg: face ?? 0.0, lit: false)),
                ]),
              ),
          },
        ),
      );
    }

    final alone = _body != null && standsAlone(it);
    // its own layer: each new frame of the 360° and each move of the ring's knob repaints only this
    final figure = RepaintBoundary(
        child: SizedBox(
      width: figW,
      height: figH,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: figW / 2 - 1.5,
          top: -size.height + figH * kHookTop,
          width: 3,
          height: size.height,
          child: AnimatedOpacity(
            opacity: alone ? 0 : 1, // off its hanger, nothing to hang from
            duration: const Duration(milliseconds: 200),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: LinearGradient(colors: [
                  Color.lerp(cs.onSurfaceVariant, Colors.white, 0.5)!,
                  cs.onSurfaceVariant,
                  Color.lerp(cs.onSurfaceVariant, Colors.black, 0.5)!,
                ]),
              ),
            ),
          ),
        ),
        // which way it faces
        Positioned(
          left: figW * 0.04,
          right: figW * 0.04,
          bottom: alone && liesAlong(it) ? figH * 0.2 : -figH * 0.03,
          height: math.max(26, figW * 0.12),
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _body == null ? 0 : 1,
              duration: const Duration(milliseconds: 300),
              child: CustomPaint(painter: SpinRing(_spin, fg)),
            ),
          ),
        ),
        Positioned.fill(
          child: AnimatedContainer(
            duration: _dragging ? Duration.zero : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(_swipe * (atEnd ? 0.3 : 0.8), 0, 0),
            child: AnimatedSwitcher(
              duration: widget.reduced ? Duration.zero : const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) {
                final incoming = child.key == ValueKey(it.id);
                final from = Offset((incoming ? _dir : -_dir) * 0.45, 0);
                return FadeTransition(
                  opacity: anim,
                  child: SlideTransition(position: Tween(begin: from, end: Offset.zero).animate(anim), child: child),
                );
              },
              child: KeyedSubtree(key: ValueKey(it.id), child: figureFor(it)),
            ),
          ),
        ),
      ]),
    ));

    Widget arrow(IconData icon, String label, int delta) {
      final enabled = _index + delta >= 0 && _index + delta < _total;
      return Semantics(
        button: true,
        enabled: enabled,
        label: label,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          shape: CircleBorder(side: BorderSide(color: fg.withValues(alpha: enabled ? 0.18 : 0.07))),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: enabled ? () => _go(delta) : null,
            child: SizedBox.square(dimension: arrowSize, child: Icon(icon, size: 22, color: fg.withValues(alpha: enabled ? 1 : 0.25))),
          ),
        ),
      );
    }

    // the piece between its arrows, and its 360° button under it, clear of the piece and its ring
    final stage = Column(mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        arrow(Icons.chevron_left, 'Previous piece', -1),
        const SizedBox(width: arrowGap),
        figure,
        const SizedBox(width: arrowGap),
        arrow(Icons.chevron_right, 'Next piece', 1),
      ]),
      const SizedBox(height: 18),
      SpinButton(dark: Theme.of(context).brightness == Brightness.dark, on: _round, onTap: _turnAround),
    ]);

    Widget chip(String label, VoidCallback onTap, {bool on = false}) => Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              constraints: const BoxConstraints(minHeight: 48, minWidth: 64),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                color: on ? fg : Colors.transparent,
                border: Border.all(color: fg.withValues(alpha: on ? 1 : 0.18)),
              ),
              // (an alignment would make each as wide as the page)
              child: Center(widthFactor: 1, heightFactor: 1, child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: on ? cs.surface : fg))),
            ),
          ),
        );

    final align = wide ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = wide ? TextAlign.left : TextAlign.center;
    final info = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 352),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: align, children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
          child: Column(
            key: ValueKey(it.id),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: align,
            children: [
              Text(
                '${(_index + 1).toString().padLeft(2, '0')} / ${_total.toString().padLeft(2, '0')}',
                style: TextStyle(fontFamily: 'monospace', fontSize: 11, letterSpacing: 2.2, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(it.name,
                    textAlign: textAlign, style: TextStyle(fontSize: wide ? 30 : 24, fontWeight: FontWeight.w500, letterSpacing: -0.6, color: fg)),
              ),
              if (it.description != null) ...[
                const SizedBox(height: 14),
                Text(it.description!, textAlign: textAlign, style: TextStyle(fontSize: 14, height: 1.55, color: cs.onSurfaceVariant)),
              ],
              if (it.details.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                  children: [
                    for (final d in it.details)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: fg.withValues(alpha: 0.15))),
                        child: Text(d, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      ),
                  ],
                ),
              ],
              ..._about(it, fg, cs, wide),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AnimatedBuilder(
          animation: _spin,
          builder: (_, __) => Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            chip('Front', () => _face(0), on: !_showingBack),
            chip('Back', () => _face(180), on: _showingBack),
          ]),
        ),
        const SizedBox(height: 10),
        Text('Drag the piece to turn it all the way round', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        if (widget.actions case final a?) ...[
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => a.style(it),
              style: OutlinedButton.styleFrom(foregroundColor: fg, minimumSize: const Size.fromHeight(46), shape: const StadiumBorder()),
              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.layers_outlined, size: 18),
                SizedBox(width: 8),
                Flexible(child: Text('What goes with this?', overflow: TextOverflow.ellipsis)),
              ]),
            ),
          ),
          if (a.like case final like?)
            TextButton.icon(
              onPressed: () => like(it),
              icon: const Icon(Icons.image_search_rounded, size: 18),
              label: const Text('Find something like this'),
              style: TextButton.styleFrom(foregroundColor: fg, minimumSize: const Size(48, 48)),
            ),
          const SizedBox(height: 12),
          if (it.status == 'arriving') ...[
            Text(kStatusLabels['arriving']!, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => _status('available'),
              icon: const Icon(Icons.check_rounded, size: 20),
              label: const Text('It’s here'),
              style: FilledButton.styleFrom(backgroundColor: fg, foregroundColor: cs.surface, minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
            ),
          ] else
            _StatusGrid(status: it.status ?? 'available', onPick: _status),
        ],
        if (it.link case final link?) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => openLink(Uri.parse(link)),
            icon: const Icon(Icons.north_east_rounded, size: 17),
            label: const Text('View on store'),
            style: TextButton.styleFrom(foregroundColor: fg, minimumSize: const Size(48, 48)),
          ),
        ],
      ]),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): close,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.delete): _delete,
      },
      child: Focus(
        autofocus: true,
        child: Material(
          type: MaterialType.transparency,
          child: Stack(children: [
            Positioned.fill(
              // solid: a full-screen blur under a 90% veil redrew and blurred the whole Wardrobe every frame for a 10% ghost
              child: GestureDetector(onTap: close, child: ColoredBox(color: cs.surface)),
            ),
            // Swipe beside the piece for the next one; a tap on empty space still falls through and closes.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) => _dragging = true,
                onHorizontalDragUpdate: (d) => setState(() => _swipe += d.delta.dx),
                onHorizontalDragEnd: _swipeEnd,
                onHorizontalDragCancel: () => setState(() {
                  _dragging = false;
                  _swipe = 0;
                }),
                child: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(wide ? 24 : 12, 64, wide ? 24 : 12, 24),
                      child: wide
                          ? Row(mainAxisSize: MainAxisSize.min, children: [stage, const SizedBox(width: 48), Flexible(child: info)]) // (an upright tablet has less than its 352 dp)
                          : Column(mainAxisSize: MainAxisSize.min, children: [stage, const SizedBox(height: 24), info]),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 12, 12), // the arrow where every page has it
                child: Row(children: [
                  BackButton(color: cs.onSurface),
                  const SizedBox(width: 8), // Delete keeps off the way back, and left of the piece's rod
                  cramped // the words don't fit a narrow phone at large text: Delete keeps its icon
                      ? IconButton(tooltip: 'Delete', onPressed: _delete, icon: const Icon(Icons.delete_outline, size: 20), color: cs.error)
                      : TextButton.icon(
                          onPressed: _delete,
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('Delete', style: TextStyle(fontSize: 12, letterSpacing: 0.4)),
                          style: TextButton.styleFrom(foregroundColor: cs.error),
                        ),
                  const Spacer(),
                  if (widget.actions != null)
                    size.width < 400 // nor does Edit's, at any size
                        ? IconButton(tooltip: 'Edit', onPressed: _edit, icon: const Icon(Icons.edit_outlined, size: 20), color: cs.onSurface)
                        : TextButton.icon(
                            onPressed: _edit,
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Edit', style: TextStyle(fontSize: 12, letterSpacing: 0.4)),
                            style: TextButton.styleFrom(foregroundColor: cs.onSurface),
                          ),
                  TextButton.icon(
                    onPressed: close,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.close, size: 14),
                    label: const Text('Close', style: TextStyle(fontSize: 12, letterSpacing: 0.4)),
                    style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Type, colour, pattern and fit in four columns, then the occasions.
List<Widget> _about(RailGarment it, Color fg, ColorScheme cs, bool wide) {
  final facts = [('Type', it.type), ('Colour', it.colour), ('Pattern', it.pattern), ('Fit', it.fit)].where((f) => f.$2 != null).toList();
  return [
    if (facts.isNotEmpty) ...[
      const SizedBox(height: 16),
      Wrap(alignment: wide ? WrapAlignment.start : WrapAlignment.center, spacing: 22, runSpacing: 10, children: [
        for (final (label, value) in facts)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
            const SizedBox(height: 2),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (label == 'Colour' && kColours[value] != null) ...[
                Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Color(kColours[value]!), border: Border.all(color: fg.withValues(alpha: 0.2)))),
                const SizedBox(width: 5),
              ],
              Text(value!, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: fg)),
            ]),
          ]),
      ]),
    ],
    if (it.tags.isNotEmpty) ...[
      const SizedBox(height: 12),
      Wrap(spacing: 6, runSpacing: 6, alignment: wide ? WrapAlignment.start : WrapAlignment.center, children: [
        for (final t in it.tags)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: fg.withValues(alpha: 0.07)),
            child: Text(t, style: TextStyle(fontSize: 12, color: fg)),
          ),
      ]),
    ],
  ];
}

const kStatusLabels = {'available': 'Available', 'worn': 'Worn', 'washing': 'Washing', 'unavailable': 'Away', 'arriving': 'On its way'};

/// Available, worn (on the chair), in the wash or away, as four buttons.
class _StatusGrid extends StatelessWidget {
  const _StatusGrid({required this.status, required this.onPick});

  final String status;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, fg = cs.onSurface;
    Widget one(String s) {
      final on = s == status;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: on ? null : () => onPick(s),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99), color: on ? fg : Colors.transparent, border: Border.all(color: fg.withValues(alpha: on ? 1 : 0.18))),
              // large text in a narrow column shrinks it rather than spilling out
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (on) ...[Icon(Icons.check_rounded, size: 16, color: cs.surface), const SizedBox(width: 6)],
                  Text(kStatusLabels[s]!, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: on ? cs.surface : fg.withValues(alpha: 0.75))),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Column(children: [
      Row(children: [one('available'), const SizedBox(width: 8), one('worn')]),
      const SizedBox(height: 8),
      Row(children: [one('washing'), const SizedBox(width: 8), one('unavailable')]),
    ]);
  }
}

/// Round and round, a full turn every five seconds.
class _Round extends Simulation {
  _Round(this.from);
  final double from;

  @override
  double x(double time) => from + 72 * time;
  @override
  double dx(double time) => 72;
  @override
  bool isDone(double time) => false;
}

/// The round-arrow 360° button under a lifted piece (the rail's own was removed on 1 Dec 2026, ADR-18).
class SpinButton extends StatelessWidget {
  const SpinButton({super.key, required this.dark, required this.onTap, this.on = false});

  final bool dark, on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = on ? (dark ? const Color(0xFF0A0A0A) : Colors.white) : inkOn(dark);
    return Semantics(
      toggled: on,
      child: GlassButton(
        label: 'See it all round, 360°',
        onTap: onTap,
        dark: dark,
        tint: on ? inkOn(dark) : (dark ? const Color(0xFF1C1C1E) : Colors.white), // solid
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.threesixty_rounded, size: 20, color: ink),
            const SizedBox(width: 5),
            Text('360°', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ink)),
          ]),
        ),
      ),
    );
  }
}
