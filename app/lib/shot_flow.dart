// Order screenshots (docs/shopping S16): one is picked or shared, its text is read on the phone (MainActivity's Vision
// "text"), shot.dart's rules pick the piece out of it, and the usual review opens filled in, with the product's picture
// cut out of the screenshot. Nothing is sent, the text is never kept or logged, and a screenshot with no product in it is
// an ordinary photo.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'add_flow.dart' show reviewPiece;
import 'closet_store.dart' show keepPhoto;
import 'cutout.dart' show kMaskSide;
import 'cutout_io.dart' show pixelsOf;
import 'garment.dart';
import 'link_flow.dart' show keepStorePicture;
import 'shop.dart';
import 'shot.dart';

const _vision = MethodChannel('closet/vision');

/// Why no text was read: the phone's reader is being fetched by Google Play, or this phone has none.
enum NoText { fetching, missing }

/// The lines of text in [image], read on the phone.
Future<(List<ShotLine>, NoText?)> textIn(ui.Image image) async {
  if (kIsWeb) return (const <ShotLine>[], NoText.missing);
  try {
    final p = await pixelsOf(image);
    final out = await _vision.invokeMethod<Object>('text', {'rgba': p.rgba, 'w': p.w, 'h': p.h});
    if (out is! List) return (const <ShotLine>[], out == 'fetching' ? NoText.fetching : NoText.missing);
    return (
      [
        for (final l in out)
          if (l case [final String t, final int x0, final int y0, final int x1, final int y1])
            (text: t, box: Rect.fromLTRB(x0.toDouble(), y0.toDouble(), x1.toDouble(), y1.toDouble())),
      ],
      null
    );
  } catch (_) {
    return (const <ShotLine>[], NoText.missing); // not Android, or it failed
  }
}

/// What a screenshot gave: the product's picture ([read] null: an ordinary photo), or only its [link].
typedef Shot = ({String? photo, ShotRead? read, Uri? link});

/// Reads the screenshot shared ([picture], and [page] larger), or one chosen now. [engine]: a product link in it that
/// Ambara may read is all that is taken (null: links aren't looked for). null: the owner left it.
Future<Shot?> readShotFrom(BuildContext context, {ShopEngine? engine, Uint8List? picture, Uint8List? page}) async {
  final shared = picture != null, messenger = ScaffoldMessenger.of(context);
  try {
    if (!shared) {
      // the picker's own temporary copy: an order's page doesn't belong among the owner's photos
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1440, maxHeight: 3200, imageQuality: 90);
      picture = await x?.readAsBytes();
      if (x != null && !kIsWeb) File(x.path).delete().ignore();
    }
    if (picture == null || !context.mounted) return null;
    return await Navigator.of(context).push<Shot>(MaterialPageRoute(
        fullscreenDialog: true, builder: (_) => ShotPage(picture: picture!, page: page ?? picture, engine: engine, shared: shared)));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not get the photo: $e')));
    return null;
  }
}

/// A piece from a screenshot: the one shared, or one chosen now. [fromLink]: a readable product link in it goes there.
Future<(String, RailGarment)?> addFromShot(BuildContext context,
    {required ShopEngine engine,
    required String category,
    required Future<(String, RailGarment)?> Function(Uri link) fromLink,
    Uint8List? picture,
    Uint8List? page,
    VoidCallback? onLiftHint}) async {
  final shot = await readShotFrom(context, engine: engine, picture: picture, page: page);
  if (shot == null || !context.mounted) return null;
  if (shot.link case final u?) return fromLink(u);
  final r = shot.read, photo = shot.photo!;
  return reviewPiece(
    context,
    category: slotOf(r?.look.type) ?? category,
    photo: photo,
    draft: r == null
        ? null
        : RailGarment(
            id: '',
            name: r.name,
            image: photo,
            description: r.store == null ? 'From a screenshot' : 'From ${r.store}',
            details: [
              if (r.brand != null) 'Brand ${r.brand}',
              if (r.size != null) 'Size ${r.size}',
              if (r.price != null) 'Paid ${rupees(r.price!)}${r.store == null ? '' : ' at ${r.store}'}',
            ],
            type: r.look.type,
            colour: r.look.colour,
            pattern: r.look.pattern,
            fit: r.fit,
          ),
    onLiftHint: onLiftHint,
  );
}

/// [r] as a product's page would have told it, for a link whose page couldn't be read (link_flow.dart).
Imported asImported(ShotRead r) => Imported(
    store: '',
    name: r.name,
    link: '',
    brand: r.brand,
    type: r.look.type,
    colour: r.look.colour,
    pattern: r.look.pattern,
    fit: r.fit,
    price: r.price,
    sizes: [if (r.size != null) r.size!]);

/// "Reading the screenshot": leaves with what it gave, or says why it can't be read.
class ShotPage extends StatefulWidget {
  const ShotPage({super.key, required this.picture, required this.page, this.engine, this.shared = false});

  /// The photo if it is an ordinary one; the same, larger, to read.
  final Uint8List picture, page;
  final ShopEngine? engine;

  /// It came from the share menu, so it may well be an ordinary photo: one not shaped like a screen is never held up here.
  final bool shared;

  @override
  State<ShotPage> createState() => _ShotPageState();
}

class _ShotPageState extends State<ShotPage> {
  NoText? _why;

  /// As tall as a phone's screen: most likely a screenshot, and an order's shows the address.
  var _screen = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _leave(Shot s) async {
    // not when the owner went back while it was being read: that would take the page below
    if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop(s);
  }

  Future<void> _read() async {
    if (_why != null) setState(() => _why = null);
    try {
      final codec = await ui.instantiateImageCodec(widget.page), image = (await codec.getNextFrame()).image;
      codec.dispose();
      _screen = image.height > image.width * 1.9;
      final (lines, why) = await textIn(image);
      if (!mounted) return;
      if (why != null) {
        image.dispose();
        if (widget.shared && !_screen) return await _photo();
        return setState(() => _why = why);
      }
      final engine = widget.engine, link = engine == null ? null : linkInShot(lines);
      if (link != null && engine!.reads(linkTo(link))) return await _leave((photo: null, read: null, link: link));
      final r = readShot(lines);
      if (r == null) return await _photo();
      final path = await _picture(image, lines, r);
      await _leave((photo: path, read: r, link: null));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open that picture: $e')));
      Navigator.of(context).pop();
    }
  }

  /// No product in it: as any photo. What may be an order goes with the stores' pictures, never among "How it looks".
  Future<void> _photo() async {
    final b = widget.picture;
    await _leave((photo: await keepPhoto(b, _ext(b), folder: _screen || _why != null ? 'store' : 'photos'), read: null, link: null));
  }

  static String _ext(Uint8List b) => b.firstOrNull == 0x89 ? '.png' : b.firstOrNull == 0xFF ? '.jpg' : '.webp';

  /// The product's picture out of the screenshot, kept with the stores' pictures (store/).
  // ponytail: where no picture is found the whole screenshot is kept for the owner to tap the piece in, address and all.
  Future<String> _picture(ui.Image image, List<ShotLine> lines, ShotRead r) async {
    final w = image.width, h = image.height;
    Rect part(Rect b) => Rect.fromLTRB(b.left / w, b.top / h, b.right / w, b.bottom / h);
    final k = kMaskSide / (h > w ? h : w);
    final small = await _drawn(image, Offset.zero & Size(w.toDouble(), h.toDouble()), k), pix = await pixelsOf(small);
    small.dispose();
    final at = pictureIn(pix, [for (final l in lines) part(l.box)], part(r.at));
    if (at != null) {
      final cut = await _drawn(image, Rect.fromLTRB(at.left * w, at.top * h, at.right * w, at.bottom * h), 1);
      final png = await cut.toByteData(format: ui.ImageByteFormat.png);
      cut.dispose();
      final path = await keepStorePicture(png!.buffer.asUint8List());
      if (path != null) return path;
    }
    return keepPhoto(widget.page, _ext(widget.page), folder: 'store');
  }

  static Future<ui.Image> _drawn(ui.Image image, Rect from, double k) async {
    final recorder = ui.PictureRecorder(), to = Offset.zero & Size((from.width * k).roundToDouble(), (from.height * k).roundToDouble());
    Canvas(recorder).drawImageRect(image, from, to, Paint()..filterQuality = FilterQuality.medium);
    final picture = recorder.endRecording(), out = await picture.toImage(to.width.toInt(), to.height.toInt());
    picture.dispose();
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);
    final big = TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w600, color: cs.onSurface), why = _why;
    return Scaffold(
      appBar: AppBar(
          leading: const BackButton(),
          titleSpacing: 0,
          centerTitle: true,
          title: const Text('Screenshot', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(
                  height: 220,
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(14), child: Image.memory(widget.picture, fit: BoxFit.contain, semanticLabel: 'Your screenshot')),
                ),
                const SizedBox(height: 18),
                if (why == null) ...[
                  Semantics(
                    liveRegion: true,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.onSurface)),
                      const SizedBox(width: 10),
                      Flexible(child: Text('Reading the screenshot…', style: big.copyWith(fontSize: 15))),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Text('On your phone. Nothing is sent, and its text isn’t kept.', textAlign: TextAlign.center, style: small),
                ] else ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(why == NoText.fetching ? 'The text reader is on its way.' : 'This phone has no text reader.',
                        textAlign: TextAlign.center, style: big),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    why == NoText.fetching
                        ? 'Google Play is fetching it, once, for about a minute on Wi-Fi. Then try again.'
                        : 'Reading text needs Google Play services. You can still cut the piece out and fill in the rest yourself.',
                    textAlign: TextAlign.center,
                    style: small,
                  ),
                  const SizedBox(height: 18),
                  Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
                    if (why == NoText.fetching)
                      FilledButton(
                        onPressed: _read,
                        style: FilledButton.styleFrom(
                            backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
                        child: const Text('Try again'),
                      ),
                    OutlinedButton(
                      onPressed: _photo,
                      style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 48), shape: const StadiumBorder()),
                      child: const Text('Go on without it'),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
