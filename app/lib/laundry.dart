// The Wardrobe's other views: what was worn (on the chair) and what is in the wash, with a button to move
// each piece on; search; and cutting the background out of photos added before.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'cutout.dart';
import 'cutout_io.dart';
import 'garment.dart';
import 'nav.dart';
import 'outfit.dart';
import 'piece_detail.dart' show kStatusLabels;
import 'studio.dart' show shortSleeves;
import 'stylist.dart';
import 'taste.dart' show pieceWords;

/// A piece and the category it hangs in.
typedef Placed = ({String category, RailGarment piece});

List<Placed> placed(Closet closet, bool Function(RailGarment g) keep) => [
      for (final c in railCategories)
        for (final g in closet[c.id] ?? const <RailGarment>[])
          if (keep(g)) (category: c.id, piece: g),
    ];

/// The chair (worn) or the wash: the pieces there, each with what comes next for it.
class LaundryView extends StatelessWidget {
  const LaundryView({super.key, required this.status, required this.pieces, required this.onStatus, required this.onOpen});

  /// worn | washing
  final String status;
  final List<Placed> pieces;
  final void Function(Placed p, String status) onStatus;
  final ValueChanged<Placed> onOpen;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, chair = status == 'worn';
    if (pieces.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
        child: Column(children: [
          Text('ALL CLEAR', style: TextStyle(fontSize: 11, letterSpacing: 3, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          Text(chair ? 'Nothing on the chair' : 'The wash is empty',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: cs.onSurface)),
          const SizedBox(height: 6),
          Text(chair ? 'Pieces you mark as worn wait here until they’re washed.' : 'Send pieces to the wash and they gather here.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          const SizedBox(height: 18),
          SizedBox(
            width: 200,
            height: 210,
            child: CustomPaint(painter: chair ? _Chair(cs.onSurface) : _Washer(Theme.of(context).brightness == Brightness.dark)),
          ),
        ]),
      );
    }
    final next = chair ? 'washing' : 'available';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(
              '${pieces.length} ${pieces.length == 1 ? 'piece' : 'pieces'} ${chair ? 'on the chair' : 'in the wash'}',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.onSurface),
            ),
          ),
          TextButton.icon(
            onPressed: () {
              for (final p in pieces) {
                onStatus(p, next);
              }
            },
            icon: Icon(chair ? Icons.local_laundry_service_outlined : Icons.check_circle_outline_rounded, size: 18),
            label: Text(chair ? 'Wash them all' : 'All clean'),
            style: TextButton.styleFrom(foregroundColor: cs.onSurface),
          ),
        ]),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, box) {
          final cols = math.max(2, (box.maxWidth / 170).floor()), w = (box.maxWidth - 10 * (cols - 1)) / cols;
          return Wrap(spacing: 10, runSpacing: 12, children: [
            for (final p in pieces)
              SizedBox(
                width: w,
                child: _PieceCard(
                  p: p,
                  onOpen: () => onOpen(p),
                  actions: [
                    if (chair) ('Wash', 'washing'),
                    (chair ? 'Wear again' : 'Clean', 'available'),
                  ],
                  onStatus: (s) => onStatus(p, s),
                ),
              ),
          ]);
        }),
      ]),
    );
  }
}

class _PieceCard extends StatelessWidget {
  const _PieceCard({required this.p, required this.onOpen, required this.actions, required this.onStatus});

  final Placed p;
  final VoidCallback onOpen;
  final List<(String, String)> actions;
  final ValueChanged<String> onStatus;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, g = p.piece;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Press(
        label: 'Open ${g.name}',
        onTap: onOpen,
        child: AspectRatio(
          aspectRatio: 0.9,
          child: DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), color: cs.onSurface.withValues(alpha: 0.05)),
            child: Padding(padding: const EdgeInsets.all(10), child: WornPhoto(g)),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(g.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: cs.onSurface)),
      const SizedBox(height: 4),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final (label, s) in actions)
          ActionChip(
            label: Text(label),
            onPressed: () => onStatus(s),
            visualDensity: VisualDensity.compact,
          ),
      ]),
    ]);
  }
}

/// A bentwood chair, drawn in the page's ink.
class _Chair extends CustomPainter {
  const _Chair(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final wood = Paint()
      ..color = const Color(0xFF8A6A47)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;
    // back hoop
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.36, h * 0.56)
        ..lineTo(w * 0.36, h * 0.2)
        ..cubicTo(w * 0.36, h * 0.02, w * 0.64, h * 0.02, w * 0.64, h * 0.2)
        ..lineTo(w * 0.64, h * 0.56),
      wood,
    );
    // seat
    canvas.drawOval(Rect.fromLTRB(w * 0.24, h * 0.52, w * 0.76, h * 0.64), Paint()..color = const Color(0xFF9C7A52));
    // legs
    for (final (x0, x1) in [(0.3, 0.24), (0.7, 0.76), (0.42, 0.4), (0.58, 0.6)]) {
      canvas.drawLine(Offset(w * x0, h * 0.62), Offset(w * x1, h * 0.98), wood);
    }
    canvas.drawOval(Rect.fromLTRB(w * 0.3, h * 0.78, w * 0.7, h * 0.84), wood..strokeWidth = w * 0.02);
  }

  @override
  bool shouldRepaint(_Chair old) => old.ink != ink;
}

/// The round door of a washing machine.
class _Washer extends CustomPainter {
  const _Washer(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, r = math.min(w, h);
    final body = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2, h / 2), width: r * 0.98, height: r * 0.98), Radius.circular(r * 0.16));
    canvas.drawRRect(
        body,
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark ? const [Color(0xFF8E9493), Color(0xFF5E6463)] : const [Color(0xFFE4E7E6), Color(0xFFB9BEBD)])
              .createShader(body.outerRect));
    final c = Offset(w / 2, h / 2);
    canvas.drawCircle(c, r * 0.38, Paint()..color = dark ? const Color(0xFFB7BDBC) : const Color(0xFFF2F4F3));
    canvas.drawCircle(c, r * 0.3,
        Paint()..shader = RadialGradient(colors: const [Color(0xFF3E4747), Color(0xFF1E2424)]).createShader(Rect.fromCircle(center: c, radius: r * 0.3)));
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * 0.24),
        -2.6,
        1.1,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.03
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.35));
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w / 2 + r * 0.36, h / 2), width: r * 0.06, height: r * 0.2), Radius.circular(r * 0.03)),
        Paint()..color = dark ? const Color(0xFFCDD2D1) : const Color(0xFFDDE1E0));
  }

  @override
  bool shouldRepaint(_Washer old) => old.dark != dark;
}

// ---- search --------------------------------------------------------------------------------------

/// Finds pieces by their words (name, type, colour, pattern, fit, occasions), and narrows by where they are.
Future<void> openSearch(BuildContext context, {required Closet closet, required ValueChanged<Placed> onOpen}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BackSheet(child: _Search(closet: closet, onOpen: onOpen)),
    );

/// The pieces whose words hold every word of [query], and are [status] (null: any).
List<Placed> searchCloset(Closet closet, String query, {String? status}) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  return placed(closet, (g) {
    if (status != null && (g.status ?? 'available') != status) return false;
    final text = pieceWords(g);
    return words.every(text.contains);
  });
}

class _Search extends StatefulWidget {
  const _Search({required this.closet, required this.onOpen});
  final Closet closet;
  final ValueChanged<Placed> onOpen;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _q = TextEditingController();
  String? _status;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final found = searchCloset(widget.closet, _q.text, status: _status);
    final Widget list = found.isEmpty
        ? Center(child: Text('Nothing matches.', style: TextStyle(color: cs.onSurfaceVariant)))
        : ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
            itemCount: found.length,
            itemBuilder: (context, i) {
              final p = found[i], g = p.piece;
              final label = railCategories.firstWhere((c) => c.id == p.category).label;
              return ListTile(
                leading: SizedBox(width: 44, height: 52, child: WornPhoto(g, cacheWidth: (44 * MediaQuery.devicePixelRatioOf(context)).round())),
                title: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text([label, if (g.colour != null) g.colour!, if (!g.available) kStatusLabels[g.status]!].join(' · ')),
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onOpen(p);
                },
              );
            },
          );
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.86,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _q,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search: “navy”, “office”, “jeans”',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: cs.onSurface.withValues(alpha: 0.06),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final s in [null, ...kStatuses])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                    label: Text(s == null ? 'Anywhere' : kStatusLabels[s]!), selected: _status == s, onSelected: (_) => setState(() => _status = s)),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text('${found.length} ${found.length == 1 ? 'piece' : 'pieces'}', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ),
        Expanded(
          // the sheet keeps its height while the keyboard slides up: only the list above the keyboard
          // shrinks, and only this padding follows the keyboard frame by frame (the rows aren't built again)
          child: Builder(
            builder: (context) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom), child: list),
          ),
        ),
      ]),
    );
  }
}

// ---- cutting out photos added before -------------------------------------------------------------

/// The owner's pieces that are still plain photos.
List<Placed> uncut(Closet closet) => placed(closet, (g) => isOwnPhoto(g.image) && !g.cutout);

/// Cuts the background out of the chosen photos, one by one; gives the pieces as they are now (by id).
Future<Map<String, RailGarment>?> openCleanup(BuildContext context, {required Closet closet}) => showModalBottomSheet<Map<String, RailGarment>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => _Cleanup(pieces: uncut(closet)),
    );

class _Cleanup extends StatefulWidget {
  const _Cleanup({required this.pieces});
  final List<Placed> pieces;

  @override
  State<_Cleanup> createState() => _CleanupState();
}

class _CleanupState extends State<_Cleanup> {
  late final Set<String> _on = {for (final p in widget.pieces) p.piece.id};
  int? _done; // how many so far, while it runs
  bool _stop = false;

  Future<void> _run() async {
    final out = <String, RailGarment>{};
    setState(() => _done = 0);
    for (final p in widget.pieces) {
      if (_stop || !mounted) break;
      if (!_on.contains(p.piece.id)) continue;
      final g = p.piece;
      try {
        final small = await decodePhoto(g.image, side: kMaskSide);
        final pix = await pixelsOf(small);
        small.dispose();
        final look = await firstLook(pix, aim: aimFor(p.category));
        if (look.found) {
          final full = await decodePhoto(g.image, side: 1400);
          // an untyped top with short sleeves is a T-shirt; with long ones it could be anything, so its photo hangs
          final top = p.category == kTop, type = g.type ?? (top && shortSleeves(look.mask, pix.w, pix.h, look.classes) ? 'T-shirt' : null);
          // (not when the clothes model didn't run: nobody looks, and the colours alone can take a face for the piece)
          final made = (top || p.category == kBottom) && (look.classes != null || alreadyCut(pix) != null)
              ? await studioPngs(type, g.name, (full: full, m: look.mask, w: pix.w, h: pix.h, cls: look.classes), fit: g.fit, exposure: look.exposure)
              : null;
          final pngs = made ?? [await cutoutPng(full, look.mask, pix.w, pix.h, exposure: look.exposure)];
          full.dispose();
          final [image, ...sides] = [for (final png in pngs) await keepCutout(png)];
          out[g.id] = g.copyWith(
            image: image,
            backImage: sides.firstOrNull,
            sideImage: sides.lastOrNull,
            cutout: true,
            original: g.image,
            type: type ?? kTypes[p.category]?.first,
            colour: g.colour ?? look.colour,
            pattern: g.pattern ?? look.pattern,
          );
        }
      } catch (_) {} // a photo that won't read stays as it is
      if (mounted) setState(() => _done = _done! + 1);
    }
    if (mounted) Navigator.of(context).pop(out);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, running = _done != null, n = _on.length;
    return PopScope(
        canPop: !running, // Back can't drop the photos already cut out
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Cut out your photos', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: cs.onSurface)),
              const SizedBox(height: 4),
              Text('The background comes away on your phone; the photo you took is kept, so Edit can cut it again.',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
              const SizedBox(height: 12),
              if (widget.pieces.isEmpty)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text('Every photo is cut out already.', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)))
              else
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
                  child: ListView(shrinkWrap: true, children: [
                    for (final p in widget.pieces)
                      CheckboxListTile(
                        value: _on.contains(p.piece.id),
                        onChanged: running ? null : (v) => setState(() => v! ? _on.add(p.piece.id) : _on.remove(p.piece.id)),
                        secondary: SizedBox(width: 40, height: 48, child: WornPhoto(p.piece, cacheWidth: (40 * MediaQuery.devicePixelRatioOf(context)).round())),
                        title: Text(p.piece.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        contentPadding: EdgeInsets.zero,
                      ),
                  ]),
                ),
              const SizedBox(height: 12),
              if (running) ...[
                LinearProgressIndicator(value: n == 0 ? null : _done! / n, color: cs.onSurface),
                const SizedBox(height: 8),
                Text('Cutting out ${_done! < n ? _done! + 1 : n} of $n…', textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
                TextButton(onPressed: () => setState(() => _stop = true), child: const Text('Stop')),
              ] else ...[
                FilledButton(
                  onPressed: n == 0 ? null : _run,
                  style: FilledButton.styleFrom(
                      backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
                  child: Text(n == 1 ? 'Cut out 1 photo' : 'Cut out $n photos'),
                ),
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Not now')),
              ],
            ]),
          ),
        ));
  }
}
