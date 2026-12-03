// The first run: five short screens on how to photograph a piece and what happens to the photos, then
// "Add my first piece" or "Look around first". Shown once (taste.json keeps that it was seen).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_flow.dart' show TipGrid;
import 'catalog.dart';
import 'garment.dart';
import 'logo.dart';
import 'nav.dart' show barStyle;
import 'outfit.dart' show wornImage;

/// Shows the screens; gives 'add' when they want to add a piece now, else null.
Future<String?> showIntro(BuildContext context) => Navigator.of(context).push<String>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (context) => AnnotatedRegion<SystemUiOverlayStyle>(value: barStyle(Theme.of(context).brightness == Brightness.dark), child: const IntroPages())));

class IntroPages extends StatefulWidget {
  const IntroPages({super.key});

  @override
  State<IntroPages> createState() => _IntroPagesState();
}

class _IntroPagesState extends State<IntroPages> {
  final _pages = PageController();
  int _at = 0;

  static const _count = 5;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _turn(int page) =>
      _pages.animateToPage(page, duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 1 : 320), curve: Curves.easeOutCubic);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final last = _at == _count - 1;
    final pages = [
      _Page(title: 'Everything you own, on one rail.', line: 'Add a piece once. Get dressed faster every morning.', art: const _Fan(), brand: true),
      const _Page(title: 'Flat or on you.', line: 'Both work. Do whatever is easiest.', art: TipGrid(only: [0, 1])),
      const _Page(title: 'Show all of it.', line: 'The whole piece, a plain wall, good light.', art: TipGrid(only: [1, 3])),
      _Page(title: 'Busy background? It comes away.', line: 'Arms, beds and rooms are cut out in one go.', art: const _Before()),
      _Page(title: 'Your photos stay yours.', line: 'Your closet lives on this phone. Only what you choose to send goes anywhere.', art: _Private(cs: cs)),
    ];
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 8, 0),
            child: Row(children: [
              // the phone's Back, through the same PopScope: a screen back, and out of the first one
              PopScope(
                canPop: _at == 0,
                onPopInvokedWithResult: (left, _) {
                  if (!left) _turn(_at - 1);
                },
                child: BackButton(color: cs.onSurface),
              ),
              for (var i = 0; i < _count; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    height: 3,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: cs.onSurface.withValues(alpha: i <= _at ? 0.9 : 0.15)),
                  ),
                ),
              if (!last)
                TextButton(
                    onPressed: () => _pages.jumpToPage(_count - 1),
                    style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
                    child: const Text('Skip'))
              else
                const SizedBox(width: 64, height: 48),
            ]),
          ),
          Expanded(
            child: PageView(controller: _pages, onPageChanged: (i) => setState(() => _at = i), children: pages),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(children: [
              FilledButton(
                onPressed: last ? () => Navigator.of(context).pop('add') : () => _turn(_at + 1),
                style: FilledButton.styleFrom(
                    backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
                child: Text(last ? 'Add my first piece' : 'Next'),
              ),
              SizedBox(
                height: 44,
                child: last
                    ? TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
                        child: const Text('Look around first'))
                    : null,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.line, required this.art, this.brand = false});

  final String title, line;
  final Widget art;
  final bool brand; // the first page says whose app this is

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 16),
            Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: art)),
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (brand) ...[
                  Row(children: [
                    const AmbaraTile(size: 28),
                    const SizedBox(width: 8),
                    Text('Ambara', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: cs.onSurface)),
                  ]),
                  const SizedBox(height: 14),
                ],
                Text(title, style: TextStyle(fontSize: 30, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: cs.onSurface)),
                const SizedBox(height: 8),
                Text(line, style: TextStyle(fontSize: 15, height: 1.35, color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Three tops fanned out.
class _Fan extends StatelessWidget {
  const _Fan();

  @override
  Widget build(BuildContext context) {
    final tops = [railItems[3], railItems[0], railItems[6]];
    return AspectRatio(
      aspectRatio: 1.25,
      child: LayoutBuilder(
        builder: (context, box) => Stack(alignment: Alignment.center, children: [
          for (final (i, g) in tops.indexed)
            Positioned(
              left: box.maxWidth * (0.06 + i * 0.27),
              top: box.maxHeight * (i == 1 ? 0.02 : 0.1),
              width: box.maxWidth * 0.42,
              height: box.maxHeight * 0.86,
              child: Transform.rotate(angle: (i - 1) * 0.16, child: Image(image: imageOf(wornImage(g.image)), fit: BoxFit.contain)),
            ),
        ]),
      ),
    );
  }
}

/// The busy photo, then the piece alone.
class _Before extends StatelessWidget {
  const _Before();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      const Expanded(child: TipGrid(only: [2])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.arrow_forward_rounded, color: cs.onSurfaceVariant)),
      Expanded(
        child: AspectRatio(
          aspectRatio: 0.82,
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: Colors.white),
            child: Padding(padding: const EdgeInsets.all(14), child: Image(image: imageOf(wornImage(railItems.first.image)), fit: BoxFit.contain)),
          ),
        ),
      ),
    ]);
  }
}

/// What stays on the phone, and the two things that leave it.
class _Private extends StatelessWidget {
  const _Private({required this.cs});
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    Widget card(IconData icon, String title, String line) => Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: cs.onSurface.withValues(alpha: 0.06)),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(shape: BoxShape.circle, color: cs.onSurface),
              child: Icon(icon, color: cs.surface, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface)),
                const SizedBox(height: 2),
                Text(line, style: TextStyle(fontSize: 13, height: 1.3, color: cs.onSurfaceVariant)),
              ]),
            ),
          ]),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      card(Icons.lock_outline_rounded, 'Photos stay on your phone', 'Cut-outs are made here, not on a server.'),
      card(Icons.auto_awesome_outlined, 'Your taste stays too', 'The Stylist’s quiz and your looks are kept on this phone.'),
      card(Icons.cloud_outlined, 'Only the weather is asked for', 'Your place, rounded to about a kilometre, goes to the weather service.'),
      card(Icons.search_rounded, 'Only when you ask', 'Find something to buy sends your words and price to the stores you pick. ChatGPT gets only a message you read first.'),
    ]);
  }
}
