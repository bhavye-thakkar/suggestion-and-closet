// The app: three sections (Today, Wardrobe, Stylist) under one floating bar, over one closet.
import 'dart:async' show unawaited;
import 'dart:io' show HttpClient, HttpOverrides, SecurityContext;

import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'account.dart' show StoreItem;
import 'add_flow.dart';
import 'backup.dart';
import 'catalog.dart';
import 'closet_store.dart';
import 'day.dart';
import 'files.dart' show openLink, sharedIn, shareMenu;
import 'garment.dart';
import 'intro.dart';
import 'laundry.dart';
import 'like_flow.dart';
import 'link_flow.dart';
import 'marks.dart';
import 'nav.dart';
import 'perf.dart';
import 'piece_detail.dart';
import 'rail.dart';
import 'settings_sheet.dart';
import 'shop.dart';
import 'shop_results.dart' show openShopResults;
import 'shop_sheet.dart';
import 'shot_flow.dart';
import 'sky.dart' show skyBehindBar;
import 'style_quiz.dart';
import 'stylist_page.dart';
import 'taste.dart';
import 'today.dart';
import 'wants_view.dart';
import 'weather.dart' show Sky;

Future<void> main() async {
  // `--dart-define=PERF=true` builds print each batch of frames to logcat ("PERF ..."): how long the UI thread
  // (build) and the GPU thread (raster) took, so lag on a phone can be measured without a profile build.
  if (kPerf) {
    WidgetsFlutterBinding.ensureInitialized().addTimingsCallback((frames) {
      int ms(Duration d) => d.inMicroseconds ~/ 1000;
      final b = frames.map((f) => ms(f.buildDuration)).toList(), r = frames.map((f) => ms(f.rasterDuration)).toList();
      int max(List<int> l) => l.reduce((a, c) => a > c ? a : c);
      // ignore: avoid_print
      print('PERF n=${frames.length} build avg=${b.reduce((a, c) => a + c) ~/ b.length} max=${max(b)} '
          'raster avg=${r.reduce((a, c) => a + c) ~/ r.length} max=${max(r)} slow=${frames.where((f) => f.totalSpan.inMicroseconds > 16667).length}');
    });
  }
  // The saved closet before the first frame (Android's splash stays up meanwhile): read after it, the
  // Wardrobe opened on the built-in pieces and re-laid itself out a moment later.
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) HttpOverrides.global = AsAmbara();
  await readPerfSwitches();
  if (kMarks) {
    await marks.load().catchError((Object _) {});
    WidgetsBinding.instance.addObserver(marks); // before MaterialApp, so Back leaves a tool before it moves the app
  }
  final saved = await firstCloset().catchError((Object _) => null);
  runApp(ClosetApp(saved: saved));
}

/// Everything the app asks for says who it is (docs/shopping), the stores' pictures too: Image.network can only add
/// a user agent after Dart's own "Dart/3.6 (dart:io)".
class AsAmbara extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(context)..userAgent = kShopAgent;
}

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.grey, brightness: b, dynamicSchemeVariant: DynamicSchemeVariant.monochrome).copyWith(
      surface: dark ? const Color(0xFF0A0A0A) : Colors.white,
      onSurface: dark ? const Color(0xFFFAFAFA) : const Color(0xFF111113),
      onSurfaceVariant: dark ? const Color(0xFFA1A1A1) : const Color(0xFF737373),
      surfaceContainerLowest: dark ? const Color(0xFF171717) : Colors.white,
      primary: dark ? const Color(0xFFFAFAFA) : const Color(0xFF111113),
    ),
    actionIconTheme: ActionIconThemeData(backButtonIconBuilder: (_) => const Icon(Icons.arrow_back_rounded)), // as GlassBack's
  );
}

class ClosetApp extends StatelessWidget {
  const ClosetApp({super.key, this.day, this.section = 1, this.taste, this.saved, this.shop});

  /// The closet read before the first frame (null: read it after, as tests do).
  final Map<String, List<RailGarment>>? saved;

  /// Given by tests; the app makes its own.
  final DayModel? day;
  final TasteModel? taste;
  final ShopEngine? shop;

  /// The section it opens on: always Wardrobe (tests open the others).
  final int section;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Ambara',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        builder: kMarks || (kDebugMode && debugMarks) ? (_, app) => MarksLayer(child: app!) : null,
        home: Shell(day: day, section: section, taste: taste, saved: saved, shop: shop),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key, this.day, this.section = 1, this.taste, this.saved, this.shop});

  final Map<String, List<RailGarment>>? saved;

  final DayModel? day;
  final int section;

  /// Given by tests; the app makes its own (and only then shows the first-run screens).
  final TasteModel? taste;

  /// Given by tests; the app reads its own from wants.json.
  final ShopEngine? shop;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  late final DayModel _day = widget.day ?? DayModel();
  late final TasteModel _taste = widget.taste ?? TasteModel(stored: widget.day == null);
  late int _section = widget.section;
  var _category = 0;

  /// What the Wardrobe shows: all (the rail), worn (the chair), washing or wants.
  var _view = 'all';
  PieceActions get _actions => PieceActions(setStatus: _setStatus, edit: _edit, style: _style, like: _shop.data.shopping ? _like : null);

  /// The piece just added: its rail turns it to the front.
  String? _fresh;

  /// Types whose rail already brushed in: coming back to the Wardrobe doesn't replay it.
  final _brushed = <String>{};

  /// Sections opened so far: each is built the first time and then kept (ADR-25).
  final _opened = <int>{};

  /// A hidden page's last build: it isn't rebuilt (nor its looks scored again) until it is shown.
  final _built = <int, Widget>{};
  // a category added to the app later still appears, with its built-in pieces
  late var _closet = widget.saved == null ? startingCloset() : {...startingCloset(), ...widget.saved!};

  /// Wants and the store switches (wants.json, docs/shopping); until it is read, and in tests, one that never writes.
  late var _shop = widget.shop ?? ShopEngine(ShopData(), save: (_) async => throw StateError('wants.json isn’t open yet')); // so nothing says "Saved"

  /// [_shop] is the real one by now: wants are re-checked and what was shared in is taken.
  late var _shopOpen = widget.shop != null;
  final _types = MenuController();
  bool _typesWereOpen = false;

  String get _id => railCategories[_category].id;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _shop.bought = _bought;
    if (widget.saved == null) {
      loadCloset().then((saved) {
      if (saved == null || !mounted) return;
      // a category added to the app later still appears, with its built-in pieces
      setState(() => _closet = {...startingCloset(), ...saved});
    }, onError: (Object _) {}); // no storage (tests, a broken plugin): keep the built-in closet
    }
    if (widget.saved case final saved?) {
      // ponytail: at the next start, not when a piece goes: Undo may still want its pictures
      sweepStore([for (final l in saved.values) ...l]).catchError((Object _) {});
    }
    if (widget.shop != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _news());
    } else if (widget.day == null) {
      ShopEngine.open().then((e) {
        if (!mounted) return;
        setState(() => _shop = e
          ..weather = (() => _day.weatherOn(_day.today))
          ..bought = _bought);
        _shopOpen = true;
        shareMenu(e.data.shopping);
        _news();
        _backFromShop();
      }, onError: (Object _) {});
    }
    _day.load();
    _taste.addListener(_tasteChanged);
    _taste.load().then((_) => _firstRun());
    rescuePhoto().then((p) {
      if (p != null && mounted) _say('Your last photo is kept. Find it under + in “How it looks”.');
    }, onError: (Object _) {});
  }

  void _tasteChanged() => _day.setTaste(_taste.taste);

  /// The first run: how to photograph a piece, then perhaps the first one.
  Future<void> _firstRun() async {
    if (!mounted || !_taste.stored || _taste.seen.contains('intro')) return;
    _taste.see('intro');
    if (await showIntro(context) == 'add' && mounted) _add();
  }

  void _say(String text, {VoidCallback? undo}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 96), // above the floating bar
      content: Text(text),
      duration: Duration(seconds: undo == null ? 5 : 8), // time to reach for Undo
      action: undo == null ? null : SnackBarAction(label: 'Undo', onPressed: undo),
    ));

  /// The whole closet at once (import and its undo).
  void _setCloset(Map<String, List<RailGarment>> closet) {
    setState(() => _closet = closet);
    saveCloset(_closet).catchError((Object e) {
      if (mounted) _say('Could not save the closet: $e');
    });
  }

  void _settings() => openSettings(context, day: _day, closet: () => _closet, onImport: _import, shop: _shop, onStore: _fromStore).then((_) {
        if (_shopOpen) shareMenu(_shop.data.shopping); // "Add to Ambara" follows the Shopping switch
        if (mounted) setState(() {}); // and so do the wants in All
      });

  Future<void> _import(Backup file, {required bool replace}) async {
    final theirs = await bringIn(file);
    if (!mounted) return;
    final closet = _closet, day = _day.data, taste = _taste.taste; // as they are now: keeping the photos takes seconds
    final put = replace ? {...startingCloset(), ...theirs} : mergeClosets(closet, theirs);
    _setCloset(put);
    _day.restore(replace ? file.day : mergeDays(day, file.day));
    if (replace || taste.isEmpty) _taste.set(file.taste); // "Add" keeps a taste you already have
    var came = const <String>{}, said = 'Imported your data';
    try {
      if (_shopOpen) came = await _shop.addAll(file.wants);
    } catch (_) {
      said = 'Imported, but the wants couldn’t be saved';
    }
    if (!mounted) return;
    _say(said, undo: () {
      _setCloset(undoImport(_closet, before: closet, put: put, replaced: replace));
      _day.restore(day);
      _taste.set(taste);
      _shop.dropAll(came).catchError((Object _) {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    setState(() {}); // it may be another day by now
    _day.refresh();
    _news();
  }

  /// At every start and every return: what another app shared, and the wants not searched for 6 hours.
  void _news() {
    if (!_shopOpen) return;
    _shared();
    _shop.recheck(onNews: () {
      if (mounted) setState(() {});
    });
  }

  bool _taking = false;

  /// A link or a picture from Android's share menu ("Add to Ambara"), as a new piece.
  Future<void> _shared() async {
    if (_taking) return;
    _taking = true;
    var took = false;
    try {
      final item = await sharedIn();
      took = item != null;
      if (item == null || !mounted || !_shop.data.shopping) return;
      if (findLink(item.text) != null) return _put(await _fromLink(text: item.text));
      final bytes = item.picture;
      if (bytes == null || bytes.length < 8) return _say('No link or picture in what was shared.');
      _put(await _fromShot(bytes, item.page));
    } catch (e) {
      if (mounted) _say('Could not add what was shared: $e');
    } finally {
      _taking = false;
      if (took && mounted) unawaited(_shared()); // another may have come while that one's page was open
    }
  }

  /// A piece from a product's link ([text], the clipboard's or a typed one) or from a result that was [bought].
  Future<(String, RailGarment)?> _fromLink({String? text, Product? bought, String? size, bool arrived = false, bool owned = false}) => addFromLink(context,
      engine: _shop,
      closet: _closet,
      category: _id,
      text: text,
      bought: bought,
      size: size,
      arrived: arrived,
      owned: owned,
      onLiftHint: _liftHint,
      onOpen: (g) => _open((category: _categoryOf(g.id)!, piece: g)));

  /// A find the owner says was bought, or is [owned] already: made and hung without another question; what needs a hand
  /// shows its page.
  Future<void> _bought(Product find, String? size, {bool owned = false}) async {
    final added = await _fromLink(bought: find, size: size, owned: owned);
    if (added == null || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst); // the results
    _put(added);
  }

  /// Android closed Ambara while a find's shop was open (within the hour): its results again, which ask about it.
  void _backFromShop() {
    final w = _shop.data.went, want = _shop.data.wants.where((x) => x.id == w?.want).firstOrNull;
    if (w == null || want == null || !_shop.data.shopping || _shop.now().difference(w.at).inMinutes.abs() >= 60) return;
    openShopResults(context, engine: _shop, closet: _closet, want: want, openLink: openLink);
  }

  /// A piece from an order's screenshot, shared or chosen now; a picture with no product in it is an ordinary photo.
  Future<(String, RailGarment)?> _fromShot([Uint8List? picture, Uint8List? page]) =>
      addFromShot(context, engine: _shop, category: _id, fromLink: (u) => _fromLink(text: '$u'), picture: picture, page: page, onLiftHint: _liftHint);

  /// An item off a store account's page (Settings → Your store accounts); false when the owner left it.
  Future<bool> _fromStore(StoreItem i) async {
    final added = await _fromLink(bought: i.product, size: i.size, arrived: !i.arriving);
    _put(added);
    return added != null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _taste.removeListener(_tasteChanged);
    if (widget.taste == null) _taste.dispose();
    if (widget.day == null) _day.dispose();
    super.dispose();
  }

  /// Every change goes through here, so the closet on disk always matches the screen.
  void _change(String id, List<RailGarment> list) => _setCloset({..._closet, id: list});

  void _move(int from, int to) {
    final list = [..._closet[_id]!];
    list.insert(to, list.removeAt(from));
    _change(_id, list);
  }

  /// The category [id] hangs in.
  String? _categoryOf(String id) {
    for (final MapEntry(:key, :value) in _closet.entries) {
      if (value.any((g) => g.id == id)) return key;
    }
    return null;
  }

  /// "Touch and hold …" in Add a piece is shown once, as the first-run screens are (ADR-16): called when it was.
  VoidCallback? get _liftHint => _taste.seen.contains('lift') ? null : () => _taste.see('lift');

  /// Puts [g] where the piece with its id is.
  void _replace(String category, RailGarment g) => _change(category, [for (final x in _closet[category]!) x.id == g.id ? g : x]);

  RailGarment _setStatus(RailGarment g, String status) {
    final category = _categoryOf(g.id);
    if (category == null) return g;
    final now = g.copyWith(status: status);
    _replace(category, now);
    return now;
  }

  Future<RailGarment?> _edit(RailGarment g) async {
    final from = _categoryOf(g.id);
    if (from == null) return null;
    final done = await reviewPiece(context, category: from, piece: g, onLiftHint: _liftHint);
    if (done == null || !mounted) return null;
    final (to, piece) = done;
    if (to == from) {
      _replace(from, piece);
      return piece;
    }
    // another kind of piece now: it hangs on that rail, and its page closes
    _setCloset({
      ..._closet,
      from: [
        for (final x in _closet[from]!)
          if (x.id != g.id) x
      ],
      to: [..._closet[to]!, piece]
    });
    Navigator.of(context).maybePop();
    _say('Moved to ${railCategories.firstWhere((c) => c.id == to).label}');
    return null;
  }

  /// "What goes with this?": today's look (or tomorrow's, once today is chosen) built round [g].
  void _style(RailGarment g) {
    final category = _categoryOf(g.id);
    if (category == null) return;
    final today = _day.pin(_day.today, category, g.id);
    if (!today && !_day.pin(_day.tomorrow, category, g.id)) {
      _say('Today’s and tomorrow’s looks are already chosen');
      return;
    }
    Navigator.of(context).maybePop();
    setState(() {
      _section = today ? 0 : 2;
      _fresh = null;
    });
    _say('A look round your ${g.name}');
  }

  /// A piece's page, from the chair, the wash or a search.
  void _open(Placed p) => openPiece(context, items: [p.piece], index: 0, onShow: (_) {}, onDelete: _delete, actions: _actions);

  Future<void> _cleanup() async {
    final done = await openCleanup(context, closet: _closet);
    if (done == null || done.isEmpty || !mounted) return;
    final before = {
      for (final g in _closet.values.expand((l) => l))
        if (done.containsKey(g.id)) g.id: g
    };
    _setCloset({
      for (final MapEntry(:key, :value) in _closet.entries) key: [for (final g in value) done[g.id] ?? g]
    });
    _say('Cut out ${done.length} ${done.length == 1 ? 'photo' : 'photos'}', undo: () {
      // only the pieces it cut out go back; anything changed since stays
      _setCloset({
        for (final MapEntry(:key, :value) in _closet.entries) key: [for (final g in value) before[g.id] ?? g]
      });
    });
  }

  Future<void> _quiz() async {
    final t = await runQuiz(context, closet: _closet, from: _taste.taste);
    if (t == null || !mounted) return;
    _taste.set(t);
    _say('Your looks now lean your way');
  }

  void _styleSheet() => showStyleSheet(context, taste: _taste.taste, closet: _closet, onRetake: _quiz);

  void _delete(RailGarment g) {
    final id = _categoryOf(g.id);
    if (id == null) return;
    final at = _closet[id]!.indexWhere((x) => x.id == g.id);
    if (at < 0) return;
    _change(id, [..._closet[id]!]..removeAt(at));
    _say('Removed ${g.name}', undo: () {
      final list = [..._closet[id]!];
      list.insert(at.clamp(0, list.length), g);
      _change(id, list);
    });
  }

  Future<void> _add([String? category]) async {
    final worn = {
      for (final g in _closet.values.expand((l) => l)) ...[g.image, if (g.original != null) g.original!]
    };
    _put(await addPiece(context, category: category ?? _id, worn: worn, onLiftHint: _liftHint, fromLink: _shop.data.shopping ? _fromLink : null, fromShot: _shop.data.shopping ? _fromShot : null));
  }

  /// Hangs a new piece and shows it there (null: the owner left it).
  void _put((String, RailGarment)? added) {
    if (added == null || !mounted) return;
    final (id, g) = added;
    _change(id, [..._closet[id]!, g]);
    setState(() {
      _fresh = g.id;
      _category = railCategories.indexWhere((c) => c.id == id);
      _section = 1; // show it where it hangs
      _view = 'all';
    });
    _say(g.status == 'arriving' ? 'On its way, and on your rail. Tap “It’s here” on its page when it comes.' : 'Added to your wardrobe',
        undo: () => _change(id, [for (final x in _closet[id]!) if (x.id != g.id) x]));
  }

  /// + → Find something to buy (docs/shopping).
  void _find([String? words]) =>
      openFindSheet(context, engine: _shop, closet: _closet, openLink: openLink, forWhom: _taste.taste.who, words: words, onSaved: (_) {
        if (mounted) setState(() {});
      });

  /// Find something like a photo, or like [piece] (its page's button): the words for that form, to edit.
  Future<void> _like([RailGarment? piece]) async {
    final words = await wordsLike(context, piece: piece);
    if (words != null && mounted) _find(words);
  }

  /// The wants: the Wants view, and (short when there are none) under the rail on All.
  Widget _wants({bool short = false}) => WantsView(
      engine: _shop, closet: _closet, openLink: openLink, onFind: _find, onChanged: () => setState(() {}), short: short);

  /// The round +: with Shopping on, a choice of Add a piece or Find something to buy.
  void _plus() => _shop.data.shopping ? openPlus(context, onAdd: _add, onFind: _find, onLike: _like) : _add();

  void _go(int i) {
    if (i == 1 && _section == 1) {
      if (_view != 'all') return setState(() => _view = 'all');
      // Wardrobe again: its list of types, unless this very tap closed it (a tap outside does)
      if (!_typesWereOpen) _types.open();
      _typesWereOpen = false;
      return;
    }
    setState(() {
      _section = i;
      _fresh = null;
    });
    if (i == 2) _firstStylist();
  }

  /// The Stylist's first visit: what its quiz is for.
  Future<void> _firstStylist() async {
    if (!_taste.stored || _taste.seen.contains('stylist') || !_taste.taste.isEmpty) return;
    _taste.see('stylist');
    if (await showStylistIntro(context) && mounted) _quiz();
  }

  @override
  Widget build(BuildContext context) {
    final themeDark = Theme.of(context).brightness == Brightness.dark;
    _opened.add(_section);
    // Back returns to Today before it leaves the app.
    return PopScope(
      canPop: _section == 1 && _view == 'all', // Back goes to the Wardrobe (and from Worn or Washing to All) first
      onPopInvokedWithResult: (left, _) {
        if (left) return;
        Navigator.canPop(context) ? Navigator.pop(context) : _go(1); // an open menu first (GlassMenu)
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false, // the forms are sheets and move by themselves
        body: ListenableBuilder(
          listenable: _day,
          // the Wardrobe never reads the day: weather and taste news don't rebuild its rail
          child: _opened.contains(1) ? _wardrobe(context, themeDark) : null,
          builder: (context, wardrobe) {
            final (kind, sky) = switch (_section) { 0 => (skyNow(_day).$1, skyNow(_day).$3), 2 => skyTomorrow(_day), _ => (null, null) };
            final dark = sky?.dark ?? themeDark;
            Widget page(int i) => switch (i) {
                  0 => TodayPage(
                      day: _day,
                      closet: _closet,
                      onAdd: _add,
                      onSettings: _settings,
                      onWash: () => setState(() {
                            _section = 1;
                            _view = 'washing';
                          })),
                  1 => wardrobe!,
                  _ => StylistPage(day: _day, closet: _closet, onAdd: _add, onSettings: _settings, onStyle: _styleSheet),
                };
            return Stack(children: [
              // Sections switch at once, as a phone's own tab bar (and the site) does; the droplet glides. A fade drew
              // both whole pages every frame and dropped frames on the phone. A page is built when first opened and then
              // kept, hidden and still (no tickers, no focus) behind the one shown, so coming back costs nothing and the
              // rail is where you left it. Every page fills the screen (ADR-19). ADR-25.
              Positioned.fill(
                // three pages are mounted: none may claim the route's one scroll controller (keyboard paging threw)
                child: PrimaryScrollController.none(
                  child: Stack(fit: StackFit.expand, children: [
                  for (final i in const [0, 1, 2])
                    if (_opened.contains(i))
                      Offstage(
                        key: ValueKey(i),
                        offstage: i != _section,
                        // a hidden page's rail takes no part in hero flights: "What goes with this?" closes a piece's page
                        // onto Today or Stylist, and the piece flew to its hanger on the hidden Wardrobe and vanished
                        child: TickerMode(
                          enabled: i == _section,
                          child: HeroMode(
                            enabled: i == _section,
                            child: ExcludeFocus(
                                excluding: i != _section,
                                child: i == _section || !_built.containsKey(i) ? (_built[i] = page(i)) : _built[i]!),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 0,
                child: SafeArea(
                  top: false,
                  left: false,
                  right: false,
                  minimum: const EdgeInsets.only(bottom: kBarGap),
                  child: Listener(
                    onPointerDown: (_) => _typesWereOpen = _section == 1 && _types.isOpen, // the list exists only there
                    child: Center(
                      heightFactor: 1,
                      child: SectionBar(
                          selected: _section, onSelect: _go, onAdd: _plus, dark: dark, blur: _section != 1, ground: sky == null || kind == Sky.fog ? null : skyBehindBar(context, sky)),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }

  /// The button that says which type hangs on the rail, and lists the others.
  Widget _typePicker(bool dark) {
    final ink = inkOn(dark), c = railCategories[_category];
    return GlassMenu(
      controller: _types,
      dark: dark,
      items: [
        for (final (i, c) in railCategories.indexed)
          GlassItem(
            c.label,
            icon: CustomPaint(size: const Size.square(20), painter: IconPainter(c.icon, ink, 1.7)),
            note: '${_closet[c.id]!.length}',
            selected: i == _category,
            onTap: () => setState(() {
              _category = i;
              _fresh = null;
            }),
          ),
      ],
      builder: (context, menu) => GlassButton(
        label: 'Type: ${c.label}',
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
        dark: dark,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              CustomPaint(size: const Size.square(20), painter: IconPainter(c.icon, ink, 1.8)),
              const SizedBox(width: 10),
              Flexible(child: Text(c.label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink))),
              const SizedBox(width: 6),
              Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: ink),
            ]),
          ),
        ),
      ),
    );
  }

  /// All, Worn, Washing, Wants: the rail, the pieces on the chair or in the wash, or what to buy (docs/shopping).
  Widget _views(bool dark) {
    final ink = inkOn(dark);
    int count(String s) => s == 'wants' ? _shop.data.wants.length : placed(_closet, (g) => g.status == s).length;
    // large text shrinks it rather than spilling off a narrow phone
    return FittedBox(
        fit: BoxFit.scaleDown,
        child: LiquidGlass(
          dark: dark,
          blur: false,
          shape: BorderRadius.circular(99),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final (id, label) in const [('all', 'All'), ('worn', 'Worn'), ('washing', 'Washing'), ('wants', 'Wants')])
                Press(
                  label: id == 'all' ? label : '$label: ${count(id)}',
                  selected: _view == id,
                  onTap: () => setState(() {
                    _view = id;
                    _fresh = null;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    constraints: BoxConstraints(
                        // room for a count: nothing shifts when one appears; the four fit a 360 dp phone unshrunk
                        minHeight: 34,
                        minWidth: switch (id) { 'all' => 56, 'worn' => 78, 'washing' => 104, _ => 84 }),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: _view == id ? ink : Colors.transparent),
                    child: Text(
                      id == 'all' || count(id) == 0 ? label : '$label ${count(id)}',
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: _view == id ? (dark ? const Color(0xFF0A0A0A) : Colors.white) : ink.withValues(alpha: 0.7)),
                    ),
                  ),
                ),
            ]),
          ),
        ));
  }

  Widget _wardrobe(BuildContext context, bool dark) {
    final cs = Theme.of(context).colorScheme;
    final category = railCategories[_category];
    final items = _closet[category.id]!;
    final (eyebrow, heading) = headline(items.length);
    final wide = MediaQuery.sizeOf(context).width >= 640;
    final photos = _view == 'all' ? uncut(_closet).length : 0;
    final display = ClothingRail(
      key: ValueKey(category.id), // a fresh rail per category, brushed in the first time only
      brushIn: _view != 'all' || _brushed.add(category.id),
      items: items,
      onMove: _move,
      onDelete: _delete,
      actions: _actions,
      autoplay: true,
      show: _fresh,
      caption:
          items.isEmpty ? 'No ${category.label.toLowerCase()} on the rail yet.' : 'Brush along the rail, slide a hanger, lift a piece to see it all round.',
      // on a phone the + in the bar is right there, and this button would lie under the bar
      action: !wide
          ? null
          : FilledButton(
              onPressed: () => _add(),
              style: FilledButton.styleFrom(
                backgroundColor: cs.onSurface,
                foregroundColor: cs.surface,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: const StadiumBorder(),
                elevation: 1,
              ),
              child: const Text('Add a piece', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: barStyle(dark),
      child: Stack(children: [
        // its own ground: the page it replaces stays solid under it while it fades in (ADR-24), and must be covered
        Positioned.fill(child: ColoredBox(color: cs.surface)),
        // one light over the whole page, so no box shows where the rail begins
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.64, -1),
                radius: 1.6,
                colors: [cs.onSurface.withValues(alpha: 0.07), cs.onSurface.withValues(alpha: 0)],
                stops: const [0, 0.8],
              ),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: barReserve(context) + 12), // room to scroll past the floating bar
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(children: [
                      GlassButton(
                        label: 'Search the wardrobe',
                        onTap: () => openSearch(context, closet: _closet, onOpen: _open),
                        dark: dark,
                        child: SizedBox.square(dimension: 48, child: Icon(Icons.search_rounded, size: 23, color: inkOn(dark))),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Center(child: _typePicker(dark))),
                      const SizedBox(width: 8),
                      GlassButton(
                        label: 'Settings',
                        onTap: _settings,
                        dark: dark,
                        child: SizedBox.square(dimension: 48, child: Icon(Icons.settings_outlined, size: 22, color: inkOn(dark))),
                      ),
                    ]),
                  ),
                  Padding(padding: EdgeInsets.fromLTRB(16, wide ? 14 : 6, 16, 0), child: _views(dark)),
                  if (_view == 'wants')
                    _wants()
                  else if (_view != 'all')
                    LaundryView(
                      status: _view,
                      pieces: placed(_closet, (g) => g.status == _view),
                      onStatus: (p, s) => _setStatus(p.piece, s),
                      onOpen: _open,
                    )
                  else ...[
                    // photos to cut out: the banner takes the heading's place, so the rail's words stay above the bar
                    if (photos > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        child: GlassButton(
                          label: 'Cut out your photos',
                          onTap: _cleanup,
                          dark: dark,
                          radius: 20,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                            child: Row(children: [
                              Icon(Icons.auto_awesome_outlined, size: 22, color: inkOn(dark)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('Cut out your photos', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: inkOn(dark))),
                                  Text('$photos still ${photos == 1 ? 'has its' : 'have their'} background · on your phone',
                                      style: TextStyle(fontSize: 12, color: inkOn(dark).withValues(alpha: 0.65))),
                                ]),
                              ),
                              Icon(Icons.north_east_rounded, size: 18, color: inkOn(dark)),
                            ]),
                          ),
                        ),
                      ),
                    if (photos == 0)
                      Padding(
                        padding: EdgeInsets.fromLTRB(24, wide ? 14 : 6, 24, 0),
                        child: Semantics(
                          label: eyebrow,
                          child: Text(heading,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: wide ? 30 : 21, fontWeight: FontWeight.w500, letterSpacing: -0.5, color: cs.onSurface)),
                        ),
                      ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      // rails differ in height: centred, a shorter one dropped 20-60 dp for the fade, then jumped up
                      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, if (current != null) current]),
                      child: KeyedSubtree(key: ValueKey(category.id), child: display),
                    ),
                    // below the rail, which is as tall as before: the page scrolls down to them (nothing to offer with Shopping off)
                    if (_shop.data.shopping || _shop.data.wants.isNotEmpty) _wants(short: true),
                  ],
                ]),
              ),
            ),
          ),
        ),
        // what scrolls under the bar fades out, so no words show between the bar and the +
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: barReserve(context) + 12,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [cs.surface, cs.surface, cs.surface.withValues(alpha: 0)],
                    stops: const [0, 0.3, 1]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}
