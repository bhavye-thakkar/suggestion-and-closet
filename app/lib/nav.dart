// The floating section bar (Today, Wardrobe, Stylist and +), and the liquid glass everything floats on.
// The droplet and the glass are ported from the Fire-Boltt (WristCraft) app's nav bar
// (Desktop/api/wristcraft/lib/shared/widgets/nav_bar.dart + liquid_glass.dart).
import 'perf.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class RailCategory {
  const RailCategory(this.id, this.label, this.icon);

  final String id;
  final String label;

  /// 24 x 24 outline icon as SVG path data (absolute M/L/Q/C/Z only).
  /// The website draws the same paths (web/components/closet/catalog.ts).
  final String icon;
}

const railCategories = [
  RailCategory('tees-shirts', 'T-shirts & Shirts', 'M8 3 L4 5.5 L2.5 10 L6 11 L6 21 L18 21 L18 11 L21.5 10 L20 5.5 L16 3 Q12 6.5 8 3 Z'),
  RailCategory('bottom-wear', 'Bottom wear', 'M6.5 3 L17.5 3 L19 21 L14 21 L12 10 L10 21 L5 21 Z M6.5 6.5 L17.5 6.5'),
  RailCategory('socks', 'Socks', 'M8 3 L14 3 L14 12.5 L18.6 15.2 Q20.8 16.6 19.6 18.9 Q18.4 21.2 15.9 20.1 L10 17.4 Q8 16.4 8 14.2 Z M8 6.5 L14 6.5'),
  RailCategory('shoes', 'Shoes',
      'M2.5 18 L2.5 10.5 Q2.5 9 4 9 L7.5 9 Q8.5 11.6 11 12 L19 13.8 Q21.5 14.4 21.5 16.8 L21.5 18 Z M2.5 15.5 L21.5 15.5 M9.6 11.5 L10.8 10.2 M12.2 12.3 L13.4 11'),
  RailCategory('watches', 'Watches',
      'M12 7 C14.8 7 17 9.2 17 12 C17 14.8 14.8 17 12 17 C9.2 17 7 14.8 7 12 C7 9.2 9.2 7 12 7 Z M9.5 7.6 L10 3 L14 3 L14.5 7.6 M9.5 16.4 L10 21 L14 21 L14.5 16.4 M12 9.8 L12 12 L13.6 13'),
];

const kTodayIcon =
    'M12 8 C14.2 8 16 9.8 16 12 C16 14.2 14.2 16 12 16 C9.8 16 8 14.2 8 12 C8 9.8 9.8 8 12 8 Z M12 2.5 L12 4.5 M12 19.5 L12 21.5 M2.5 12 L4.5 12 M19.5 12 L21.5 12 M5.3 5.3 L6.7 6.7 M17.3 17.3 L18.7 18.7 M5.3 18.7 L6.7 17.3 M17.3 6.7 L18.7 5.3';
const kWardrobeIcon =
    'M9.6 6.6 C9.6 5.2 10.7 4.2 12 4.2 C13.3 4.2 14.4 5.2 14.4 6.5 C14.4 7.6 13.7 8.2 12.9 8.8 C12.3 9.2 12 9.5 12 10.2 L12 11 L21 16.4 Q22 17.2 21.4 18.2 Q21.1 18.6 20.5 18.6 L3.5 18.6 Q2.9 18.6 2.6 18.2 Q2 17.2 3 16.4 L12 11';
const kStylistIcon =
    'M3.5 20.5 L13.4 10.6 M17 2.5 Q17.5 6 21 6.5 Q17.5 7 17 10.5 Q16.5 7 13 6.5 Q16.5 6 17 2.5 Z M7.5 3.5 Q7.8 5.6 9.9 5.9 Q7.8 6.2 7.5 8.3 Q7.2 6.2 5.1 5.9 Q7.2 5.6 7.5 3.5 Z M19.5 13.5 Q19.8 15.6 21.9 15.9 Q19.8 16.2 19.5 18.3 Q19.2 16.2 17.1 15.9 Q19.2 15.6 19.5 13.5 Z';
const kAddIcon = 'M12 4.5 L12 19.5 M4.5 12 L19.5 12';

const kSections = [('Today', kTodayIcon), ('Wardrobe', kWardrobeIcon), ('Stylist', kStylistIcon)];

final _pathCache = <String, Path>{};

/// Tiny SVG path reader for the absolute M/L/Q/C/Z commands the icons use.
Path svgPath(String d) => _pathCache.putIfAbsent(d, () {
      final t = RegExp(r'[MLQCZ]|-?\d*\.?\d+').allMatches(d).map((m) => m[0]!).toList();
      final p = Path();
      var i = 0;
      var cmd = 'M';
      double n() => double.parse(t[i++]);
      while (i < t.length) {
        if ('MLQCZ'.contains(t[i])) cmd = t[i++];
        switch (cmd) {
          case 'M':
            p.moveTo(n(), n());
            cmd = 'L'; // numbers after a move are lines
          case 'L':
            p.lineTo(n(), n());
          case 'Q':
            p.quadraticBezierTo(n(), n(), n(), n());
          case 'C':
            p.cubicTo(n(), n(), n(), n(), n(), n());
          case 'Z':
            p.close();
        }
      }
      return p;
    });

class IconPainter extends CustomPainter {
  IconPainter(this.d, this.color, this.width);

  final String d;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      svgPath(d),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(IconPainter oldDelegate) => oldDelegate.d != d || oldDelegate.color != color || oldDelegate.width != width;
}

/// The bar's height, and what a page leaves free above the screen's bottom edge for it (all in dp).
const kBarHeight = 62.0, kBarGap = 14.0;
double barReserve(BuildContext context) => kBarHeight + math.max(kBarGap, MediaQuery.viewPaddingOf(context).bottom) + 12;

/// Text and icons on a light or a dark page.
Color inkOn(bool dark) => dark ? const Color(0xFFFAFAFA) : const Color(0xFF111113);

/// The status bar's icons for a light or a dark page, with no band behind them (Android paints one by default).
SystemUiOverlayStyle barStyle(bool dark) => (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent);

Duration _fast(BuildContext context) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 160);

/// The floating bar: three named sections on one pane of liquid glass, a dark droplet that slides to
/// the chosen one, and a round + beside it. Every size is in dp and follows the screen's width.
class SectionBar extends StatelessWidget {
  const SectionBar({super.key, required this.selected, required this.onSelect, required this.onAdd, required this.dark, this.blur = true, this.ground});

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  /// On a dark page (a night sky, or the dark theme).
  final bool dark;

  /// What passes behind the bar is blurred. Off over a plain page (the Wardrobe's own fade): there a blur changes
  /// nothing (the glass's colour boost leaves greys as they are) and costs the phone's GPU about 4 ms a frame.
  final bool blur;

  /// Over a sky: its colours at the bar's top and bottom edge (sky.dart's skyBehindBar). The sky there is a smooth
  /// gradient, and a blur of a gradient is the gradient, so it is painted through the glass's colour boost instead
  /// of blurring the screen every frame (ADR-25). Wins over [blur]; rain and snow behind the bar are frosted out.
  final List<Color>? ground;

  @override
  Widget build(BuildContext context) {
    final row = Row(children: [
      Expanded(child: _Sections(selected: selected, onSelect: onSelect, dark: dark)),
      const SizedBox(width: 10),
      GlassButton(
        label: 'Add a piece',
        onTap: onAdd,
        dark: dark,
        radius: kBarHeight / 2,
        child: SizedBox.square(
          dimension: kBarHeight,
          child: Center(child: CustomPaint(size: const Size.square(24), painter: IconPainter(kAddIcon, inkOn(dark), 2))),
        ),
      ),
    ]);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.25, // the bar keeps its height; the pages themselves scale fully
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        // One blur for both panes, under them: each blur ends the GPU's pass and copies the whole screen, so two
        // separate ones cost twice. ponytail: while + is pressed (scaled to 0.93) a hairline of blur shows round it.
        // The same Stack either way: a Row in its place would rebuild the sections (the droplet would jump, focus would go).
        child: Stack(children: [
          Positioned.fill(
            child: ground != null && perfOn('ground')
                ? ClipPath(
                    clipper: const _BarShape(),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [for (final c in ground!) _vivid(c)])),
                    ),
                  )
                : blur && perfOn('glass')
                    ? ClipPath(clipper: const _BarShape(), child: BackdropFilter(filter: LiquidGlass._filter, child: const SizedBox.expand()))
                    : const SizedBox.shrink(),
          ),
          row,
        ]),
      ),
    );
  }
}

/// [c] as the glass's colour boost (LiquidGlass._vivid) shows it.
Color _vivid(Color c) => Color.from(
      alpha: c.a,
      red: (1.5 * c.r - 0.42 * c.g - 0.08 * c.b).clamp(0.0, 1.0),
      green: (-0.18 * c.r + 1.32 * c.g - 0.14 * c.b).clamp(0.0, 1.0),
      blue: (-0.18 * c.r - 0.42 * c.g + 1.6 * c.b).clamp(0.0, 1.0),
    );

/// The bar's two panes as one shape: the pill of sections and the round + at the right end.
class _BarShape extends CustomClipper<Path> {
  const _BarShape();

  @override
  Path getClip(Size size) => Path()
    ..addRRect(RRect.fromLTRBR(0, 0, size.width - 10 - size.height, size.height, Radius.circular(size.height / 2)))
    ..addOval(Rect.fromLTWH(size.width - size.height, 0, size.height, size.height));

  @override
  bool shouldReclip(_BarShape old) => false;
}

class _Sections extends StatefulWidget {
  const _Sections({required this.selected, required this.onSelect, required this.dark});

  final int selected;
  final ValueChanged<int> onSelect;
  final bool dark;

  static const pad = 5.0;

  @override
  State<_Sections> createState() => _SectionsState();
}

class _SectionsState extends State<_Sections> with SingleTickerProviderStateMixin {
  late final _move = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 340));
  late int _from = widget.selected;

  @override
  void didUpdateWidget(_Sections old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
      _from = old.selected;
      if (MediaQuery.disableAnimationsOf(context)) {
        _move.value = 1;
      } else {
        _move.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = inkOn(widget.dark);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Sections',
      child: LiquidGlass(
        dark: widget.dark,
        blur: false, // SectionBar blurs behind both panes at once
        shape: BorderRadius.circular(kBarHeight / 2),
        child: Padding(
          padding: const EdgeInsets.all(_Sections.pad),
          child: CustomPaint(
            // Painted, not laid out: the droplet moves without touching anything around it.
            painter: _Droplet(_move, from: _from, to: widget.selected, count: kSections.length, color: ink),
            child: Row(children: [
              for (final (i, (label, icon)) in kSections.indexed)
                Expanded(
                  child: Press(
                    label: label,
                    selected: widget.selected == i,
                    onTap: () => widget.onSelect(i),
                    child: SizedBox(
                      height: kBarHeight - 2 * _Sections.pad,
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: widget.selected == i ? (widget.dark ? const Color(0xFF0A0A0A) : Colors.white) : ink),
                        duration: _fast(context),
                        builder: (_, c, __) => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          CustomPaint(size: const Size.square(22), painter: IconPainter(icon, c!, widget.selected == i ? 1.9 : 1.6)),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown, // a narrow phone shrinks the word, never cuts it
                            child: Text(label, style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w600, color: c)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Droplet extends CustomPainter {
  _Droplet(this.move, {required this.from, required this.to, required this.count, required this.color}) : super(repaint: move);

  final Animation<double> move;
  final int from, to, count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / count, t = move.value;
    final x = ui.lerpDouble(from * w, to * w, Curves.easeInOutCubic.transform(t))!;
    // It stretches along its way and narrows across it, more on a longer trip.
    final pull = math.sin(t * math.pi) * ((from - to).abs().clamp(0, 2) / 2);
    final rect = Rect.fromCenter(
      center: Offset(x + w / 2, size.height / 2),
      width: w + 22 * pull,
      height: size.height * (1 - 0.12 * pull),
    );
    final drop = RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
    canvas.drawRRect(drop, Paint()..color = color);
    canvas.drawRRect(
      drop,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x47FFFFFF), Color(0x00FFFFFF)],
          stops: [0, 0.6],
        ).createShader(rect),
    );
    canvas.drawRRect(
      drop.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x40FFFFFF),
    );
  }

  @override
  bool shouldRepaint(_Droplet old) => old.from != from || old.to != to || old.color != color || old.count != count;
}

/// A tap target that dips while pressed, ticks, works from the keyboard and is named for screen readers.
class Press extends StatefulWidget {
  const Press({super.key, required this.label, required this.onTap, required this.child, this.selected});

  final String label;
  final VoidCallback? onTap;
  final bool? selected;
  final Widget child;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false, _focus = false;

  void _press(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  void _tap() {
    HapticFeedback.selectionClick();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    return Semantics(
      button: true,
      enabled: on,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: true,
      onTap: on ? _tap : null,
      child: FocusableActionDetector(
        enabled: on,
        mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _tap())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: on ? (_) => _press(true) : null,
          onTapUp: on ? (_) => _press(false) : null,
          onTapCancel: () => _press(false),
          onTap: on ? _tap : null,
          child: AnimatedScale(
            scale: _down ? 0.93 : 1,
            duration: _fast(context),
            curve: Curves.easeOutCubic,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: _focus ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2) : null,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// A pill or a circle of glass that can be pressed.
class GlassButton extends StatelessWidget {
  const GlassButton(
      {super.key, required this.label, required this.onTap, required this.child, required this.dark, this.radius = 24, this.blur = false, this.tint});

  final String label;
  final VoidCallback? onTap;
  final Widget child;
  final bool dark, blur;
  final double radius;
  final Color? tint;

  @override
  Widget build(BuildContext context) => Press(
        label: label,
        onTap: onTap,
        child: LiquidGlass(dark: dark, blur: blur, tint: tint, shape: BorderRadius.circular(radius), child: child),
      );
}

/// The way back at the top left of a page that stands on a sky: what the phone's Back does there, through the same
/// Navigator.maybePop (as Material's [BackButton], which the other pages have). ADR-30.
class GlassBack extends StatelessWidget {
  const GlassBack({super.key, required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) => GlassButton(
        label: 'Back',
        onTap: () => Navigator.maybePop(context),
        dark: dark,
        child: SizedBox.square(dimension: 48, child: Icon(Icons.arrow_back_rounded, size: 22, color: inkOn(dark))),
      );
}

/// What a sheet as tall as a page holds: the way back at its top left, in the same 48 dp as the drag handle, and
/// [child] under it. Material's own handle has its line to itself, so such a sheet leaves `showDragHandle` out.
/// Small sheets keep the plain handle. ADR-30.
class BackSheet extends StatelessWidget {
  const BackSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 48,
          child: Stack(alignment: Alignment.center, children: [
            Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.onSurfaceVariant, borderRadius: BorderRadius.circular(2))),
            Positioned(left: 6, child: BackButton(color: Theme.of(context).colorScheme.onSurface)),
          ]),
        ),
        // a chip that is off shows the sheet behind it, not the page's black
        Flexible(child: Theme(data: Theme.of(context).copyWith(canvasColor: Colors.transparent), child: child)),
      ]);
}

/// One line of a [GlassMenu].
class GlassItem {
  const GlassItem(this.label, {required this.onTap, this.icon, this.note, this.selected = false});

  final String label;
  final VoidCallback onTap;
  final Widget? icon;

  /// Small text at the end of the line.
  final String? note;
  final bool selected;
}

/// A dropdown on liquid glass: arrow keys, Escape, a tap outside and the phone's Back work as in any menu.
class GlassMenu extends StatefulWidget {
  const GlassMenu(
      {super.key, required this.items, required this.builder, required this.dark, this.controller, this.width = 248, this.atEnd = false, this.grid = false});

  final List<GlassItem> items;
  final Widget Function(BuildContext context, MenuController menu) builder;
  final bool dark;
  final MenuController? controller;
  final double width;

  /// Lined up with its button's right edge instead of centred under it.
  final bool atEnd;

  /// Short labels (sizes): four to a row under the first one, which keeps its line.
  final bool grid;

  @override
  State<GlassMenu> createState() => _GlassMenuState();
}

class _GlassMenuState extends State<GlassMenu> {
  late final _menu = widget.controller ?? MenuController();

  // MenuAnchor leaves Back to the page under it, which closed with what was typed in it: open, the menu is a step of
  // that page's own history.
  LocalHistoryEntry? _back;

  void _opened() => ModalRoute.of(context)?.addLocalHistoryEntry(_back = LocalHistoryEntry(onRemove: () {
        if (_back == null) return; // the menu closed by itself
        _back = null;
        _menu.close();
      }));

  void _closed() {
    final back = _back;
    _back = null;
    back?.remove();
  }

  @override
  void dispose() {
    _closed();
    super.dispose();
  }

  Widget _line(BuildContext context, GlassItem it, {bool cell = false}) {
    final ink = inkOn(widget.dark);
    return Semantics(
      selected: it.selected,
      child: MenuItemButton(
        onPressed: it.onTap,
        leadingIcon: it.icon,
        trailingIcon: cell || (it.note == null && !it.selected)
            ? null
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (it.note != null) Text(it.note!, style: TextStyle(fontSize: 13, color: ink.withValues(alpha: 0.65))),
                if (it.selected) ...[const SizedBox(width: 8), Icon(Icons.check_rounded, size: 18, color: ink)],
              ]),
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(ink),
          iconColor: WidgetStatePropertyAll(ink),
          backgroundColor: WidgetStatePropertyAll(it.selected ? ink.withValues(alpha: cell ? 0.16 : 0.08) : Colors.transparent),
          overlayColor: WidgetStatePropertyAll(ink.withValues(alpha: 0.08)),
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: cell ? 2 : 12)),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: 0)),
        ),
        child: cell ? Center(heightFactor: 1, child: Text(it.label, maxLines: 1)) : Text(it.label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const clear = WidgetStatePropertyAll(Colors.transparent);
    final GlassMenu(:items, :builder, :dark, :width, :atEnd, :grid) = widget;
    return MenuAnchor(
      controller: _menu,
      onOpen: _opened,
      onClose: _closed,
      alignmentOffset: Offset((atEnd ? -(width + 12) : -(width + 12) / 2) - 8, 8),
      clipBehavior: Clip.none,
      style: MenuStyle(
        alignment: atEnd ? Alignment.bottomRight : Alignment.bottomCenter,
        backgroundColor: clear,
        shadowColor: clear,
        surfaceTintColor: clear,
        elevation: const WidgetStatePropertyAll(0),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)), // never against the screen's edge
        side: const WidgetStatePropertyAll(BorderSide.none),
      ),
      menuChildren: [
        LiquidGlass(
          dark: dark,
          tint: dark ? const Color(0xD916161A) : const Color(0xD9FFFFFF),
          shape: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: SizedBox(
              width: width,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
                child: SingleChildScrollView(
                  primary: false, // the page under it has that one
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final it in grid ? items.take(1) : items) _line(context, it),
                    if (grid)
                      Wrap(children: [
                        // two to a row at large text
                        for (final it in items.skip(1))
                          SizedBox(width: width / (MediaQuery.textScalerOf(context).scale(15) > 18 ? 2 : 4) - 0.01, child: _line(context, it, cell: true)),
                      ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ],
      builder: (context, menu, _) {
        // its page was hidden (main.dart keeps pages, ADR-25): the menu would float over the next page
        if (!TickerMode.of(context) && menu.isOpen) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted && menu.isOpen) menu.close();
          });
        }
        return builder(context, menu);
      },
    );
  }
}

/// A pane of liquid glass, as on iOS: what passes behind it is blurred and made more vivid,
/// a sheen falls from the top and a thin rim catches the light.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({super.key, required this.shape, required this.child, this.dark = false, this.blur = true, this.tint});

  final BorderRadius shape;
  final Widget child;
  final bool dark;

  /// Off for glass over a plain sky, where there is nothing to blur and every pane costs a frame's time.
  final bool blur;

  /// A fill behind the sheen, for glass that text has to be read on.
  final Color? tint;

  static const _vivid = ColorFilter.matrix(<double>[
    1.5, -0.42, -0.08, 0, 0, //
    -0.18, 1.32, -0.14, 0, 0, //
    -0.18, -0.42, 1.6, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  static final _filter = ui.ImageFilter.compose(outer: _vivid, inner: ui.ImageFilter.blur(sigmaX: 11, sigmaY: 11));

  @override
  Widget build(BuildContext context) {
    final pane = CustomPaint(painter: _Glass(dark, tint), foregroundPainter: _Rim(shape, dark), child: child);
    return CustomPaint(
      painter: perfOn('paneshadow') ? _Shadow(shape, dark) : null,
      child: ClipRRect(borderRadius: shape, child: blur && perfOn('glass') ? BackdropFilter(filter: _filter, child: pane) : pane),
    );
  }
}

/// A soft shadow outside the pane only: under see-through glass a plain shadow would darken the glass.
class _Shadow extends CustomPainter {
  const _Shadow(this.shape, this.dark);
  final BorderRadius shape;
  final bool dark;

  // Drawn once per size into a small picture and reused: as a live clip and blur it cost the phone's GPU about
  // 3 ms a frame for the Wardrobe's six panes. It is soft, so it is kept at 1 px per dp and stretched.
  static const _m = 48.0; // how far the shadow reaches past the pane
  static final _baked = <(Size, BorderRadius, bool), ui.Image>{};

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (_baked.length > 24) {
      for (final i in _baked.values) {
        i.dispose();
      }
      _baked.clear(); // ponytail: a screen has a handful of pane sizes; this only trims after rotations and text-size changes
    }
    final image = _baked[(size, shape, dark)] ??= _bake(size);
    canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(-_m, -_m, size.width + 2 * _m, size.height + 2 * _m), Paint()..filterQuality = FilterQuality.low);
  }

  ui.Image _bake(Size size) {
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
    canvas.translate(_m, _m);
    final pane = shape.toRRect(Offset.zero & size);
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(_m))
      ..addRRect(pane));
    canvas.drawRRect(
      pane.shift(const Offset(0, 9)),
      Paint()
        ..color = dark ? const Color(0x80000000) : const Color(0x2E0B0B1E)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync((size.width + 2 * _m).ceil(), (size.height + 2 * _m).ceil());
    picture.dispose();
    return image;
  }

  @override
  bool shouldRepaint(_Shadow old) => old.shape != shape || old.dark != dark;
}

class _Glass extends CustomPainter {
  const _Glass(this.dark, this.tint);
  final bool dark;
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    if (tint != null) canvas.drawRect(rect, Paint()..color = tint!);
    final solid = tint != null && tint!.a == 1; // a filled button, lit like the droplet
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: solid
              ? const [Color(0x38FFFFFF), Color(0x00FFFFFF), Color(0x00FFFFFF)]
              : dark
                  ? const [Color(0x33FFFFFF), Color(0x14FFFFFF), Color(0x1FFFFFFF)]
                  : const [Color(0x99FFFFFF), Color(0x59FFFFFF), Color(0x73FFFFFF)],
          stops: const [0, 0.55, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Glass old) => old.dark != dark || old.tint != tint;
}

/// The bright edge: strongest at the top left where the light lands.
class _Rim extends CustomPainter {
  const _Rim(this.shape, this.dark);
  final BorderRadius shape;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
      shape.toRRect(rect).deflate(0.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark ? const [Color(0x80FFFFFF), Color(0x1AFFFFFF), Color(0x40FFFFFF)] : const [Color(0xFFFFFFFF), Color(0x66FFFFFF), Color(0xCCFFFFFF)],
          stops: const [0, 0.5, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.shape != shape || old.dark != dark;
}
