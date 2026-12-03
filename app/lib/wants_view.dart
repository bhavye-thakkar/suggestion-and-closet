// Wants: the Wardrobe pill's fourth view, and under the rail on All: the things the owner is looking for
// (docs/shopping/DESIGN.md §5).
// Tap one to search it again; nothing but the words, price, size and stores is kept, never a price. It looks as the site's
// does (web/components/closet/wants-view.tsx).
import 'package:flutter/material.dart';

import 'shop.dart';
import 'shop_results.dart';
import 'stylist.dart' show Closet;

/// "checked 2 h ago", from [at] to [now].
String checkedAgo(DateTime? at, DateTime now) {
  if (at == null) return 'Not searched yet';
  final d = now.difference(at);
  if (d.inMinutes < 1) return 'checked just now';
  if (d.inHours < 1) return 'checked ${d.inMinutes} min ago';
  if (d.inHours < 24) return 'checked ${d.inHours} h ago';
  return d.inDays < 2 ? 'checked yesterday' : 'checked ${d.inDays} days ago';
}

/// Sits in a scrolling page (no scroller of its own), like the Wardrobe's Worn and Washing.
class WantsView extends StatefulWidget {
  const WantsView(
      {super.key,
      required this.engine,
      required this.closet,
      required this.openLink,
      required this.onFind,
      this.onChanged,
      this.short = false});

  final ShopEngine engine;
  final Closet closet;
  final ValueChanged<Uri> openLink;

  /// "Find something to buy": the want form.
  final VoidCallback onFind;

  /// A want was deleted or searched again.
  final VoidCallback? onChanged;

  /// Under the rail: with no wants, only the "Find something to buy" button.
  final bool short;

  @override
  State<WantsView> createState() => _WantsViewState();
}

class _WantsViewState extends State<WantsView> {
  /// The one just deleted, for Undo.
  Want? _gone;

  void _changed() {
    if (mounted) setState(() {});
    widget.onChanged?.call();
  }

  Future<void> _open(Want w) async {
    await openShopResults(context, engine: widget.engine, closet: widget.closet, want: w, openLink: widget.openLink);
    _changed();
  }

  void _delete(Want w) {
    widget.engine.drop(w.id).catchError((Object _) {});
    _gone = w;
    _changed();
  }

  void _undo() {
    widget.engine.keep(_gone!).catchError((Object _) {});
    _gone = null;
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, wants = widget.engine.data.wants, now = widget.engine.now();
    final small = TextStyle(fontSize: 13, height: 1.35, color: cs.onSurfaceVariant);
    final find = Padding(
        padding: const EdgeInsets.only(top: 12),
        child: OutlinedButton(onPressed: widget.onFind, style: bigPill(context), child: iconText(Icons.add_rounded, 'Find something to buy')));
    final undo = [
      if (_gone case final gone?)
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Semantics(liveRegion: true, child: Text('Deleted “${gone.words}”.', style: small)),
          TextButton(
              onPressed: _undo,
              style: TextButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(48, 48)),
              child: const Text('Undo')),
        ]),
    ];
    if (wants.isEmpty && widget.short) return Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Column(children: [...undo, find]));
    if (wants.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
        child: Column(children: [
          pageHead(context, 'Wants'),
          const SizedBox(height: 8),
          Text('Nothing on your list',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 26, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: cs.onSurface)),
          const SizedBox(height: 6),
          Text('Tap + to find something to buy. What you look for is kept here, with what was found.', textAlign: TextAlign.center, style: small),
          find,
          ...undo,
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${wants.length} ${wants.length == 1 ? 'want' : 'wants'}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: cs.onSurface)),
        const SizedBox(height: 4),
        for (final w in wants)
          DecoratedBox(
            decoration: BoxDecoration(border: w == wants.last ? null : Border(bottom: BorderSide(color: cs.onSurface.withValues(alpha: 0.1)))),
            child: ListTile(
              contentPadding: const EdgeInsets.only(left: 8),
              minTileHeight: 64,
              title: Text([wantLine(w), if (w.size case final size?) size].join(' · '),
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: cs.onSurface)),
              subtitle: Text(
                  [if (w.lastChecked != null) '${w.count} last time', if (w.fresh.isNotEmpty) '${w.fresh.length} new', checkedAgo(w.lastChecked, now)].join(' · '),
                  style: small),
              onTap: () => _open(w),
              trailing: IconButton(
                  tooltip: 'Delete ${w.words}', icon: Icon(Icons.delete_outline_rounded, size: 20, color: cs.onSurfaceVariant), onPressed: () => _delete(w)),
            ),
          ),
        ...undo,
        Center(child: find), // as wide as its words
      ]),
    );
  }
}
