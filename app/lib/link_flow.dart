// "Paste a link", a link shared to Ambara and a piece from a store account: the product's page is read (link.dart), its first pictures
// kept in store/, the owner says which is the front, the back and the side, and the usual review opens filled in
// (docs/shopping/DESIGN.md §8b). A store Ambara doesn't read goes to the photo flow, with what is known filled in.
// What was bought asks nothing of this: the clothes model tells the photos apart and the review hangs the piece by itself
// (ADR-51).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_flow.dart';
import 'closet_store.dart';
import 'cutout.dart' show kMaskSide;
import 'cutout_io.dart';
import 'garment.dart';
import 'nav.dart' show BackSheet;
import 'outfit.dart' show kMonths;
import 'shop.dart';
import 'stylist.dart' show Closet, kBottom;
import 'shot_flow.dart' show asImported, readShotFrom;

/// At most this many of a product's pictures are looked at (a back is often the fifth).
const kStorePictures = 6;

/// Builds a piece from a link: the one in [text] (shared), the clipboard's, or one typed; or from [bought], a find or an
/// item of a store account, which then waits as "On its way". Returns it with its category; null when the owner left it.
/// [onOpen]: "Open it", for a product that is in the closet already. [size], [arrived]: known of a [bought] one.
/// [owned]: had before it was found here, so it has arrived and what was paid isn't known.
Future<(String, RailGarment)?> addFromLink(BuildContext context,
    {required ShopEngine engine,
    required Closet closet,
    required String category,
    required ValueChanged<RailGarment> onOpen,
    String? text,
    Product? bought,
    String? size,
    bool arrived = false,
    bool owned = false,
    VoidCallback? onLiftHint}) async {
  var link = findLink(bought?.url ?? text);
  if (link == null) {
    final copied = findLink((await Clipboard.getData(Clipboard.kTextPlain).catchError((Object _) => null))?.text);
    if (!context.mounted) return null;
    // a store's link goes straight on; anything else copied waits in the field for a yes
    link = copied != null && linkTo(copied).store != null ? copied : await _askLink(context, copied);
  }
  if (link == null || !context.mounted) return null;
  final to = linkTo(link);
  if (!await _another(context, closet, to.key, onOpen) || !context.mounted) return null;

  final read = await Navigator.of(context)
      .push<LinkPick>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => LinkPage(engine: engine, link: link!, bought: bought)));
  if (read == null || !context.mounted) return null;
  final p = read.got ?? (bought == null ? null : importedFrom(bought));
  // a short link says which product only once it was followed
  if (read.to.key != to.key && (!await _another(context, closet, read.to.key, onOpen) || !context.mounted)) return null;
  if (bought == null && size == null && p != null) {
    size = await askSize(context, p.sizes, inStock: p.inStock) ?? '';
    if (!context.mounted) return null;
  }
  final store = read.to.name, price = owned ? null : (bought == null || bought.price == 0 ? p?.price : bought.price);
  return reviewPiece(
    context,
    category: slotOf(p?.type) ?? category,
    photo: read.front,
    views: read.views,
    auto: read.auto && slotOf(p?.type) != null, // never on a rail that was guessed
    draft: RailGarment(
      id: '',
      name: p?.name ?? '',
      image: read.front,
      description: p?.brand == null || p!.brand!.toLowerCase() == store.toLowerCase() ? 'From $store' : '${p.brand}, from $store',
      details: [if (size != null && size.isNotEmpty) 'Size $size', if (price != null && price > 0) 'Paid ${rupees(price)} at $store'],
      type: p?.type,
      colour: p?.colour,
      pattern: p?.pattern,
      fit: p?.fit,
      tags: p?.occasions ?? const [],
      status: bought == null || arrived || owned ? null : 'arriving',
      link: httpsLink(p?.link) ?? read.to.link,
    ),
    onLiftHint: onLiftHint,
  );
}

/// When [g] was added, as its id says ("mine-" and the microseconds): "3 Dec"; null for any other piece.
String? addedOn(RailGarment g) {
  final us = g.id.startsWith('mine-') ? int.tryParse(g.id.substring(5)) : null;
  if (us == null) return null;
  final d = DateTime.fromMicrosecondsSinceEpoch(us);
  return '${d.day} ${kMonths[d.month - 1]}';
}

/// false when the product [key] is in [closet] already and the owner doesn't want another (or opens the one there).
Future<bool> _another(BuildContext context, Closet closet, String key, ValueChanged<RailGarment> onOpen) async {
  final g = [for (final l in closet.values) ...l].where((g) => g.link != null && linkTo(Uri.parse(g.link!)).key == key).lastOrNull;
  if (g == null) return true;
  final on = addedOn(g);
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(on == null ? 'You added this before.' : 'You added this on $on.'),
      content: const Text('Add another?'),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Open it')),
        TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Add another')),
      ],
    ),
  );
  if (answer == false) onOpen(g);
  return answer ?? false;
}

Future<T?> _sheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => BackSheet(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.viewPaddingOf(context).bottom),
          child: child,
        ),
      ),
    );

ButtonStyle _filled(ColorScheme cs) =>
    FilledButton.styleFrom(backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size(0, 48), shape: const StadiumBorder());

Text _title(String s, ColorScheme cs) => Text(s, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: cs.onSurface));

/// The field for a link, with [copied] in it.
Future<Uri?> _askLink(BuildContext context, Uri? copied) => _sheet(context, LinkField(first: copied == null ? '' : '$copied'));

class LinkField extends StatefulWidget {
  const LinkField({super.key, this.first = ''});

  final String first;

  @override
  State<LinkField> createState() => _LinkFieldState();
}

class _LinkFieldState extends State<LinkField> {
  late final _text = TextEditingController(text: widget.first);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, link = findLink(_text.text);
    void go() {
      if (link != null) Navigator.of(context).pop(link);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _title('Paste a link', cs),
      const SizedBox(height: 16),
      TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => go(),
        decoration: InputDecoration(
          labelText: 'Paste a product link',
          hintText: 'https://…',
          filled: true,
          fillColor: cs.onSurface.withValues(alpha: 0.06),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 14),
      FilledButton(onPressed: link == null ? null : go, style: _filled(cs), child: const Text('Read the link')),
    ]);
  }
}

/// "Which size?": a tap answers. With no [sizes] known it is typed. '' = skipped, null = left.
Future<String?> askSize(BuildContext context, List<String> sizes, {List<String> inStock = const []}) =>
    _sheet(context, SizeQuestion(sizes: sizes, inStock: inStock));

class SizeQuestion extends StatefulWidget {
  const SizeQuestion({super.key, required this.sizes, this.inStock = const []});

  final List<String> sizes;

  /// The ones that can still be bought: the others are greyed, not shut (it was bought already). Empty: not known.
  final List<String> inStock;

  @override
  State<SizeQuestion> createState() => _SizeQuestionState();
}

class _SizeQuestionState extends State<SizeQuestion> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    void say(String s) => Navigator.of(context).pop(s.trim());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      _title('Which size?', cs),
      const SizedBox(height: 14),
      if (widget.sizes.isEmpty)
        TextField(
          controller: _text,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(12)],
          onSubmitted: say,
          decoration: InputDecoration(
            labelText: 'Size',
            hintText: 'M',
            filled: true,
            fillColor: cs.onSurface.withValues(alpha: 0.06),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        )
      else
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final s in widget.sizes)
            if (widget.inStock.isEmpty || widget.inStock.contains(s))
              ActionChip(label: Text(s), onPressed: () => say(s))
            else
              ActionChip(
                  label: Text(s, semanticsLabel: '$s, sold out', style: TextStyle(color: cs.onSurfaceVariant)),
                  side: BorderSide(color: cs.onSurface.withValues(alpha: 0.12)),
                  onPressed: () => say(s)),
        ]),
      const SizedBox(height: 14),
      if (widget.sizes.isEmpty) FilledButton(onPressed: () => say(_text.text), style: _filled(cs), child: const Text('Use this size')),
      TextButton(
        onPressed: () => say(''),
        style: TextButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(48, 48)),
        child: const Text('Skip'),
      ),
    ]);
  }
}

// ---- reading, and which photo is which ------------------------------------------------------------

/// What the page leaves with: the product (null: only its link is known) and its photos; [auto]: nobody had to choose them.
typedef LinkPick = ({LinkTo to, Imported? got, String front, Map<Face, String> views, bool auto});

/// A store's picture kept in store/, its long side 1024 px at most; null when the bytes are not a picture.
Future<String?> keepStorePicture(Uint8List bytes) async {
  var ext = switch (bytes.firstOrNull) { 0xFF => '.jpg', 0x89 => '.png', 0x52 => '.webp', _ => null };
  if (ext == null) return null;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes), desc = await ui.ImageDescriptor.encoded(buffer);
    final w = desc.width, h = desc.height, k = 1024 / math.max(w, h);
    if (w * h > 60e6) throw const FormatException('Too large to open');
    if (k < 1) {
      // ponytail: no JPEG encoder here, so a larger one becomes a PNG (about 1.5 MB); most stores send 1024 px as asked
      final codec = await desc.instantiateCodec(targetWidth: (w * k).round(), targetHeight: (h * k).round());
      final image = (await codec.getNextFrame()).image, png = await image.toByteData(format: ui.ImageByteFormat.png);
      codec.dispose();
      image.dispose();
      (bytes, ext) = (png!.buffer.asUint8List(), '.png');
    }
    desc.dispose();
    buffer.dispose();
    return await keepPhoto(bytes, ext, folder: 'store');
  } catch (_) {
    return null;
  }
}

/// "Reading Myntra…", then "Which photo is which?" (for a [bought] one the guess is taken); or why not, and the photo flow
/// instead.
class LinkPage extends StatefulWidget {
  const LinkPage({super.key, required this.engine, required this.link, this.bought});

  final ShopEngine engine;
  final Uri link;

  /// The result it was bought from: it stands in when its page doesn't answer.
  final Product? bought;

  @override
  State<LinkPage> createState() => _LinkPageState();
}

class _LinkPageState extends State<LinkPage> {
  late LinkTo _to = linkTo(widget.link);
  Imported? _got;
  String? _why; // it can't be read: the line that says so
  List<String>? _photos;
  List<Face?> _faces = const []; // what each photo shows (null: skipped)
  bool _told = false; // its store's terms, at the first link from it

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final a = await widget.engine.readLink(widget.link), name = a.to.name;
    if (!mounted) return;
    setState(() => _to = a.to);
    final bought = widget.bought, store = a.to.store;
    // a Shopify shop that is searched only: its product pages are never asked for (kPageStores)
    final searchOnly = store != null && store.startsWith('shopify:') && !kPageStores.contains(store);
    final outcome = searchOnly && widget.engine.blocked(store) ? ShopOutcome.blocked : a.outcome;
    // no answer (or its switch is off), but the result in hand has its name, its price and a picture; after a no the
    // store is left alone
    final got = bought != null && (a.got != null || outcome == ShopOutcome.failed || outcome == null && (searchOnly || a.to.ask != null || kLinkStores.contains(store))) ? importedFrom(bought, a.got) : a.got;
    if (got == null) {
      return setState(() => _why = switch (outcome) {
            null when a.to.ask != null && !widget.engine.reads(a.to) => '$name is switched off in Settings.',
            null => kPageStores.contains(a.to.store) ? 'Ambara can’t read this $name link.' : 'Ambara can’t read $name.',
            ShopOutcome.refused || ShopOutcome.blocked => '$name didn’t want to be read today. Ambara leaves it alone until tomorrow.',
            _ => '$name didn’t answer.',
          });
    }
    final photos = <String>[], shots = <ShotLook>[];
    for (final url in got.images.take(kStorePictures)) {
      final r = await widget.engine.picture(got.store, url);
      final path = r == null ? null : await keepStorePicture(r.bodyBytes);
      if (!mounted) return;
      if (path == null || photos.contains(path)) continue;
      try {
        final small = await decodePhoto(path, side: kMaskSide), pix = await pixelsOf(small);
        small.dispose();
        final legs = slotOf(got.type) == kBottom ? await firstLook(pix, aim: aimFor(kBottom)) : null;
        final look = shotLook(legs == null ? await classesOf(pix) : legs.classes, pix.w, pix.h);
        photos.add(path);
        shots.add(legs == null ? look : legsLook(look, legs.mask, pix.w, pix.h, short: got.type == 'Shorts'));
      } catch (_) {} // it came cut short: the others do
    }
    if (!mounted) return;
    _told = photos.isNotEmpty && widget.engine.data.firstTime([got.store]).isNotEmpty;
    if (_told) widget.engine.save().catchError((Object _) {});
    setState(() {
      _got = got;
      if (photos.isEmpty) {
        _why = '$name’s pictures didn’t come.';
      } else {
        _photos = photos;
        _faces = [for (final v in guessViews(shots)) v == null ? null : Face.values.firstWhere((f) => f.name == v.toLowerCase())];
      }
    });
    if (bought != null && _why == null) _use(auto: true);
  }

  /// The next answer for photo [i]: Front, Back, Side, Skip; from Skip, the first that no photo has yet. Only one photo
  /// is each; the one before gives it up.
  void _turn(int i) {
    HapticFeedback.selectionClick();
    setState(() {
      final next = switch (_faces[i]) {
        null => Face.values.firstWhere((f) => !_faces.contains(f), orElse: () => Face.front),
        Face.front => Face.back,
        Face.back => Face.side,
        Face.side => null,
      };
      _faces = [for (final (k, f) in _faces.indexed) k == i ? next : (f == next ? null : f)];
    });
  }

  void _use({bool auto = false}) {
    if (ModalRoute.of(context)?.isCurrent != true) return; // closing already: that would take the page below
    final photos = _photos!;
    String? of(Face f) => _faces.contains(f) ? photos[_faces.indexOf(f)] : null;
    Navigator.of(context).pop<LinkPick>(
        (to: _to, got: _got, front: of(Face.front)!, views: {for (final f in const [Face.back, Face.side]) if (of(f) case final p?) f: p}, auto: auto));
  }

  Future<void> _screenshot() async {
    final s = await readShotFrom(context);
    if (s == null || !mounted) return;
    Navigator.of(context).pop<LinkPick>((to: _to, got: _got ?? (s.read == null ? null : asImported(s.read!)), front: s.photo!, views: const {}, auto: false));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, photos = _photos, why = _why;
    final small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(leading: const BackButton(), titleSpacing: 0, centerTitle: true, title: Text(_to.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (why != null) ...[
                  Text(why, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w600, color: cs.onSurface)),
                  const SizedBox(height: 6),
                  Text('Share a screenshot of the product instead.', textAlign: TextAlign.center, style: small),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _screenshot,
                    icon: const Icon(Icons.photo_library_outlined, size: 20),
                    label: const Text('Choose a screenshot'),
                    style: _filled(cs),
                  ),
                ] else if (photos == null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.onSurface)),
                      const SizedBox(width: 10),
                      Flexible(child: Text('Reading ${_to.name}…', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface))),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Text('Only this product’s page and its pictures are asked for.', textAlign: TextAlign.center, style: small),
                ] else ...[
                  Text('Which photo is which?', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: cs.onSurface)),
                  const SizedBox(height: 4),
                  Text('Tap a photo to change what it shows.', textAlign: TextAlign.center, style: small),
                  const SizedBox(height: 18),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final (i, path) in photos.indexed) _photo(cs, i, path),
                    ]),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _faces.contains(Face.front) ? _use : null,
                    style: _filled(cs).copyWith(minimumSize: const WidgetStatePropertyAll(Size(220, 50))),
                    child: const Text('Use these'),
                  ),
                  if (!_faces.contains(Face.front))
                    Padding(padding: const EdgeInsets.only(top: 8), child: Text('One of them must be the front.', textAlign: TextAlign.center, style: small)),
                  if (_told)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Text(
                          'First link from ${_to.name}: its terms don’t allow apps to read it automatically. Ambara does it only when you search, '
                          're-check your wants or add a piece from a link, at your own risk. It has a switch in Settings, Shopping.',
                          textAlign: TextAlign.center,
                          style: small),
                    ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _photo(ColorScheme cs, int i, String path) {
    final f = _faces[i], label = f == null ? 'Skip' : kViews[f.index];
    return Semantics(
      button: true,
      label: 'Photo ${i + 1}: $label',
      excludeSemantics: true,
      onTap: () => _turn(i),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _turn(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5), // four fit a 360 dp phone
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72,
              height: 96,
              foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.onSurface.withValues(alpha: f == null ? 0.12 : 1), width: f == null ? 1 : 2)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Opacity(
                  opacity: f == null ? 0.45 : 1,
                  child: Image(image: imageOf(path), width: 72, height: 96, fit: BoxFit.cover),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(fontSize: 13, fontWeight: f == null ? FontWeight.w400 : FontWeight.w600, color: f == null ? cs.onSurfaceVariant : cs.onSurface)),
          ]),
        ),
      ),
    );
  }
}
