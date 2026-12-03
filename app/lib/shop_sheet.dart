// Find something to buy: the round +'s small menu, and the want form that turns into its results
// (docs/shopping/DESIGN.md §1, §2), with a button for each store that only opens in the browser. Only the words, the
// prices and for whom go to the stores. It looks as the site's does (web/components/closet/shop-sheet.tsx), change the two
// together (ADR-49).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'nav.dart' show GlassItem, GlassMenu;
import 'shop.dart';
import 'shop_results.dart';
import 'stylist.dart' show Closet;

/// The round +: Add a piece (today's flow), Find something to buy, or like a photo (like_flow.dart).
Future<void> openPlus(BuildContext context, {required VoidCallback onAdd, required VoidCallback onFind, VoidCallback? onLike}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true, // as tall as its rows need, even at large text on a small phone
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      constraints: const BoxConstraints(maxWidth: 432),
      builder: (context) {
        final cs = Theme.of(context).colorScheme;
        return SafeArea(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 84), // a card over the bar, which stays in sight
            decoration: BoxDecoration(
                color: cs.surfaceContainerLowest, borderRadius: BorderRadius.circular(24), border: Border.all(color: cs.onSurface.withValues(alpha: 0.1))),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: [
                for (final (icon, words, go) in [
                  (Icons.add_rounded, 'Add a piece', onAdd),
                  (Icons.shopping_bag_outlined, 'Find something to buy', onFind),
                  if (onLike != null) (Icons.image_outlined, 'Find something like this', onLike),
                ])
                  OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      go();
                    },
                    style: bigPill(context, solid: go == onAdd),
                    child: iconText(icon, words),
                  ),
              ]),
            ),
          ),
        );
      },
    );

/// The want form; Search keeps the want ([onSaved]) and shows its results on the same page.
/// [forWhom] is the quiz's answer (women | men | both), the form's first choice. [words]: filled in, to edit.
Future<void> openFindSheet(BuildContext context,
        {required ShopEngine engine, required Closet closet, required ValueChanged<Uri> openLink, ValueChanged<Want>? onSaved, String? forWhom, String? words}) =>
    openShopPage(context, FindSheet(engine: engine, closet: closet, openLink: openLink, onSaved: onSaved, forWhom: forWhom, words: words));

class FindSheet extends StatefulWidget {
  const FindSheet({super.key, required this.engine, required this.closet, required this.openLink, this.onSaved, this.forWhom, this.words});

  final ShopEngine engine;
  final Closet closet;
  final ValueChanged<Uri> openLink;
  final ValueChanged<Want>? onSaved;

  /// women | men | both (null: both).
  final String? forWhom;

  /// What the form opens with (a photo's colour, pattern and kind); null: empty, with the keyboard up.
  final String? words;

  @override
  State<FindSheet> createState() => _FindSheetState();
}

class _FindSheetState extends State<FindSheet> {
  final _words = TextEditingController(), _from = TextEditingController(), _to = TextEditingController();
  late String? _who = widget.forWhom == 'men' || widget.forWhom == 'women' ? widget.forWhom : null;

  /// The stores this want goes to: every one switched on, until the owner leaves one out.
  late final Set<String> _stores = {
    for (final s in kReadStores)
      if (isOn(s, widget.engine.data.on)) s,
    ...kLinkStores,
  };

  /// What is typed so far: the stores below are the ones that sell it. A price range the wrong way round is turned.
  Want _so({String id = '', Set<String>? stores}) {
    int? price(TextEditingController c) => switch (int.tryParse(c.text)) { final n? when n > 0 => n, _ => null };
    final a = price(_from), b = price(_to), turned = a != null && b != null && a > b, group = sizeGroup(_words.text);
    return Want(
      id: id,
      words: _words.text.trim(),
      minPrice: turned ? b : a,
      maxPrice: turned ? a : b,
      size: widget.engine.data.sizes[group],
      forWhom: _who,
      stores: stores,
    );
  }

  /// [size] for the things of [group], now and next time (null: any).
  void _pick(String group, String? size) {
    final sizes = widget.engine.data.sizes;
    setState(() => size == null ? sizes.remove(group) : sizes[group] = size);
    widget.engine.save().catchError((Object _) {}); // then for this visit only
  }

  Want? _want;
  final _what = FocusNode();

  /// Search was tapped with nothing typed: the What box says so, until something is.
  var _empty = false;

  @override
  void initState() {
    super.initState();
    _words.text = widget.words ?? '';
  }

  @override
  void dispose() {
    _what.dispose();
    _words.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  /// [go]es on with the want as typed; with nothing typed yet the What box says so instead.
  void _with(void Function(Want w) go) {
    if (_words.text.trim().isEmpty) {
      setState(() => _empty = true);
      return _what.requestFocus();
    }
    go(_so(id: 'w${widget.engine.now().microsecondsSinceEpoch}', stores: _stores));
  }

  void _search() => _with((w) {
        FocusScope.of(context).unfocus();
        setState(() => _want = widget.engine.data.wants.where((x) => sameAsk(x, w)).firstOrNull ?? w);
      });

  @override
  Widget build(BuildContext context) {
    if (_want case final w?) {
      return ShopResults(
          key: ValueKey(w.id), engine: widget.engine, closet: widget.closet, want: w, openLink: widget.openLink, onSaved: widget.onSaved);
    }
    final cs = Theme.of(context).colorScheme, data = widget.engine.data;
    final small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant), soft = cs.onSurface.withValues(alpha: 0.06);
    const round = BorderRadius.all(Radius.circular(16)), typed = TextStyle(fontSize: 15, height: 4 / 3, letterSpacing: 0);
    // what can't be picked only opens in the browser: the stores switched off in Settings, all of them with Shopping off
    final others = [for (final s in linkStores(widget.engine, _so())) if (!data.shopping || !kLinkStores.contains(s)) s], group = sizeGroup(_words.text), size = data.sizes[group];
    /// [label] over its box, one thing to TalkBack.
    Widget named(String label, Widget box) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 6, children: [pageHead(context, label), box]);
    Widget field(String label, TextEditingController c, String hint, {bool words = false}) => MergeSemantics(
          child: named(
            label,
            TextField(
              controller: c,
              focusNode: words ? _what : null,
              autofocus: words && widget.words == null,
              style: typed,
              keyboardType: words ? null : TextInputType.number,
              textInputAction: words ? TextInputAction.search : null,
              textCapitalization: words ? TextCapitalization.sentences : TextCapitalization.none,
              inputFormatters: words ? null : [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
              onChanged: words ? (_) => setState(() => _empty = false) : null,
              onSubmitted: words ? (_) => _search() : null,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: typed.copyWith(color: cs.onSurfaceVariant),
                errorText: words && _empty ? 'Type what you want first' : null,
                isDense: true,
                contentPadding: const EdgeInsets.all(16).copyWith(top: 14, bottom: 14),
                filled: true,
                fillColor: soft,
                border: const OutlineInputBorder(borderRadius: round, borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: round, borderSide: BorderSide(color: cs.onSurface.withValues(alpha: 0.45), width: 2)),
              ),
            ),
          ),
        );
    final form = Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 16, children: [
      field('What', _words, 'e.g. white linen shirt', words: true),
      Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
        Expanded(child: field('From ₹', _from, '500')),
        Expanded(child: field('To ₹', _to, '1500')),
      ]),
      if (kSizes[group]!.isNotEmpty)
        named(
          'Size',
          LayoutBuilder(
            builder: (context, box) => GlassMenu(
              dark: Theme.of(context).brightness == Brightness.dark,
              grid: true,
              width: box.maxWidth - 12,
              items: [
                for (final s in [null, ...kSizes[group]!]) GlassItem(s ?? 'Any size', selected: s == size, onTap: () => _pick(group, s)),
              ],
              builder: (context, menu) => FilledButton(
                onPressed: () {
                  FocusManager.instance.primaryFocus?.unfocus(); // the keyboard makes room
                  menu.isOpen ? menu.close() : menu.open();
                },
                style: FilledButton.styleFrom(
                    backgroundColor: soft,
                    foregroundColor: size == null ? cs.onSurfaceVariant : cs.onSurface,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    iconColor: cs.onSurface,
                    textStyle: Theme.of(context).textTheme.bodyLarge!.merge(typed),
                    shape: const RoundedRectangleBorder(borderRadius: round)),
                child: Row(children: [
                  Expanded(child: Text(size ?? 'Any size')),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                ]),
              ),
            ),
          ),
        ),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Padding(padding: const EdgeInsets.only(right: 4), child: pageHead(context, 'For')),
        for (final (who, label) in const [('men', 'Men'), ('women', 'Women'), (null, 'Both')])
          ChoiceChip(label: Text(label), selected: _who == who, onSelected: (_) => setState(() => _who = who)),
      ]),
      named(
        'Stores',
        !data.shopping
            ? Text('Shopping is off in Settings, so no store is searched. The ones below open in your browser.', style: small)
            : Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in [...storesFor(_so(), on: data.on), for (final s in kLinkStores) if (sellsIt(s, _so())) s])
                    FilterChip(
                      label: Text(storeName(s)),
                      selected: _stores.contains(s),
                      onSelected: (on) => setState(() => on ? _stores.add(s) : _stores.remove(s)),
                    ),
                ]),
                // the ones that only open, and where a brand's clothes come from
                Text(
                    '${kLinkStores.map(storeName).join(', ')} don’t let Ambara search them: on the results you open their page, and Ambara shows what is on it when you tap. '
                    'Brands like Nike are searched at Myntra.',
                    style: small),
              ]),
      ),
      if (others.isNotEmpty)
        named(
          'Or open in your browser',
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in others) storePill(context, s, () => _with((w) => widget.openLink(storeLink(s, w)))),
          ]),
        ),
      Text('Your words and price go to these stores. Nothing about your closet does.', textAlign: TextAlign.center, style: small),
    ]);
    final ground = Theme.of(context).scaffoldBackgroundColor;
    return withChips(
      context,
      Column(children: [
        pageTop(context, 'Find something to buy'),
        Expanded(
          child: Stack(children: [
            SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), child: form),
            // the form fades out over Search
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 24,
              child: IgnorePointer(
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [ground.withValues(alpha: 0), ground]))),
              ),
            ),
          ]),
        ),
        // always in reach, however many stores there are
        Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 12 + MediaQuery.viewPaddingOf(context).bottom),
          child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(onPressed: _search, style: bigPill(context, solid: true), child: iconText(Icons.search_rounded, 'Search'))),
        ),
      ]),
    );
  }
}
