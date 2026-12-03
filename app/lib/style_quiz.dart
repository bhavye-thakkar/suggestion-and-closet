// The Stylist learns the owner's taste: a short quiz (who it dresses, Western or Indian, a deck of looks to
// swipe, their build and height, the pieces they love), and a sheet that shows what it learnt and what it
// notices about the closet. Everything stays on the phone (taste.dart).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'nav.dart' show BackSheet, barStyle;
import 'outfit.dart';
import 'stylist.dart';
import 'taste.dart';

/// The Stylist's first page: what the quiz is for. Gives true for "Let's go".
Future<bool> showStylistIntro(BuildContext context) async =>
    await Navigator.of(context).push<bool>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) =>
            AnnotatedRegion<SystemUiOverlayStyle>(value: barStyle(Theme.of(context).brightness == Brightness.dark), child: const _StylistIntro()))) ??
    false;

/// Runs the quiz from [from]; gives the new taste, or null when it was closed.
Future<Taste?> runQuiz(BuildContext context, {required Closet closet, Taste from = Taste.none}) => Navigator.of(context).push<Taste>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (context) =>
        AnnotatedRegion<SystemUiOverlayStyle>(value: barStyle(Theme.of(context).brightness == Brightness.dark), child: _Quiz(closet: closet, from: from))));

class _StylistIntro extends StatelessWidget {
  const _StylistIntro();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Stack(children: [
        // a wall of looks, fading into the page
        Positioned.fill(
          child: ExcludeSemantics(
            child: ShaderMask(
              shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [cs.surface, cs.surface.withValues(alpha: 0)],
                  stops: const [0.25, 0.7]).createShader(r),
              blendMode: BlendMode.dstIn,
              child: GridView.count(
                crossAxisCount: 3,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(8),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.72,
                children: [for (final s in kStyles.take(12)) _StyleCard(style: s, compact: true)],
              ),
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: SingleChildScrollView(
              reverse: true, // a phone lying down: the buttons stay, the words scroll
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(Icons.auto_awesome_outlined, size: 16, color: cs.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text('Your own stylist', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                ]),
                const SizedBox(height: 6),
                Text('Make it yours.', style: TextStyle(fontSize: 40, height: 1.05, fontWeight: FontWeight.w800, letterSpacing: -1, color: cs.onSurface)),
                const SizedBox(height: 8),
                Text('Swipe a few looks and tap the pieces you love. The Stylist learns your taste and leans every outfit your way.',
                    style: TextStyle(fontSize: 15, height: 1.35, color: cs.onSurfaceVariant)),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: const Icon(Icons.arrow_forward_rounded),
                  iconAlignment: IconAlignment.end,
                  label: const Text('Let’s go'),
                  style: FilledButton.styleFrom(
                      backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
                ),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.lock_outline_rounded, size: 14, color: cs.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Flexible(child: Text('About 30 seconds · stays on this phone', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
                ]),
                TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
                    child: const Text('Not now')),
              ]),
            ),
          ),
        ),
        // solid, and last: it lies over the looks
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: BackButton(color: cs.onSurface, style: IconButton.styleFrom(backgroundColor: cs.surface)),
          ),
        ),
      ]),
    );
  }
}

/// A look's card: its colours as a pile of folded clothes, its name, its line and three kinds of piece.
class _StyleCard extends StatelessWidget {
  const _StyleCard({required this.style, this.compact = false, this.stamp});

  final Style style;
  final bool compact;

  /// 'like' or 'skip' while it is dragged that way.
  final String? stamp;

  @override
  Widget build(BuildContext context) {
    final sw = [for (final c in style.swatches) Color(c)];
    final light = sw[0].computeLuminance() > 0.45;
    final ink = light ? const Color(0xFF111113) : Colors.white;
    return ClipRRect(
      borderRadius: BorderRadius.circular(compact ? 14 : 26),
      child: DecoratedBox(
        decoration:
            BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [sw[0], Color.lerp(sw[0], sw[1], 0.45)!])),
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          return Stack(children: [
            // folded clothes in its colours
            for (var i = 3; i >= 1; i--)
              Positioned(
                left: w * (0.16 + (3 - i) * 0.03),
                right: w * (0.16 + (3 - i) * 0.03),
                top: h * (0.1 + (3 - i) * 0.1),
                height: h * 0.15,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: sw[i],
                    borderRadius: BorderRadius.circular(w * 0.04),
                    boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))],
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [sw[0].withValues(alpha: 0), Colors.black.withValues(alpha: light ? 0.05 : 0.35)]),
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(compact ? 8 : 18, compact ? 6 : 30, compact ? 8 : 18, compact ? 8 : 18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(style.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: compact ? 12 : 26, fontWeight: FontWeight.w800, color: ink, letterSpacing: -0.3)),
                    if (!compact) ...[
                      Text(style.line, style: TextStyle(fontSize: 14, color: ink.withValues(alpha: 0.85))),
                      const SizedBox(height: 10),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final p in style.pieces)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: ink.withValues(alpha: 0.12)),
                            child: Text(p, style: TextStyle(fontSize: 12, color: ink)),
                          ),
                      ]),
                    ],
                  ]),
                ),
              ),
            ),
            if (stamp != null)
              Positioned(
                top: 22,
                left: stamp == 'like' ? 18 : null,
                right: stamp == 'skip' ? 18 : null,
                child: Transform.rotate(
                  angle: stamp == 'like' ? -0.25 : 0.25,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: Colors.white.withValues(alpha: 0.85),
                      border: Border.all(color: stamp == 'like' ? const Color(0xFF2EA44F) : const Color(0xFFE5484D), width: 3),
                    ),
                    child: Text(stamp == 'like' ? 'LIKE' : 'SKIP',
                        style:
                            TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: stamp == 'like' ? const Color(0xFF2EA44F) : const Color(0xFFE5484D))),
                  ),
                ),
              ),
          ]);
        }),
      ),
    );
  }
}

// ---- the quiz ------------------------------------------------------------------------------------

class _Quiz extends StatefulWidget {
  const _Quiz({required this.closet, required this.from});
  final Closet closet;
  final Taste from;

  @override
  State<_Quiz> createState() => _QuizState();
}

class _QuizState extends State<_Quiz> with SingleTickerProviderStateMixin {
  int _step = 0;
  late Taste _t = Taste(who: widget.from.who, wear: widget.from.wear, shape: widget.from.shape, height: widget.from.height, loved: widget.from.loved);
  late List<Style> _deck = deckFor(_t.wear);
  int _card = 0;
  final _answers = <(String, bool)>[]; // style id, liked
  late final Set<String> _loved = {...widget.from.loved};

  /// How far the top card is dragged or flying, in dp. Only the two cards listen, so a drag rebuilds nothing else.
  late final AnimationController _x;

  /// The card already answered that is still flying away over the next one.
  int? _flying;

  static const _steps = 6;

  @override
  void initState() {
    super.initState();
    _x = AnimationController.unbounded(vsync: this); // made here, not lazily: a first touch in dispose would look up a gone context
  }

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  void _go(int step) => setState(() => _step = step);

  void _answer(bool like) {
    if (_card >= _deck.length) return;
    HapticFeedback.selectionClick();
    final fly = !MediaQuery.disableAnimationsOf(context);
    if (_flying != null || !fly) _x.value = 0; // a quick second answer: the card still flying away goes at once
    setState(() {
      _answers.add((_deck[_card].id, like));
      _flying = fly ? _card : null;
      _card++;
    });
    if (fly) {
      final w = MediaQuery.sizeOf(context).width;
      // from rest (a button) it speeds up, so the card behind rises over a few frames; thrown by a finger it keeps going
      _x.animateTo(like ? w * 1.3 : -w * 1.3,
              duration: const Duration(milliseconds: 220), curve: _x.value == 0 ? Curves.easeIn : Curves.easeOut)
          .then((_) => _land());
    }
    if (_card >= _deck.length) {
      Future<void>.delayed(const Duration(milliseconds: 260), () {
        if (mounted && _step == 2) _go(3);
      });
    }
  }

  /// The flown card is gone: the next one is on top, at rest.
  void _land() {
    if (!mounted) return;
    _x.value = 0;
    setState(() => _flying = null);
  }

  void _undo() {
    if (_answers.isEmpty) return;
    _x.value = 0;
    setState(() {
      _answers.removeLast();
      _card--;
      _flying = null;
    });
  }

  void _finish() {
    Navigator.of(context).pop(_t.copyWith(
      liked: [
        for (final (id, like) in _answers)
          if (like) id
      ],
      skipped: [
        for (final (id, like) in _answers)
          if (!like) id
      ],
      loved: _loved.toList(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final body = switch (_step) {
      0 => _choice('Who are we styling?', const [('women', 'Women', Icons.woman), ('men', 'Men', Icons.man), ('both', 'Both', Icons.wc)], _t.who, (v) {
          setState(() => _t = _t.copyWith(who: v));
          _go(1);
        }),
      1 => _choice(
            'What do you love to wear?',
            const [('western', 'Western', Icons.checkroom), ('indian', 'Indian', Icons.celebration_outlined), ('both', 'Both', Icons.style_outlined)],
            _t.wear, (v) {
          _x.value = 0;
          setState(() {
            _t = _t.copyWith(wear: v);
            _deck = deckFor(v);
            _card = 0;
            _flying = null;
            _answers.clear();
          });
          _go(2);
        }),
      2 => _swipe(cs),
      3 => _bodies(
            'Which build is closest to yours?',
            const [
              ('lean', 'Lean', 'Slim all over'),
              ('athletic', 'Athletic', 'Wide shoulders'),
              ('regular', 'Regular', 'In between'),
              ('broad', 'Broad', 'Big and solid')
            ],
            _t.shape, (v) {
          setState(() => _t = Taste(who: _t.who, wear: _t.wear, shape: v, height: _t.height));
          _go(4);
        }, note: 'Only used to pick cuts that suit you. It stays on this phone.'),
      4 => _bodies('And your height?', const [('shorter', 'Shorter', ''), ('average', 'Average', ''), ('tall', 'Tall', '')], _t.height, (v) {
          setState(() => _t = Taste(who: _t.who, wear: _t.wear, shape: _t.shape, height: v));
          _go(5);
        }),
      _ => _pieces(cs),
    };
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (left, _) {
        if (!left) _go(_step - 1);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Row(children: [
                BackButton(color: cs.onSurface), // a step back, or out of the first one: the PopScope above, as the phone's Back
                for (var i = 0; i < _steps; i++)
                  Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: cs.onSurface.withValues(alpha: i <= _step ? 0.9 : 0.15)),
                    ),
                  ),
                IconButton(tooltip: 'Close', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
              ]),
            ),
            Expanded(child: body),
          ]),
        ),
      ),
    );
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: Theme.of(context).colorScheme.onSurface)),
      );

  Widget _choice(String title, List<(String, String, IconData)> options, String? now, ValueChanged<String> pick) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      _title(title),
      const Spacer(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          for (final (id, label, icon) in options)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Semantics(
                  button: true,
                  selected: now == id,
                  label: label,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () => pick(id),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      height: math.min(200, MediaQuery.sizeOf(context).height * 0.4), // less on a phone lying down
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: cs.onSurface.withValues(alpha: now == id ? 0.14 : 0.06),
                        border: Border.all(color: now == id ? cs.onSurface : Colors.transparent, width: 2),
                      ),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(icon, size: 56, color: cs.onSurface.withValues(alpha: 0.8)),
                        const SizedBox(height: 12),
                        Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: cs.onSurface)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      const Spacer(flex: 2),
    ]);
  }

  Widget _swipe(ColorScheme cs) {
    final done = _card >= _deck.length;
    final w = MediaQuery.sizeOf(context).width;
    // Made once per answer, outside the AnimatedBuilder, so a drag frame only moves them and never rebuilds a card.
    final top = _flying ?? _card;
    Widget? topCard(String? stamp) => top < _deck.length
        ? Semantics(
            label: '${_deck[top].name}: ${_deck[top].line}. Swipe right to like, left to skip.',
            child: _StyleCard(style: _deck[top], stamp: stamp),
          )
        : null;
    final plain = topCard(null), liked = topCard('like'), skipped = topCard('skip');
    final back = top + 1 < _deck.length ? _StyleCard(style: _deck[top + 1]) : null;
    Widget round(IconData icon, Color colour, String label, VoidCallback? onTap, {bool solid = false}) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(shape: BoxShape.circle, color: solid ? colour : Colors.transparent, border: Border.all(color: colour, width: 2)),
              child: Icon(icon, color: solid ? Colors.white : colour, size: 28),
            ),
          ),
        );
    return Column(children: [
      _title('Swipe the looks'),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Stack(children: [
            if (back != null)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _x,
                  builder: (context, _) {
                    final rise = math.min(1.0, _x.value.abs() / (w * 0.25)); // it comes up as the top card leaves
                    return Transform.scale(
                      scale: 0.94 + 0.06 * rise,
                      // veiled in the page colour, not faded: an Opacity here was an offscreen layer every frame
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(color: cs.surface.withValues(alpha: 0.4 * (1 - rise)), borderRadius: BorderRadius.circular(26)),
                        child: back,
                      ),
                    );
                  },
                ),
              )
            else if (done)
              Center(child: Text('That’s all of them.', style: TextStyle(color: cs.onSurfaceVariant))),
            if (plain != null)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque, // still takes the finger while its card is flying away
                  onHorizontalDragStart: (_) {
                    if (_flying != null) _land(); // the last card is still flying away: let it go and take the next
                  },
                  onHorizontalDragUpdate: (d) {
                    if (_flying != null) _land(); // a button answered mid-drag: that card is gone, this finger holds the next
                    if (_card < _deck.length) _x.value += d.delta.dx; // also stops a snap-back under the finger
                  },
                  onHorizontalDragEnd: (d) {
                    if (_flying != null) _land();
                    final v = d.primaryVelocity ?? 0, dx = _x.value;
                    if (dx > w * 0.25 || v > 700) {
                      _answer(true);
                    } else if (dx < -w * 0.25 || v < -700) {
                      _answer(false);
                    } else {
                      _x.animateTo(0,
                          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic);
                    }
                  },
                  child: AnimatedBuilder(
                    animation: _x,
                    builder: (context, _) {
                      final dx = _x.value;
                      return Transform.translate(
                        offset: Offset(dx, 0),
                        child: Transform.rotate(angle: dx / w * 0.35, child: dx > 30 ? liked : (dx < -30 ? skipped : plain)),
                      );
                    },
                  ),
                ),
              ),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          round(Icons.close_rounded, const Color(0xFFE5484D), 'Skip this look', done ? null : () => _answer(false)),
          const SizedBox(width: 18),
          SizedBox(
            width: 96,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${math.min(_card + 1, _deck.length)} / ${_deck.length}', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              const SizedBox(height: 4),
              if (_answers.isEmpty)
                Text('← skip · like →', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant))
              else
                ActionChip(avatar: const Icon(Icons.undo_rounded, size: 16), label: const Text('Undo'), onPressed: _undo, visualDensity: VisualDensity.compact),
            ]),
          ),
          const SizedBox(width: 18),
          round(Icons.favorite_rounded, const Color(0xFF2EA44F), 'Like this look', done ? null : () => _answer(true), solid: true),
        ]),
      ),
      if (done)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: FilledButton(
            onPressed: () => _go(3),
            style: FilledButton.styleFrom(
                backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
            child: const Text('Next'),
          ),
        ),
    ]);
  }

  Widget _bodies(String title, List<(String, String, String)> options, String? now, ValueChanged<String> pick, {String? note}) {
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      _title(title),
      const Spacer(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (id, label, line) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: now == id,
                label: line.isEmpty ? label : '$label: $line',
                excludeSemantics: true,
                child: InkWell(
                  onTap: () => pick(id),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(children: [
                      SizedBox(
                          height: 150,
                          width: 70,
                          child: CustomPaint(painter: BodyPainter(id, now == id ? cs.onSurface : cs.onSurface.withValues(alpha: 0.35)))),
                      const SizedBox(height: 10),
                      Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.onSurface)),
                      if (line.isNotEmpty) Text(line, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
      if (note != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Text(note, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
      TextButton(onPressed: () => _go(_step + 1), style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant), child: const Text('Skip')),
      const Spacer(flex: 2),
    ]);
  }

  Widget _pieces(ColorScheme cs) {
    final all = [
      for (final slot in kSlots) ...?widget.closet[slot],
    ]..sort((a, b) => (isOwn(b) ? 1 : 0) - (isOwn(a) ? 1 : 0)); // the owner's own first
    return Column(children: [
      _title('Tap the pieces you love'),
      Expanded(
        child: GridView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          gridDelegate:
              const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 120, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.8),
          itemCount: all.length,
          itemBuilder: (context, i) {
            final g = all[i], on = _loved.contains(g.id);
            return Semantics(
              button: true,
              selected: on,
              label: g.name,
              excludeSemantics: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => setState(() => on ? _loved.remove(g.id) : _loved.add(g.id)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    color: cs.onSurface.withValues(alpha: 0.05),
                    border: Border.all(color: on ? cs.onSurface : Colors.transparent, width: 2),
                  ),
                  child: Stack(children: [
                    Positioned.fill(child: WornPhoto(g)),
                    if (on) Positioned(right: 0, top: 0, child: Icon(Icons.favorite_rounded, size: 20, color: cs.onSurface)),
                  ]),
                ),
              ),
            );
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: FilledButton(
          onPressed: _finish,
          style: FilledButton.styleFrom(
              backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
          child: Text(_loved.isEmpty ? 'Skip' : 'Done (${_loved.length})'),
        ),
      ),
    ]);
  }
}

/// A plain body: its build ([shape] lean … broad, or a height) changes the shoulders, waist and length.
class BodyPainter extends CustomPainter {
  BodyPainter(this.shape, this.colour);
  final String shape;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final (shoulder, waist, tall) = switch (shape) {
      'lean' => (0.46, 0.3, 1.0),
      'athletic' => (0.62, 0.32, 1.0),
      'regular' => (0.54, 0.38, 1.0),
      'broad' => (0.68, 0.56, 1.0),
      'shorter' => (0.5, 0.36, 0.78),
      'tall' => (0.5, 0.34, 1.0),
      _ => (0.52, 0.36, 0.89),
    };
    final w = size.width, h = size.height * tall, top = size.height - h, cx = w / 2;
    final paint = Paint()..color = colour;
    canvas.drawCircle(Offset(cx, top + h * 0.07), h * 0.065, paint);
    final body = Path()
      ..moveTo(cx - w * shoulder / 2, top + h * 0.17)
      ..quadraticBezierTo(cx, top + h * 0.14, cx + w * shoulder / 2, top + h * 0.17)
      ..lineTo(cx + w * (shoulder / 2 + 0.05), top + h * 0.5) // arm
      ..lineTo(cx + w * waist / 2 + 2, top + h * 0.52)
      ..lineTo(cx + w * waist / 2, top + h * 0.58)
      ..lineTo(cx + w * 0.16, top + h)
      ..lineTo(cx + w * 0.03, top + h)
      ..lineTo(cx, top + h * 0.62)
      ..lineTo(cx - w * 0.03, top + h)
      ..lineTo(cx - w * 0.16, top + h)
      ..lineTo(cx - w * waist / 2, top + h * 0.58)
      ..lineTo(cx - w * waist / 2 - 2, top + h * 0.52)
      ..lineTo(cx - w * (shoulder / 2 + 0.05), top + h * 0.5)
      ..close();
    canvas.drawPath(body, paint);
  }

  @override
  bool shouldRepaint(BodyPainter oldDelegate) => oldDelegate.shape != shape || oldDelegate.colour != colour;
}

// ---- what the Stylist learnt, and notices --------------------------------------------------------

/// The style sheet: the looks they like, fanned out, what that means, and the notes on the closet.
Future<void> showStyleSheet(BuildContext context, {required Taste taste, required Closet closet, required VoidCallback onRetake}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        final (title, line) = styleSummary(taste);
        final liked = [
          for (final s in kStyles)
            if (taste.liked.contains(s.id)) s
        ].take(3).toList();
        final notes = wardrobeNotes(closet, taste: taste);
        return BackSheet(
            child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (liked.isNotEmpty)
              SizedBox(
                height: 150,
                child: Stack(alignment: Alignment.center, children: [
                  for (final (i, s) in liked.indexed)
                    Transform.translate(
                      offset: Offset((i - (liked.length - 1) / 2) * 70, i == 1 ? -6 : 0),
                      child: Transform.rotate(
                          angle: (i - (liked.length - 1) / 2) * 0.14, child: SizedBox(width: 100, height: 138, child: _StyleCard(style: s, compact: true))),
                    ),
                ]),
              ),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: cs.onSurface)),
            const SizedBox(height: 4),
            Text(line, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant)),
            const SizedBox(height: 18),
            Text('What I notice', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface)),
            const SizedBox(height: 6),
            if (notes.isEmpty) Text('Nothing to say yet: your closet looks well balanced.', style: TextStyle(fontSize: 13.5, color: cs.onSurfaceVariant)),
            for (final n in notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Container(width: 4, height: 4, decoration: BoxDecoration(shape: BoxShape.circle, color: cs.onSurfaceVariant))),
                  const SizedBox(width: 9),
                  Expanded(child: Text(n, style: TextStyle(fontSize: 13.5, height: 1.35, color: cs.onSurface))),
                ]),
              ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                onRetake();
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(taste.isEmpty ? 'Teach me your style' : 'Take the quiz again'),
              style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size.fromHeight(48), shape: const StadiumBorder()),
            ),
          ]),
        ));
      },
    );
