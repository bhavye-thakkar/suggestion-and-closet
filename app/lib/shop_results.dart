// A want's results: one list from every store Ambara may read, growing as each store answers, each find with
// how it sits with the closet; one line for each store that didn't answer, and the stores to look on yourself
// (docs/shopping/DESIGN.md §3). What was found is kept with the want (shop.dart: Finds): it shows at once the next time,
// and a store is asked again only when its answer is 10 minutes old (ADR-43). Pictures load from the store's own link and
// are never copied. At the Shopify shops a find has its sizes, Add to cart and Order now: the shop's own cart and checkout,
// opened in the browser, where the owner pays or picks Cash on Delivery. Ambara orders nothing. A want with a size shows
// only what comes in it. Back from a find's shop it is asked once whether it was bought; a yes makes the piece and hangs it
// (ADR-51). Amazon, Ajio, Nykaa Fashion and Tata CLiQ open inside Ambara, where "Show these in Ambara" brings that page's
// finds here (ADR-57). It looks as the site's page does (web/components/closet/shop-results.tsx), change the two together.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;

import 'account.dart' show itemsFrom, kStoreAccounts;
import 'account_flow.dart' show mayOpen, openStore, storeBoxes;
import 'chatgpt_sheet.dart' show openGptPick;
import 'garment.dart';
import 'nav.dart' show GlassItem, GlassMenu;
import 'outfit.dart' show WornPhoto;
import 'shop.dart';
import 'stylist.dart' show Closet;

/// "White linen shirt · ₹500–₹1,500"
String wantLine(Want w) => [w.words, if (priceLine(w) case final p when p.isNotEmpty) p].join(' · ');

/// A store's display name.
String storeName(String store) => kStoreNames[store] ?? store;

/// The stores not searched for [w] (switched off, left out, or Shopping off), then the tier C ones.
List<String> linkStores(ShopEngine engine, Want w) =>
    engine.data.shopping ? alsoLookOn(w, on: engine.data.on) : [for (final s in [...kReadStores, ...kLinkStores]) if (sellsIt(s, w)) s];

/// [w]'s results in a sheet, searched again (Wants → tap one).
Future<void> openShopResults(BuildContext context,
        {required ShopEngine engine,
        required Closet closet,
        required Want want,
        required ValueChanged<Uri> openLink,
        ValueChanged<Want>? onSaved}) =>
    openShopPage(context, ShopResults(engine: engine, closet: closet, want: want, openLink: openLink, onSaved: onSaved));

/// Finding something and a want's results are whole pages, as on the site (full-dialog.tsx).
Future<void> openShopPage(BuildContext context, Widget page) => Navigator.of(context).push<void>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => Scaffold(
        body: SafeArea(bottom: false, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: page))))));

/// Their top, which stays while the rest scrolls: the arrow back, then the title ([middle]: in the middle of the page).
Widget pageTop(BuildContext context, String title, {bool middle = false}) => Padding(
      padding: EdgeInsets.fromLTRB(6, 8, middle ? 6 : 20, 4),
      child: Row(children: [
        BackButton(color: Theme.of(context).colorScheme.onSurface),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title,
                textAlign: middle ? TextAlign.center : TextAlign.start,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35),
                style: TextStyle(fontSize: middle ? 24 : 22, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -0.5, color: Theme.of(context).colorScheme.onSurface)),
          ),
        ),
        if (middle) const SizedBox(width: 48),
      ]),
    );

/// The site's small capitals: over a box, over a row of pills.
Widget pageHead(BuildContext context, String text) => Text(text.toUpperCase(),
    semanticsLabel: text,
    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 2.4, color: Theme.of(context).colorScheme.onSurfaceVariant));

/// [child] with the site's chips: an outline, filled once it is on. (The canvas shows through a chip that is off.)
Widget withChips(BuildContext context, Widget child) =>
    Theme(data: Theme.of(context).copyWith(chipTheme: _chips(context), canvasColor: Colors.transparent), child: child);

TextStyle _pillText(BuildContext context) => Theme.of(context).textTheme.labelLarge!.copyWith(fontSize: 13.5, fontWeight: FontWeight.w500, letterSpacing: 0);

/// The site's pill (full-dialog.tsx: chip) as a button; [solid]: filled, the one to press first.
ButtonStyle _pill(BuildContext context, {bool solid = false}) {
  final cs = Theme.of(context).colorScheme;
  return OutlinedButton.styleFrom(
      foregroundColor: solid ? cs.surface : cs.onSurface,
      iconColor: solid ? cs.surface : cs.onSurface, // (else the theme's, which a filled pill hides)
      backgroundColor: solid ? cs.onSurface : null,
      side: BorderSide(color: cs.onSurface.withValues(alpha: solid ? 1 : 0.2)),
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: _pillText(context),
      shape: const StadiumBorder());
}

/// The site's big pills (full-dialog.tsx: SOLID and OUTLINE).
ButtonStyle bigPill(BuildContext context, {bool solid = false}) => _pill(context, solid: solid).copyWith(
    minimumSize: WidgetStatePropertyAll(Size(48, solid ? 52 : 48)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20)),
    textStyle: WidgetStatePropertyAll(_pillText(context).copyWith(fontSize: 15, fontWeight: FontWeight.w600)));

/// [icon] and [text] in the middle of a [bigPill].
Widget iconText(IconData icon, String text) => Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 20),
      const SizedBox(width: 8),
      Flexible(child: Text(text, textAlign: TextAlign.center)),
    ]);

/// The same for the chips: an outline, filled once it is on.
ChipThemeData _chips(BuildContext context) {
  final cs = Theme.of(context).colorScheme;
  T pick<T>(Set<WidgetState> states, T on, T off) => states.contains(WidgetState.selected) ? on : off;
  final text = _pillText(context).copyWith(color: WidgetStateColor.resolveWith((s) => pick(s, cs.surface, cs.onSurface)));
  return ChipTheme.of(context).copyWith(
      shape: const StadiumBorder(),
      // a chip draws its border twice: 0.2, as a pill's
      side: WidgetStateBorderSide.resolveWith((s) => BorderSide(color: pick(s, cs.onSurface, cs.onSurface.withValues(alpha: 0.106)))),
      color: WidgetStateProperty.resolveWith((s) => pick(s, cs.onSurface, Colors.transparent)),
      showCheckmark: false,
      labelStyle: text,
      secondaryLabelStyle: text,
      // 48 high, as a pill, its text at any size
      padding: EdgeInsets.symmetric(horizontal: 4, vertical: math.max(4, (48 - MediaQuery.textScalerOf(context).scale(20)) / 2)));
}

/// The button of a [GlassMenu] among the chips: its choice, and the arrow that says there are more.
Widget menuButton(BuildContext context, MenuController menu, String label, String value) => OutlinedButton(
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
      style: _pill(context),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(value, semanticsLabel: '$label: $value', maxLines: 1, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 4),
        const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
      ]),
    );

/// A store that opens in the browser, or [inside] Ambara.
Widget storePill(BuildContext context, String store, VoidCallback open, {bool inside = false}) =>
    OutlinedButton(onPressed: open, style: _pill(context), child: inside ? Text(storeName(store), textAlign: TextAlign.center) : _out(storeName(store)));

/// [text] and the arrow that says it leaves the app.
Widget _out(String text) => Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: Text(text, textAlign: TextAlign.center)),
      const SizedBox(width: 6),
      IconTheme.merge(data: const IconThemeData(opacity: 0.65), child: const Icon(Icons.north_east_rounded, size: 16)),
    ]);

/// Searches [want] when it is shown and keeps it in Wants ([onSaved]); needs a bounded height.
class ShopResults extends StatefulWidget {
  const ShopResults({super.key, required this.engine, required this.closet, required this.want, required this.openLink, this.onSaved});

  final ShopEngine engine;
  final Closet closet;
  final Want want;

  /// Opens a store's page in the phone's browser (Ambara never reads it).
  final ValueChanged<Uri> openLink;

  /// The want was kept in Wants.
  final ValueChanged<Want>? onSaved;

  @override
  State<ShopResults> createState() => _ShopResultsState();
}

class _ShopResultsState extends State<ShopResults> with WidgetsBindingObserver {
  late final ShopEngine _shop = widget.engine;
  late Want _w = widget.want; // with its count and time once the stores answered
  late final List<String> _asked = _shop.data.shopping ? storesFor(_w, on: _shop.data.on) : const [];
  final _answers = <String, StoreAnswer>{};

  /// Tier B stores searched for the first time: their terms are told here, once.
  late final List<String> _told = _shop.data.firstTime(_asked);

  /// What each store had the last time, shown until it answers.
  final _old = <String, List<Product>>{};
  StreamSubscription<StoreAnswer>? _sub;

  /// In Wants, as the phone's disk says; null: on its way there.
  bool? _saved;

  // the menus and chips over the finds
  Sort _sort = Sort.match;
  String? _store, _type, _colour;
  bool _cod = false, _sale = false;

  /// Every find so far, the ones in the want's size, and the ones shown, in their order: worked out when an answer or a
  /// choice comes, not per frame.
  List<Product> _every = const [], _all = const [], _shown = const [];
  final _types = <String, int>{}, _colours = <String, int>{};

  /// Each find's closet line, worked out once: a piece already owned like it, and the pieces it goes with.
  final _match = Expando<(RailGarment?, List<RailGarment>)>();
  (RailGarment?, List<RailGarment>) _matchOf(Product p) => _match[p] ??= (alreadyOwn(p, widget.closet), goesWith(p, widget.closet));

  /// The size picked for a find's cart links, by its key; and the find whose links were tapped without one.
  final _size = <String, String>{};
  String? _ask;

  /// A shirt sized by chest says which of the owner's it is: "40 (M)".
  String _said(String s) => _w.size == null || fitsSize(s, _w.size!) ? s : '$s (${_w.size})';

  /// The size for [p]'s cart links: picked, the want's, the only one, or '' for a thing without sizes; null: none yet.
  String? _sizeOf(Product p) {
    final sizes = mySizes(p, _w);
    return _size[p.key] ?? (p.sizes.isEmpty ? '' : (_w.size != null || sizes.length == 1 ? sizes.firstOrNull : null));
  }

  /// Finds whose "goes with" pieces are listed.
  final _opened = <Product>{};

  /// The kept finds are read; before that nothing is asked.
  var _read = false;
  bool get _done => _read && _asked.every(_answers.containsKey);

  /// Found by a re-check since its results were last looked at.
  bool _new(Product p) => widget.want.fresh.contains(p.key);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _told; // before the save
    _keep(_w);
    _search();
    _back();
    if (_shop.data.shopping) {
      storeBoxes().then((b) {
        if (b != null && mounted) setState(() => _inside = true);
      });
    }
  }

  /// This phone has a store browser, and Shopping is on: the tier C stores open in it.
  bool _inside = false;

  /// Opens [store]'s own search page for the want; a tier C one inside Ambara, and what the owner brings back from there is
  /// its answer, kept as the others' are.
  Future<void> _visit(String store) async {
    final link = storeLink(store, _w), a = kLinkStores.contains(store) && _inside ? kStoreAccounts.where((a) => a.store == store).firstOrNull : null;
    if (a == null) return widget.openLink(link);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final boxes = await storeBoxes() ?? const {};
      if (!mounted || !await mayOpen(context, a, boxes, browse: true)) return;
      final page = await openStore(a, '$link', browse: true);
      if (page == null || !mounted) return;
      final all = [for (final i in itemsFrom(a, page.$1)) i.product], fit = fitting(all, _w);
      messenger.showSnackBar(SnackBar(
          content: Text(fit.isEmpty
              ? 'None of the ${all.length} on that page is what you asked for.'
              : '${fit.length}${fit.length == all.length ? '' : ' of the ${all.length}'} from ${a.name} added below')));
      if (fit.isEmpty) return;
      // a second page of results joins the first
      final had = _answers[store]?.products ?? const <Product>[], answer = StoreAnswer(store, ShopOutcome.found, once([...fit, ...had]));
      _answers[store] = answer;
      _collect();
      await _shop.keepFinds(_w.id, [answer]);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('${a.name} didn’t open here: ${e is PlatformException ? e.message : e}')));
    }
  }

  // Ambara can't see a purchase (the shop's pages are the browser's), so it asks, once, on coming back from one.
  Went? _went;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(_back);
  }

  void _back() {
    final w = _shop.data.went;
    _went = w?.want == _w.id && _shop.bought != null ? w : null;
  }

  /// Opens [link], a page of [p]'s shop.
  void _go(Product? p, Uri link) {
    // (the closet has no place for innerwear)
    if (p != null && kindOf(_w.words) != 'innerwear') _keepWent((want: _w.id, find: p, size: switch (_sizeOf(p)) { '' => null, final s => s }, at: _shop.now()));
    widget.openLink(link);
  }

  void _keepWent(Went? w) {
    _shop.data.went = w;
    _shop.save().catchError((Object _) {}); // then it isn't asked after a restart
  }

  void _answer(Went w, bool yes) {
    _keepWent(null);
    setState(() => _went = null);
    if (yes) _shop.bought!(w.find, w.size);
  }

  /// What is found here can be hung: the closet has a place for it (not for innerwear), and someone to make it.
  bool get _hangs => _shop.bought != null && kindOf(_w.words) != 'innerwear';

  /// "Add in the wardrobe" on ChatGPT's picks, and "Already owned" on a card: hung as a bought find is ([owned]: here
  /// already, and nobody knows what was paid), and not asked about again.
  void _hang(Product p, {bool owned = false}) {
    if (_went case final w? when w.find.key == p.key) {
      _keepWent(null);
      setState(() => _went = null);
    }
    _shop.bought!(p, switch (_sizeOf(p)) { '' => null, final s => s }, owned: owned);
  }

  /// The question, at the foot of the page while the rest scrolls.
  Widget _asks(BuildContext context, Went w) {
    final cs = Theme.of(context).colorScheme, p = w.find;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.viewPaddingOf(context).bottom),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.onSurface.withValues(alpha: 0.1)))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
        Row(spacing: 12, children: [
          if (p.image case final image?)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(image,
                  width: 36,
                  height: 48,
                  fit: BoxFit.cover,
                  cacheWidth: (96 * MediaQuery.devicePixelRatioOf(context)).round(), // the card's, so it is there already
                  excludeFromSemantics: true,
                  errorBuilder: (_, __, ___) => const SizedBox(width: 36, height: 48)),
            ),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Did you buy it?', style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: cs.onSurface)),
                Text([p.name, if (w.size case final s?) s].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, height: 1.35, color: cs.onSurfaceVariant)),
              ]),
            ),
          ),
        ]),
        Row(spacing: 8, children: [
          for (final (label, yes) in const [('Not yet', false), ('Yes, hang it', true)])
            Expanded(
                child: OutlinedButton(
                    onPressed: () => _answer(w, yes), style: _pill(context, solid: yes), child: Text(label, textAlign: TextAlign.center))),
        ]),
      ]),
    );
  }

  Future<void> _search() async {
    final kept = await _shop.finds(_w.id), now = _shop.now();
    if (!mounted) return;
    for (final MapEntry(key: s, value: f) in kept.entries) {
      if (isFresh(f.at, now) && (_asked.contains(s) || kLinkStores.contains(s))) {
        _answers[s] = StoreAnswer(s, ShopOutcome.found, f.products);
      } else {
        _old[s] = [for (final p in f.products) p.aged(f.at)];
      }
    }
    _read = true;
    _collect();
    _sub = _shop.search(_w, skip: _answers.keys.toSet()).listen((a) {
      _answers[a.store] = a;
      if (a.outcome == ShopOutcome.found) {
        _came = true;
        _shop.keepFinds(_w.id, [a]); // at once: the owner may leave before the last store answers
      }
      _collect();
    }, onDone: _checked);
  }

  /// A store answered since it was last said so in Wants.
  bool _came = false;
  void _checked() {
    // offline, switched off, or every store kept away: nothing was checked
    if (!_came) return;
    _came = false;
    _w = _w.checked(_all.length, _shop.now(), [for (final p in _all) p.key]);
    if (_saved ?? true) _keep(_w);
  }

  /// Every find there is now, the stores in the order asked: each one's answer, or what it had the last time.
  void _collect() {
    _every = once([
      for (final s in [..._asked, ...kLinkStores]) ...(_answers[s]?.outcome == ShopOutcome.found ? _answers[s]!.products : _old[s] ?? const <Product>[])
    ]);
    _all = [for (final p in _every) if (inSize(p, _w)) p];
    _types.clear();
    _colours.clear();
    for (final p in _all) {
      final look = readLook(p);
      if (look.type case final t?) _types[t] = (_types[t] ?? 0) + 1;
      if (look.colour case final c?) _colours[c] = (_colours[c] ?? 0) + 1;
    }
    _sift(() {});
  }

  /// [choose]s, then puts the finds in order again.
  void _sift(VoidCallback choose) => setState(() {
        choose();
        _shown = sift(_all, widget.want,
            sort: _sort, store: _store, type: _type, colour: _colour, sale: _sale, cod: _cod, goes: (p) => _matchOf(p).$2.length);
      });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _checked(); // left halfway
    super.dispose();
  }

  /// Keeps [w] in Wants; "Saved" is said once it is on the disk, never before. A disk that won't take it never stops the
  /// search.
  void _keep(Want w) {
    final saved = widget.onSaved;
    void say(bool kept) {
      if (mounted) setState(() => _saved = kept && _shop.data.wants.any((x) => x.id == w.id)); // or removed meanwhile
    }

    _shop.keep(w).then((_) => say(true), onError: (Object _) => say(false)).whenComplete(() => saved?.call(w));
  }

  void _toggleSaved() {
    final keep = _saved == false;
    setState(() => _saved = keep ? null : false);
    if (keep) {
      _keep(_w);
    } else {
      _shop.drop(_w.id).catchError((Object _) {});
    }
  }

  /// The menu of what the finds are ([n]: how many of each, the most first); [all]: the choice that takes it off.
  Widget? _pick(String label, String all, Map<String, int> n, String? now, ValueChanged<String?> choose, [String Function(String)? name]) => n.length < 2
      ? null
      : _menu(label, now == null ? all : (name?.call(now) ?? now), [
          GlassItem(all, selected: now == null, onTap: () => _sift(() => choose(null))),
          for (final e in n.entries.toList()..sort((a, b) => b.value - a.value))
            GlassItem(name?.call(e.key) ?? e.key, note: '${e.value}', selected: e.key == now, onTap: () => _sift(() => choose(e.key))),
        ]);

  /// One of the menus over the finds, on the app's own glass.
  Widget _menu(String label, String value, List<GlassItem> items) => GlassMenu(
        dark: Theme.of(context).brightness == Brightness.dark,
        items: items,
        builder: (context, menu) => menuButton(context, menu, label, value),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, shown = _shown;
    final filtered = _cod || _sale || _store != null || _type != null || _colour != null;
    final stores = <String, int>{};
    for (final p in _all) {
      stores[p.store] = (stores[p.store] ?? 0) + 1;
    }
    // the orders that no find here could be put in are left out: a rating is Myntra's, a date the Shopify shops'
    bool can(Sort s) => switch (s) {
          Sort.rated => _all.any((p) => p.rating != null),
          Sort.newest => _all.any((p) => p.listed != null),
          Sort.off => _all.any((p) => p.mrp != null),
          _ => true,
        };
    final small = TextStyle(fontSize: 13, height: 1.35, color: cs.onSurfaceVariant);
    final plain = TextButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 8));
    // the rest of the header scrolls with the finds: at large text on a small phone it would leave them no room
    final header = Column(children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(switch (_saved) { null => 'Saving to Wants…', true => 'Saved to Wants ·', false => 'Not in Wants ·' }, style: small),
          if (_saved case final saved?) TextButton(onPressed: _toggleSaved, style: plain, child: Text(saved ? 'Remove' : 'Save')),
        ]),
      ),
      // a thin line while stores answer; its room stays, so nothing moves when it goes
      SizedBox(
        height: 4,
        child: _done
            ? null
            : LinearProgressIndicator(
                value: _asked.isEmpty ? 0 : _asked.where(_answers.containsKey).length / _asked.length,
                borderRadius: BorderRadius.circular(2),
                color: cs.onSurface,
                backgroundColor: cs.onSurface.withValues(alpha: 0.08)),
      ),
      const SizedBox(height: 8),
      Text('${shown.length}${filtered ? ' of ${_all.length}' : ''} found${_w.size == null ? '' : ' in size ${_w.size}'}', textAlign: TextAlign.center, style: small),
      const SizedBox(height: 8),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        _menu('Sort', _sort.label, [
          for (final s in Sort.values)
            if (can(s)) GlassItem(s.label, selected: s == _sort, onTap: () => _sift(() => _sort = s)),
        ]),
        ...[
          _pick('Store', 'All stores', stores, _store, (v) => _store = v, storeName),
          _pick('Type', 'Any type', _types, _type, (v) => _type = v),
          _pick('Colour', 'Any colour', _colours, _colour, (v) => _colour = v),
        ].nonNulls,
        if (_all.any((p) => kCod.containsKey(p.store)))
          FilterChip(label: const Text('Cash on Delivery'), selected: _cod, onSelected: (v) => _sift(() => _cod = v)),
        if (_all.any((p) => p.mrp != null)) FilterChip(label: const Text('On sale'), selected: _sale, onSelected: (v) => _sift(() => _sale = v)),
      ]),
      if (_own.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(_inside ? 'Open one, then tap Show these in Ambara:' : 'On their own page, with your words:', textAlign: TextAlign.center, style: small),
        const SizedBox(height: 8),
        _links(_own),
      ],
      if (_told.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              'First search at ${_told.map(storeName).join(', ')}: their terms don’t allow apps to read them automatically. Ambara does it only when you '
              'search, re-check your wants or add a piece from a link, at your own risk. Each has a switch in Settings, Shopping.',
              textAlign: TextAlign.center,
              style: small),
        ),
      if (_all.any((p) => p.buy.isNotEmpty))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Add to cart and Order now open the shop’s own page. There you pick Cash on Delivery and place the order yourself.',
              textAlign: TextAlign.center, style: small),
        ),
      if (shown.any((p) => p.price > 0))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton(
            onPressed: () => openGptPick(context, want: _w, finds: shown, closet: widget.closet, day: _shop.weather?.call(),
                openLink: (u) => _go(shown.where((p) => p.url == '$u').firstOrNull, u),
                onAdd: _hangs ? _hang : null),
            style: _pill(context),
            child: const Text('Ask ChatGPT which one to buy', textAlign: TextAlign.center),
          ),
        ),
      const SizedBox(height: 4),
    ]);
    return withChips(
      context,
      Column(children: [
        pageTop(context, wantLine(_w), middle: true),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.viewPaddingOf(context).bottom),
            itemCount: shown.length + 2,
            itemBuilder: (context, i) => i == 0 ? header : (i <= shown.length ? _card(context, shown[i - 1], i > 1) : _footer(context, shown.isEmpty, filtered)),
          ),
        ),
        if (_went case final w?) _asks(context, w),
      ]),
    );
  }

  /// The picked stores that open only on their own page.
  late final List<String> _own = [for (final s in kLinkStores) if (_w.stores.contains(s) && sellsIt(s, _w)) s];

  Widget _links(List<String> stores) => Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [for (final s in stores) storePill(context, s, () => _visit(s), inside: _inside && kLinkStores.contains(s))]);

  /// [line]: the thin one over it, between two cards. Picture and words side by side; under them, across the card, the cart
  /// links where the shop has them, View on store, what Cash on Delivery costs under its button, and Already owned.
  Widget _card(BuildContext context, Product p, bool line) {
    final cs = Theme.of(context).colorScheme;
    final small = TextStyle(fontSize: 13, height: 1.35, color: cs.onSurfaceVariant);
    final (own, goes) = _matchOf(p);
    final none = Icon(Icons.checkroom_outlined, color: cs.onSurfaceVariant);
    final sizes = mySizes(p, _w), size = _sizeOf(p), cod = kCod[p.store], ask = _ask == p.key;
    final offered = sizes.isEmpty
        ? (_w.size != null && noSizes(p) ? 'Pick size ${_w.size} at ${storeName(p.store)}' : null)
        : p.sizesInStock
            ? '${sizes.map(_said).join(' ')} in stock'
            : (sizes.length == 1 ? 'Size ${_said(sizes.first)} offered' : 'Sizes ${_said(sizes.first)}–${_said(sizes.last)} offered');
    Widget button(String label, VoidCallback go, {bool solid = false}) =>
        OutlinedButton(onPressed: go, style: _pill(context, solid: solid), child: Text(label, textAlign: TextAlign.center));
    Widget cart(String label, {required bool now}) => button(label, solid: !now, () {
          final link = size == null ? null : cartLink(p, size, now: now);
          link == null ? setState(() => _ask = p.key) : _go(p, link);
        });
    final view = button('View on store', () => _go(p, Uri.parse(p.url)));
    final note = p.buy.isEmpty || (cod == null && !ask)
        ? null
        : Semantics(
            liveRegion: ask,
            child: Text(ask ? 'Pick a size first.' : ['Cash on Delivery', if (cod!.isNotEmpty) cod].join(': '),
                textAlign: TextAlign.center, style: ask ? small.copyWith(color: cs.onSurface, fontWeight: FontWeight.w600) : small));
    final carts = [if (p.buy.isNotEmpty) ...[cart('Add to cart', now: false), cart(cod == null ? 'Order now' : 'Order now · COD', now: true)]];
    final owned = _hangs ? button('Already owned', () => _hang(p, owned: true)) : null;
    final big = MediaQuery.textScalerOf(context).scale(13) > 17; // two side by side would break their words
    return Container(
      key: ValueKey('${p.store}:${p.id}'),
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: line ? BoxDecoration(border: Border(top: BorderSide(color: cs.onSurface.withValues(alpha: 0.1)))) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 96,
              height: 128,
              color: cs.onSurface.withValues(alpha: 0.05),
              alignment: Alignment.center,
              child: p.image == null
                  ? none
                  : Image.network(
                      p.image!,
                      width: 96,
                      height: 128,
                      fit: BoxFit.cover,
                      cacheWidth: (96 * MediaQuery.devicePixelRatioOf(context)).round(),
                      excludeFromSemantics: true,
                      errorBuilder: (_, __, ___) => none,
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_new(p)) Text('New', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface)),
              Text(p.name,
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w500, color: cs.onSurface)),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${soldAt(p.store)} · '),
                  if (priceSeen(p, _shop.now()) case final price when price.isNotEmpty)
                    TextSpan(text: price, style: const TextStyle(fontWeight: FontWeight.w600))
                  else
                    const TextSpan(text: 'price at the shop'),
                  if (p.mrp != null) ...[
                    const TextSpan(text: ' '),
                    TextSpan(text: rupees(p.mrp!), style: TextStyle(decoration: TextDecoration.lineThrough, color: cs.onSurfaceVariant)),
                    TextSpan(text: ' ${percentOff(p)}%\u00a0off'),
                  ],
                  if (p.rating != null) TextSpan(text: ' · ★\u00a0${p.rating}'),
                ]),
                style: small.copyWith(fontSize: 13.5, color: cs.onSurface),
              ),
              if (p.buy.isNotEmpty && sizes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Wrap(children: [
                    for (final s in sizes)
                      ChoiceChip(
                        label: ConstrainedBox(constraints: const BoxConstraints(minWidth: 16), child: Text(_said(s), textAlign: TextAlign.center)),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                        selected: s == size,
                        onSelected: (_) => setState(() {
                          _size[p.key] = s;
                          _ask = null;
                        }),
                      ),
                  ]),
                )
              else if (offered != null)
                Text(offered, style: small),
              if (own != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    SizedBox(width: 32, height: 36, child: WornPhoto(own, cacheWidth: (32 * MediaQuery.devicePixelRatioOf(context)).round())),
                    const SizedBox(width: 8),
                    Expanded(child: Text('You already own: ${own.name}', style: small.copyWith(color: cs.onSurface))),
                  ]),
                )
              else if (goes.isNotEmpty) ...[
                TextButton(
                  onPressed: () => setState(() => _opened.contains(p) ? _opened.remove(p) : _opened.add(p)),
                  style: TextButton.styleFrom(
                      foregroundColor: cs.onSurface, minimumSize: const Size(48, 48), padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                  child: Text('Goes with ${goes.length} of your pieces ${_opened.contains(p) ? '‹' : '›'}', style: const TextStyle(fontSize: 13)),
                ),
                if (_opened.contains(p)) Text(goes.map((g) => g.name).join(', '), style: small),
              ],
            ]),
          ),
        ]),
        const SizedBox(height: 4),
        if (big)
          // the note stays next to the button it is about
          for (final b in [...carts, if (note != null) note, view, if (owned != null) owned]) Padding(padding: const EdgeInsets.only(top: 8), child: b)
        else
          for (final row in [carts, [view, if (note ?? owned case final b?) b], [if (note != null && owned != null) owned]].where((r) => r.isNotEmpty))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                for (final (i, b) in row.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: b)],
              ]),
            ),
      ]),
    );
  }

  Widget _footer(BuildContext context, bool empty, bool filtered) {
    final cs = Theme.of(context).colorScheme;
    final small = TextStyle(fontSize: 13, height: 1.35, color: cs.onSurfaceVariant);
    final failed = [for (final s in _asked) if (_answers[s] case final a? when a.outcome != ShopOutcome.found) a];
    final offline = _done && _asked.isNotEmpty && failed.length == _asked.length && failed.every((a) => a.outcome == ShopOutcome.failed);
    // the brands at Myntra that didn't answer are one line, and links below with the rest
    final silent = [for (final a in failed) if (kAtMyntra.containsKey(a.store)) a.store], links = linkStores(_shop, _w);
    final also = [for (final s in [...kReadStores, ...kLinkStores]) if ((links.contains(s) || silent.contains(s)) && !_own.contains(s)) s];
    final price = priceLine(_w);
    final says = !_shop.data.shopping
        ? 'Shopping is off. Switch it on in Settings to search the stores.'
        : offline && _every.isEmpty
            ? 'No connection. Your wants are saved; search again from Wants when you’re online.'
            : offline && !empty
                ? 'No connection: these are the finds from last time.'
                : !_done || !empty
                    ? null
                    : filtered
                        ? 'Nothing left with these filters. Take one off to see more.'
                        : _every.isNotEmpty
                            ? 'None of the ${_every.length} finds says it comes in size ${_w.size}. For another size, search again from +.'
                            : 'Nothing${price.isEmpty ? '' : ' $price'} in these stores. Try other words${price.isEmpty ? '' : ', another price,'} or the stores below.';
    return Column(children: [
      if (says != null) Padding(padding: EdgeInsets.symmetric(vertical: empty ? 24 : 8), child: Text(says, textAlign: TextAlign.center, style: small)),
      for (final (s, why) in [
        for (final a in failed)
          if (!silent.contains(a.store)) (a.store, a.outcome == ShopOutcome.later ? 'next time.' : 'didn’t answer.'),
        if (_w.size != null)
          for (final s in _asked)
            if (_every.any((p) => p.store == s && noSizes(p)) && !_all.any((p) => p.store == s)) (s, 'doesn’t say its sizes.'),
      ])
        TextButton(
          onPressed: () => widget.openLink(storeLink(s, _w)),
          style: TextButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(48, 48), textStyle: _pillText(context)),
          child: _out('${storeName(s)} $why Open ${storeName(s)}'),
        ),
      if (!offline && silent.isNotEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text('${silent.map(storeName).join(', ')} didn’t answer at Myntra.', textAlign: TextAlign.center, style: small.copyWith(color: cs.onSurface))),
      if (also.isNotEmpty) ...[
        const SizedBox(height: 16),
        Semantics(header: true, child: pageHead(context, 'Also look on')),
        const SizedBox(height: 8),
        _links(also),
      ],
      const SizedBox(height: 16),
      Text('Prices are the stores’ own. One with a time is what it was then.', textAlign: TextAlign.center, style: small),
    ]);
  }
}
