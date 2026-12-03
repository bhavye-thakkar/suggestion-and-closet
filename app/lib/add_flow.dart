// "Add a piece" with a photo: a few tips, then a photo from the camera or the gallery, its background cut
// away on the phone ("Making your cut-out"), and a review: what kind of piece, its colour, pattern and fit
// (read from the photo), the occasions it is for, then Save. No photo? One of the drawings (add_piece.dart).
// The same review edits a piece later, and cuts its photo out again.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'add_piece.dart';
import 'catalog.dart';
import 'closet_store.dart';
import 'files.dart' show pastedPicture;
import 'cutout.dart';
import 'cutout_io.dart';
import 'garment.dart';
import 'nav.dart';
import 'outfit.dart';
import 'studio.dart';
import 'stylist.dart';

const kFits = ['Fitted', 'Regular', 'Relaxed', 'Oversized'];

/// The big word behind a piece being reviewed.
const kCategoryWords = {kTop: 'TOPS', kBottom: 'BOTTOMS', kSocks: 'SOCKS', kShoes: 'SHOES', kWatch: 'WATCHES'};

/// "Navy shirt", "Red checked shirt", "Printed T-shirt".
String autoName(String? colour, String? pattern, String? type) {
  final kind = (type ?? 'Piece');
  final what = kind == 'T-shirt' ? kind : kind.toLowerCase();
  final look = pattern == null || pattern == 'Solid' ? '' : '${pattern.toLowerCase()} ';
  if (colour == null || colour == 'Multicolour') return look.isEmpty ? kind : '${look[0].toUpperCase()}${look.substring(1)}$what';
  return '$colour $look$what';
}

/// Adds a piece: the tips sheet, then a photo and its review, or a drawing. Returns it with its category.
/// [onLiftHint]: as PieceReview's. [fromLink]: "Paste a link" (link_flow.dart), and [fromShot]: "Read an order
/// screenshot" (shot_flow.dart); null while Shopping is off.
Future<(String, RailGarment)?> addPiece(BuildContext context,
    {required String category,
    Set<String> worn = const {},
    VoidCallback? onLiftHint,
    Future<(String, RailGarment)?> Function()? fromLink,
    Future<(String, RailGarment)?> Function()? fromShot}) async {
  final how = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => BackSheet(child: AddSheet(link: fromLink != null)),
  );
  if (how == null || !context.mounted) return null;
  if (how == 'link') return fromLink!();
  if (how == 'shot') return fromShot!();
  if (how == 'drawing') return askForPiece(context, category: category, worn: worn);
  final messenger = ScaffoldMessenger.of(context);
  String? path;
  try {
    if (how == 'paste') {
      final bytes = await pastedPicture();
      if (bytes == null || bytes.length < 8) {
        messenger.showSnackBar(const SnackBar(content: Text('Nothing to paste yet: copy a piece first.')));
        return null;
      }
      // PNG keeps a cut-out's clear background; JPEG and WebP as they come
      final ext = bytes[0] == 0x89 ? '.png' : bytes[0] == 0xFF ? '.jpg' : '.webp';
      path = await keepPhoto(bytes, ext);
    } else {
      path = await pickPhoto(how == 'camera' ? ImageSource.camera : ImageSource.gallery);
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not get the photo: $e')));
    return null;
  }
  if (path == null || !context.mounted) return null;
  return reviewPiece(context, category: category, photo: path, onLiftHint: onLiftHint);
}

/// The review page for a new photo, or to edit [piece] (and cut its [photo] out again). [draft], [views]: as PieceReview's.
Future<(String, RailGarment)?> reviewPiece(BuildContext context,
        {required String category, String? photo, RailGarment? piece, RailGarment? draft, Map<Face, String> views = const {}, bool auto = false, VoidCallback? onLiftHint}) =>
    Navigator.of(context).push<(String, RailGarment)>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PieceReview(category: category, photo: photo, piece: piece, draft: draft, views: views, auto: auto, onLiftHint: onLiftHint)));

// ---- tips ----------------------------------------------------------------------------------------

/// The first page of "Add a piece": what makes a good photo, and where to get one.
class AddSheet extends StatelessWidget {
  const AddSheet({super.key, this.link = false});

  /// Offers "Paste a link" and "Read an order screenshot" (while Shopping is on).
  final bool link;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Add a piece', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: cs.onSurface)),
        const SizedBox(height: 4),
        Text('One piece, all of it in the photo, in good light.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: cs.onSurfaceVariant)),
        const SizedBox(height: 16),
        const TipGrid(),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop('gallery'),
          icon: const Icon(Icons.photo_library_outlined, size: 20),
          label: const Text('Choose a photo'),
          style: FilledButton.styleFrom(
              backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).pop('camera'),
          icon: const Icon(Icons.photo_camera_outlined, size: 20),
          label: const Text('Take a photo'),
          style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).pop('paste'),
          icon: const Icon(Icons.content_paste_rounded, size: 20),
          label: const Text('Paste a cut-out'),
          style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
        ),
        const SizedBox(height: 6),
        Text('Copied a piece out of a photo (touch and hold it in your gallery, Copy)? Paste it here.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        if (link) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop('link'),
            icon: const Icon(Icons.link_rounded, size: 20),
            label: const Text('Paste a link'),
            style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
          ),
          const SizedBox(height: 6),
          Text('Bought it online? Copy the product’s link in the store, then tap here.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).pop('shot'),
            icon: const Icon(Icons.screenshot_outlined, size: 20),
            label: const Text('Read an order screenshot'),
            style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
          ),
        ],
        const SizedBox(height: 4),
        TextButton(
          onPressed: () => Navigator.of(context).pop('drawing'),
          style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant, minimumSize: const Size.fromHeight(44)),
          child: const Text('No photo? Pick a drawing'),
        ),
      ]),
    );
  }
}

/// Four example photos: two good, one we can fix, one to retake.
class TipGrid extends StatelessWidget {
  const TipGrid({super.key, this.only});

  /// Show just these tips (by index), as the first-run pages do.
  final List<int>? only;

  static const tips = [
    ('flat', 'Lay it flat', 'Floor or bed'),
    ('worn', 'Wear it', 'Mirror, one hand'),
    ('busy', 'Busy room', 'We cut it out'),
    ('hidden', 'Half hidden', 'Arms in the way'),
  ];

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final i in only ?? const [0, 1, 2, 3]) tips[i]
    ];
    return LayoutBuilder(builder: (context, box) {
      final cols = shown.length == 1 ? 1 : 2, gap = 10.0;
      final w = math.min(180.0, (box.maxWidth - gap * (cols - 1)) / cols);
      return Center(
        child: Wrap(spacing: gap, runSpacing: 12, children: [
          for (final (kind, title, note) in shown) SizedBox(width: w, child: TipTile(kind: kind, title: title, note: note)),
        ]),
      );
    });
  }
}

/// One example photo, drawn from the closet's own pictures, with a tick, a cross or a sparkle on it.
class TipTile extends StatelessWidget {
  const TipTile({super.key, required this.kind, required this.title, required this.note});

  final String kind, title, note;

  static final _tee = railItems.first,
      _look = {
        kTop: railItems.first,
        kBottom: bottomItems[1],
        kWatch: watchItems[1],
        kSocks: sockItems[0],
        kShoes: shoeItems[0],
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (badge, colour) = switch (kind) {
      'busy' => (Icons.auto_awesome_rounded, const Color(0xFFF08A24)),
      'hidden' => (Icons.close_rounded, const Color(0xFFE5484D)),
      _ => (Icons.check_rounded, const Color(0xFF111113)),
    };
    final tee = Image(image: imageOf(wornImage(_tee.image)), fit: BoxFit.contain);
    final scene = switch (kind) {
      'flat' => Stack(fit: StackFit.expand, children: [const CustomPaint(painter: _Floor()), Padding(padding: const EdgeInsets.all(14), child: tee)]),
      'worn' => Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: Color(0xFFEDEBE6)),
          Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 4), child: OutfitFigure(look: _look)),
        ]),
      'busy' => Stack(fit: StackFit.expand, children: [const CustomPaint(painter: _Clutter()), Padding(padding: const EdgeInsets.all(16), child: tee)]),
      _ => Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: Color(0xFFE3E1DC)),
          Padding(padding: const EdgeInsets.all(14), child: tee),
          const CustomPaint(painter: _Arm()),
        ]),
    };
    return Semantics(
      label: '$title: $note',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
          aspectRatio: 0.82,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(fit: StackFit.expand, children: [
              scene,
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: kind == 'flat' || kind == 'worn' ? Colors.white : colour,
                      border: Border.all(color: Colors.white, width: 1.5)),
                  child: Icon(badge, size: 16, color: kind == 'flat' || kind == 'worn' ? colour : Colors.white),
                ),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 6),
        Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cs.onSurface)),
        Text(note, style: TextStyle(fontSize: 12, color: kind == 'hidden' ? const Color(0xFFE5484D) : cs.onSurfaceVariant)),
      ]),
    );
  }
}

/// Warm floorboards.
class _Floor extends CustomPainter {
  const _Floor();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..shader = const LinearGradient(colors: [Color(0xFFC89B6A), Color(0xFFB3824F)]).createShader(Offset.zero & size));
    final line = Paint()
      ..color = const Color(0x22000000)
      ..strokeWidth = 1;
    for (var y = size.height / 5; y < size.height; y += size.height / 5) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(_Floor oldDelegate) => false;
}

/// An unmade bed and a lamp: what the cut-out takes away.
class _Clutter extends CustomPainter {
  const _Clutter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF6F6A60));
    final rnd = math.Random(7);
    const colours = [Color(0xFF8B8375), Color(0xFF59544B), Color(0xFFA79D8C), Color(0xFF7D5A44), Color(0xFFD9B46A)];
    for (var i = 0; i < 16; i++) {
      final c = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
      canvas.drawOval(Rect.fromCenter(center: c, width: size.width * (0.2 + rnd.nextDouble() * 0.5), height: size.height * (0.08 + rnd.nextDouble() * 0.2)),
          Paint()..color = colours[i % colours.length].withValues(alpha: 0.85));
    }
  }

  @override
  bool shouldRepaint(_Clutter oldDelegate) => false;
}

/// An arm across the piece.
class _Arm extends CustomPainter {
  const _Arm();
  @override
  void paint(Canvas canvas, Size size) {
    final arm = Paint()
      ..color = const Color(0xFFC99A7A)
      ..strokeWidth = size.width * 0.16
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(-size.width * 0.1, size.height * 0.75), Offset(size.width * 0.62, size.height * 0.42), arm);
    canvas.drawLine(Offset(size.width * 1.1, size.height * 0.8), Offset(size.width * 0.45, size.height * 0.5), arm);
  }

  @override
  bool shouldRepaint(_Arm oldDelegate) => false;
}

// ---- review --------------------------------------------------------------------------------------

class PieceReview extends StatefulWidget {
  const PieceReview({super.key, required this.category, this.photo, this.piece, this.draft, this.views = const {}, this.auto = false, this.onLiftHint});

  final String category;

  /// The photo to cut out; null keeps the piece's picture as it is.
  final String? photo;

  /// The piece being edited; null for a new one.
  final RailGarment? piece;

  /// What is known of a new piece already (its link was read): its name, type, details, link and status; its picture is
  /// still [photo].
  final RailGarment? draft;

  /// Photos of a new piece's back and side: cut out with the front's crop, so the three keep one scale.
  final Map<Face, String> views;

  /// It saves itself once its cut-out is made (a piece just bought); one that didn't come away is left to the owner.
  final bool auto;

  /// Given until the touch-and-hold line was shown once: shows it, and is called when it is on the screen.
  final VoidCallback? onLiftHint;

  @override
  State<PieceReview> createState() => _PieceReviewState();
}

class _PieceReviewState extends State<PieceReview> with SingleTickerProviderStateMixin {
  late String _category = widget.category;
  late String? _photo = widget.photo;
  final _name = TextEditingController();
  bool _named = false; // typed by the owner: no longer follows the chips
  String? _type, _colour, _pattern, _fit;
  bool _colourSet = false, _patternSet = false; // chosen by the owner: no longer read from the photo
  late final RailGarment? _known = widget.piece ?? widget.draft;
  late final Set<String> _tags = {...?_known?.tags};
  late final List<String> _occasions = [...kOccasions, ...?_known?.tags.where((t) => !kOccasions.contains(t))];
  late final List<String> _details = [...?_known?.details];

  // the back and side photos of a new piece, as cut out ([m] null: it didn't come away from its background)
  final _sides = <Face, ({ui.Image? full, Mask? m, int w, int h, Classes? cls, bool mirror})>{};
  Future<void> _sidesRead = Future.value();

  // the cut-out
  Pix? _small;
  ui.Image? _full;
  final _maskImg = ValueNotifier<ui.Image?>(null); // the mask's picture: a new one repaints the preview alone
  Mask? _mask, _first;

  // a top or a bottom in the closet's own studio look (studio.dart), or its photo as it is
  bool _asPhoto = false;
  Uint8List? _looks; // how it will hang (null: the closet has nothing like it)
  (String, Mask)? _lookOf; // the template and the shape that shows, or is being made
  Timer? _lookSoon;
  final _history = <Mask>[];
  bool _making = false, _saving = false, _found = true;
  int _exposure = 100; // how much a dim photo is brightened, in hundredths
  Classes? _cls; // what the clothes model saw (null: colours alone)
  Mask? _subject; // the object model's mask, for a photo with no person (null: none)
  int _step = 0;
  Timer? _ticker;
  String _tool = 'tap';
  Mask? _stroke; // a brush stroke's own copy of the mask, brushed in place while the finger is down
  int _tapNo = 0, _readNo = 0; // the latest tap and read: an older answer, or one an edit overtook, is dropped
  bool _drawing = false, _dirty = false, _soft = true; // the mask's picture: one in the making at a time

  // touch and hold (ADR-31): the thing under the finger comes up out of the photo and becomes the cut-out
  late final AnimationController _up; // how far it is up
  _Glow? _glow; // its soft outline
  final _touched = ValueNotifier(false); // a finger rests on the preview: the whole photo shows faintly, to aim at
  bool _held = false; // it came up and the finger is still down
  (int, int)? _looking; // where the models are looking
  Offset? _early; // held while the photo was still being cut out: there, in fractions of the photo
  late final bool _hint = widget.onLiftHint != null; // for as long as this page is open, so nothing on it moves

  static const _steps = ['Finding the clothes', 'Lifting it off the background', 'Tidying the edges'];

  @override
  void initState() {
    super.initState();
    _up = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 260),
      animationBehavior: AnimationBehavior.preserve, // with animations off only the outline fades; the piece stays its size
    );
    final g = widget.piece;
    if (g != null) {
      _name.text = g.name;
      _named = true;
      _type = g.type;
      _colour = g.colour;
      _pattern = g.pattern;
      _fit = g.fit;
      _colourSet = _patternSet = g.colour != null;
    } else {
      final d = widget.draft;
      _name.text = d?.name ?? '';
      _named = _name.text.isNotEmpty;
      _type = d?.type ?? kTypes[_category]?.first;
      _colour = d?.colour;
      _pattern = d?.pattern;
      _fit = _category == kTop || _category == kBottom ? d?.fit : null;
      _colourSet = _colour != null;
      _patternSet = _pattern != null;
    }
    if (widget.photo != null) {
      _making = true;
      // the models look at one photo at a time: the front first
      _sidesRead = _start(widget.photo!).then((_) => _readSides());
    }
  }

  /// The back and the side: cut out by the first look alone (a tap changes only the front).
  Future<void> _readSides() async {
    for (final MapEntry(key: face, value: url) in widget.views.entries) {
      if (!mounted || widget.piece != null) return;
      try {
        final small = await decodePhoto(url, side: kMaskSide), pix = await pixelsOf(small);
        small.dispose();
        final look = await firstLook(pix, aim: aimFor(_category)), full = await decodePhoto(url, side: 1400);
        if (!mounted) return full.dispose();
        final area = maskArea(look.mask), ok = look.found && area > 0 && area < pix.w * pix.h;
        setState(() => _sides[face] =
            (full: full, m: ok ? look.mask : null, w: pix.w, h: pix.h, cls: look.classes, mirror: face == Face.side && facesRight(look.classes, pix.w)));
      } catch (_) {
        if (mounted) setState(() => _sides[face] = (full: null, m: null, w: 0, h: 0, cls: null, mirror: false)); // an unreadable photo
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _lookSoon?.cancel();
    _name.dispose();
    _up.dispose();
    _touched.dispose();
    _glow?.image.dispose();
    _full?.dispose();
    for (final s in _sides.values) {
      s.full?.dispose();
    }
    _maskImg.value?.dispose();
    _maskImg.dispose();
    super.dispose();
  }

  Future<void> _start(String photo) async {
    final began = DateTime.now();
    _early = null;
    _ticker =Timer.periodic(const Duration(milliseconds: 650), (_) {
      if (mounted && _step < _steps.length - 1) setState(() => _step++);
    });
    try {
      final small = await decodePhoto(photo, side: kMaskSide);
      final pix = await pixelsOf(small);
      small.dispose();
      final full = await decodePhoto(photo, side: 1400);
      final look = await firstLook(pix, aim: aimFor(widget.category));
      // long enough to see it happen, never longer than the work
      final rest = 1200 - DateTime.now().difference(began).inMilliseconds;
      if (rest > 0) await Future<void>.delayed(Duration(milliseconds: rest));
      if (!mounted) {
        full.dispose();
        return;
      }
      _small = pix;
      _full = full;
      _first = look.mask;
      _found = look.found;
      _exposure = look.exposure;
      _cls = look.classes;
      _subject = look.subject;
      if (!_colourSet) _colour = look.colour;
      if (!_patternSet) _pattern = look.pattern;
      _mask = look.mask;
      // likelier than the first in the list, a shirt
      if (_category == kTop && _known?.type == null && shortSleeves(look.mask, pix.w, pix.h, look.classes)) _type = 'T-shirt';
      // the preview's picture before the review shows, so nothing on the page moves when it lands
      final img = await maskImage(look.mask, pix.w, pix.h);
      if (!mounted) return img.dispose();
      _show(img);
      if (widget.auto && _found && _early == null) {
        _rename();
        unawaited(_save()); // it waits for the sides, which wait for this
        return;
      }
      setState(() => _making = false);
      _rename();
      widget.onLiftHint?.call();
      if (_early case final at?) _lift(((at.dx * pix.w).floor().clamp(0, pix.w - 1), (at.dy * pix.h).floor().clamp(0, pix.h - 1)));
    } catch (e) {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent != true) return; // left already
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not read that photo: $e')));
      if (widget.piece == null) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _making = false; // editing: keep what was changed, without the photo
          _photo = null;
        });
      }
    } finally {
      _ticker?.cancel();
    }
  }

  /// The piece takes the shape [m] (a tap, a lift, Undo, Start again); [record]: the shape before goes to Undo;
  /// [drawn]: its picture, when that is made already.
  void _setMask(Mask m, {bool record = true, ui.Image? drawn}) {
    if (record && _mask != null) _history.add(_mask!);
    _tapNo++; // a tap still being worked out is overtaken
    _up.value = 0; // a lifted piece's outline was the old shape's
    setState(() => _mask = m); // Undo and Start again follow
    _lookAgain();
    if (drawn != null) _show(drawn);
    if (drawn == null || _drawing) _draw(); // (a picture in the making is an older shape's)
  }

  /// Shows [_mask] in the preview: one picture in the making at a time, then again with the latest mask if it
  /// changed meanwhile, so brush moves never queue up. [soft] false: the hard edge, while a stroke goes on.
  Future<void> _draw({bool soft = true}) async {
    _dirty = true;
    _soft = soft;
    if (_drawing) return;
    _drawing = true;
    try {
      while (_dirty && mounted) {
        _dirty = false;
        final p = _small, m = _mask;
        if (p == null || m == null) break;
        final img = await maskImage(m, p.w, p.h, soft: _soft);
        if (!mounted) return img.dispose();
        _show(img);
      }
    } finally {
      _drawing = false;
    }
  }

  void _show(ui.Image img) {
    final old = _maskImg.value;
    _maskImg.value = img; // repaints the preview, nothing else
    if (old == null) {
      setState(() {}); // the preview appears
    } else {
      old.dispose();
    }
  }

  void _rename() {
    _lookAgain();
    if (_named) return;
    _name.text = autoName(_colour, _pattern, _type);
  }

  /// The piece as the studio needs it: a top or a bottom, its background away; null: its photo it is. When nobody looks before it
  /// hangs, only if the clothes model ran: the colours alone can take a face for the piece.
  Shot? get _shot {
    final p = _small, m = _mask, full = _full;
    if (p == null || m == null || full == null || (_category != kTop && _category != kBottom)) return null;
    if (widget.auto && _making && _cls == null && alreadyCut(p) == null) return null;
    final area = maskArea(m);
    return area == 0 || area == m.length ? null : (full: full, m: m, w: p.w, h: p.h, cls: _cls);
  }

  /// How the piece will hang, once its shape, type or name has rested a moment (not on every dab of a brush).
  void _lookAgain() {
    _lookSoon?.cancel();
    _lookSoon = Timer(const Duration(milliseconds: 300), () async {
      final shot = _shot, name = _name.text, cut = shot == null ? null : templateFor(_type, name, shot, _fit);
      if (cut == null) {
        _lookOf = null;
        if (_looks != null) setState(() => _looks = null);
        return;
      }
      if (_lookOf?.$1 == cut && identical(_lookOf?.$2, shot!.m)) return;
      final of = _lookOf = (cut, shot!.m);
      final made = await studioPngs(_type, name, shot, fit: _fit, exposure: _exposure, faces: const [Face.front]).then<Uint8List?>((v) => v?.first, onError: (_) => null);
      if (mounted && _lookOf?.$1 == of.$1 && identical(_lookOf?.$2, of.$2)) setState(() => _looks = made);
    });
  }

  /// After the piece changed shape: its colour and pattern again (read in a background isolate), unless the
  /// owner chose them.
  Future<void> _readAgain() async {
    final p = _small, m = _mask;
    if (p == null || m == null) return;
    final no = ++_readNo;
    final read = await readLook(p, m);
    if (mounted && no == _readNo && read != null) _took(read);
  }

  void _took(({String colour, String pattern}) read) {
    setState(() {
      if (!_colourSet) _colour = read.colour;
      if (!_patternSet) _pattern = read.pattern;
    });
    _rename();
  }

  /// A point on the preview, in the mask's own pixels.
  (int, int)? _at(Offset local, Rect shown) {
    final p = _small;
    if (p == null || !shown.contains(local)) return null;
    final x = ((local.dx - shown.left) / shown.width * p.w).floor().clamp(0, p.w - 1);
    final y = ((local.dy - shown.top) / shown.height * p.h).floor().clamp(0, p.h - 1);
    return (x, y);
  }

  /// Keeps only the piece under the finger: the cut-out is worked out again in a background isolate, so the
  /// screen keeps moving meanwhile; a newer tap, or an edit made meanwhile, wins over its answer.
  Future<void> _tap(Offset local, Rect shown) async {
    final at = _at(local, shown), p = _small;
    if (at == null || p == null) return;
    HapticFeedback.selectionClick();
    final no = ++_tapNo;
    final (mask, read) = await tapLook(p, at.$1, at.$2, _cls, _subject);
    if (!mounted || no != _tapNo) return;
    _setMask(mask);
    _readNo++; // this read is the latest: drop one still running
    if (read != null) _took(read);
  }

  /// Touch and hold: what a model sees at [at] (the mask's own pixels) comes up with a soft outline and becomes the
  /// cut-out, by the tap's own path (liftLook); Undo takes it back. Where no model sees anything, nothing changes.
  Future<void> _lift((int, int) at) async {
    final p = _small;
    if (p == null) return;
    final no = ++_tapNo;
    setState(() => _looking = at);
    final got = await liftLook(p, at.$1, at.$2, _cls, _subject);
    if (!mounted) return;
    if (_looking == at) setState(() => _looking = null);
    if (no != _tapNo) return; // a newer touch or an edit wins, as over a tap
    if (got == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Nothing found there. Your cut-out hasn’t changed.')));
      return;
    }
    final (mask, read) = got;
    final drawn = await maskImage(mask, p.w, p.h);
    if (!mounted || no != _tapNo) return drawn.dispose();
    final (x0, y0, x1, y1) = maskBox(mask, p.w, p.h) ?? (0, 0, p.w, p.h);
    final old = _glow;
    _glow = (
      image: glowOf(drawn, Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55)),
      middle: Offset((x0 + x1) / 2 / p.w, (y0 + y1) / 2 / p.h),
    );
    _setMask(mask, drawn: drawn);
    old?.image.dispose();
    _readNo++; // this read is the latest: drop one still running
    if (read != null) _took(read);
    HapticFeedback.mediumImpact();
    _up.forward(from: 0).then((_) {
      if (mounted && !_held) _up.reverse(); // the finger left meanwhile
    });
  }

  /// The finger leaves the preview: a lifted piece settles back, cut out.
  void _let() {
    _held = false;
    _touched.value = false;
    if (_up.isCompleted) _up.reverse();
  }

  /// A brush stroke begins: the mask it starts from goes to Undo, and the stroke brushes its own copy.
  void _strokeStart() {
    final m = _mask;
    if (m == null) return;
    _history.add(m);
    _tapNo++;
    setState(() => _mask = _stroke = Uint8List.fromList(m)); // Undo waits for the stroke to end
  }

  void _brush(Offset local, Rect shown) {
    final at = _at(local, shown), p = _small, m = _stroke;
    if (at == null || p == null || m == null || !identical(m, _mask)) return; // Start again took over meanwhile
    brush(m, p.w, p.h, at.$1, at.$2, math.max(3, math.max(p.w, p.h) ~/ 28), _tool == 'keep');
    _draw(soft: false);
  }

  /// The finger lifts: the soft edge once, and the colour and pattern again.
  void _strokeEnd() {
    if (_stroke == null) return;
    setState(() => _stroke = null);
    _lookAgain();
    _draw();
    _readAgain();
  }

  Future<void> _save() async {
    final name = _name.text.trim().isEmpty ? autoName(_colour, _pattern, _type) : _name.text.trim();
    setState(() => _saving = true);
    try {
      await _sidesRead;
      final g = widget.piece, photo = _photo, p = _small, m = _mask, full = _full;
      var image = g?.image ?? photo!, cut = g?.cutout ?? false;
      String? original = g?.original;
      // a piece with a link keeps its other views when its front is cut out again (they were cut out too)
      // ponytail: the new front is cropped by itself then, so its scale can differ a little from theirs
      final wasCut = g != null && g.cutout && g.link != null;
      var back = g?.backImage, side = g?.sideImage, studioMade = false;
      if (photo != null && p != null && m != null && full != null) {
        if (maskArea(m) < p.w * p.h && maskArea(m) > 0) {
          // one crop for every view, in fractions of the photo
          // ponytail: that keeps their scale only where a store's photos share one shape, as each store's do
          final others = {for (final e in _sides.entries) if (e.value.m != null) e.key: e.value};
          var crop = cropOf(m, p.w, p.h);
          for (final s in others.values) {
            crop = crop.expandToInclude(cropOf(s.m!, s.w, s.h));
          }
          final shot = _asPhoto ? null : _shot, itsBack = others[Face.back];
          final made = shot == null
              ? null
              : await studioPngs(_type, name, shot,
                  fit: _fit,
                  exposure: _exposure,
                  back: itsBack == null ? null : (full: itsBack.full!, m: itsBack.m!, w: itsBack.w, h: itsBack.h, cls: itsBack.cls));
          if (made != null) {
            [image, back, side] = [for (final png in made) await keepCutout(png)];
            studioMade = true;
          } else {
            image = await keepCutout(await cutoutPng(full, m, p.w, p.h, exposure: _exposure, crop: crop));
          }
          if (g == null && made == null) {
            for (final MapEntry(key: face, value: s) in others.entries) {
              final png = await cutoutPng(s.full!, s.m!, s.w, s.h, exposure: _exposure, crop: crop, mirror: s.mirror);
              final url = await keepCutout(png);
              face == Face.back ? back = url : side = url;
            }
          }
          cut = true;
          original = photo;
        } else {
          image = photo; // nothing taken away: the plain photo
          if (g == null) back = widget.views[Face.back]; // and a plain back; no side: the body needs its shape
          cut = false;
        }
      }
      final sameLook = g == null || image == g.image || studioMade || (cut && wasCut);
      final out = RailGarment(
        id: g?.id ?? 'mine-${DateTime.now().microsecondsSinceEpoch}',
        name: name,
        image: image,
        backImage: sameLook ? back : null,
        sideImage: sameLook ? side : null,
        description: _known?.description,
        tag: g?.tag,
        details: _details,
        type: _type,
        colour: _colour,
        pattern: _pattern,
        fit: _fit,
        tags: [
          for (final t in _occasions)
            if (_tags.contains(t)) t
        ],
        status: _known?.status,
        cutout: cut,
        original: original,
        link: _known?.link,
      );
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) return Navigator.of(context).pop((_category, out));
      setState(() => _saving = _making = false); // left while it saved: a pop would take the page below
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = _making = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save the piece: $e')));
    }
  }

  /// A line of text from the owner; null when left or empty.
  Future<String?> _askLine(String title, {String first = '', String? hint, int most = 30, required String yes}) async {
    var typed = first; // (a controller let go of here would still be drawn while the dialog closes)
    final said = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: first,
          autofocus: true,
          maxLength: most,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: hint),
          onChanged: (v) => typed = v,
          onFieldSubmitted: (v) => Navigator.of(context).pop(v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.of(context).pop(typed), child: Text(yes)),
        ],
      ),
    );
    final t = said?.trim();
    return t == null || t.isEmpty || !mounted ? null : t;
  }

  Future<void> _editDetail(String d) async {
    final t = await _askLine('Change this', first: d, most: 60, yes: 'Change');
    if (t != null && _details.contains(d)) setState(() => _details[_details.indexOf(d)] = t);
  }

  Future<void> _addTag() async {
    final t = await _askLine('Add a tag', hint: 'e.g. Travel', yes: 'Add');
    if (t == null) return;
    setState(() {
      if (!_occasions.contains(t)) _occasions.add(t);
      _tags.add(t);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final editing = widget.piece != null;
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(_making ? 'Making your cut-out' : (editing ? 'Edit piece' : 'Review piece'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)), // a narrow phone has room for it between the two buttons
        titleSpacing: 0,
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(foregroundColor: cs.onSurface, backgroundColor: cs.onSurface.withValues(alpha: 0.07), shape: const StadiumBorder()),
              child: Text(_making ? 'Cancel' : (editing ? 'Cancel' : 'Discard')),
            ),
          ),
        ],
      ),
      body: SafeArea(top: false, child: _making ? _makingView(cs) : _review(cs)),
    );
  }

  Widget _makingView(ColorScheme cs) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360, maxWidth: 300),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                // held already: the thing there is lifted once the photo is read
                child: Builder(
                  builder: (context) => GestureDetector(
                    onLongPressStart: (d) {
                      final size = context.size!;
                      HapticFeedback.selectionClick();
                      setState(() => _early = Offset(d.localPosition.dx / size.width, d.localPosition.dy / size.height));
                    },
                    child: Stack(children: [
                      Image(image: imageOf(_photo!), fit: BoxFit.contain, color: Colors.black.withValues(alpha: 0.35), colorBlendMode: BlendMode.darken),
                      Positioned.fill(child: _Scan(colour: cs.surface)),
                      if (_early case final at?) Positioned.fill(child: CustomPaint(painter: _Here(at, cs.surface))),
                    ]),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Semantics(
              liveRegion: true,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.onSurface)),
                const SizedBox(width: 10),
                Flexible(child: Text(_steps[_step], style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface))),
              ]),
            ),
            const SizedBox(height: 6),
            Text('On your phone. Nothing is uploaded.', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
          ]),
        ),
      );

  Widget _review(ColorScheme cs) {
    final size = MediaQuery.sizeOf(context), editing = widget.piece != null;
    final word = kCategoryWords[_category] ?? 'PIECE';
    final previewH = math.min(420.0, math.max(220.0, size.height * 0.42));
    final canCut = _small != null && _full != null && _maskImg.value != null;

    Widget pill(String label, {Widget? lead, required List<String> options, required String? value, required ValueChanged<String> onPick}) =>
        PopupMenuButton<String>(
          tooltip: label,
          initialValue: value,
          onSelected: onPick,
          itemBuilder: (_) => [
            for (final o in options)
              PopupMenuItem(
                value: o,
                child: Row(children: [
                  if (kColours[o] case final c? when lead != null) ...[_Dot(Color(c)), const SizedBox(width: 10)],
                  Text(o),
                ]),
              ),
          ],
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), color: cs.onSurface.withValues(alpha: 0.07)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (lead != null) ...[lead, const SizedBox(width: 7)],
              Text(value ?? label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: value == null ? cs.onSurfaceVariant : cs.onSurface)),
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: cs.onSurfaceVariant),
            ]),
          ),
        );

    Widget tool(String id, IconData icon, String label) => ChoiceChip(
          avatar: Icon(icon, size: 17),
          label: Text(label),
          selected: _tool == id,
          showCheckmark: false,
          onSelected: (_) {
            _strokeEnd(); // a stroke cut short by changing tools still ends (Undo, the soft edge, the colour)
            _let(); // and so does a hold: its detector goes with the tool
            setState(() => _tool = id);
          },
        );

    final preview = SizedBox(
      height: previewH,
      child: Stack(children: [
        Positioned.fill(
          child: ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.contain,
              alignment: Alignment.topCenter,
              child: Text(word, textScaler: TextScaler.noScaling, style: headlineStyle.copyWith(color: cs.onSurface.withValues(alpha: 0.08))),
            ),
          ),
        ),
        Positioned.fill(
          child: canCut
              ? LayoutBuilder(builder: (context, box) {
                  final full = _full!;
                  final shown = _fitted(Size(full.width.toDouble(), full.height.toDouble()), box.biggest);
                  final tap = _tool == 'tap';
                  return Semantics(
                    label: 'The piece. Tap it to keep only it, touch and hold a piece in the photo to lift it, or brush to fix the edges.',
                    child: GestureDetector(
                      onTapDown: (_) => _touched.value = true, // (after a moment: a swipe that scrolls the page never gets here)
                      onTapCancel: () => _touched.value = false,
                      onTapUp: (d) {
                        _touched.value = false;
                        if (tap) {
                          _tap(d.localPosition, shown);
                          return;
                        }
                        _strokeStart(); // one dab: a stroke of its own
                        _brush(d.localPosition, shown);
                        _strokeEnd();
                      },
                      // a brush may rest before it moves: only the tap tool lifts
                      onLongPressStart: tap
                          ? (d) {
                              final at = _at(d.localPosition, shown);
                              if (at == null) return;
                              _touched.value = _held = true;
                              _lift(at);
                            }
                          : null,
                      onLongPressEnd: tap ? (_) => _let() : null,
                      onLongPressCancel: tap ? _let : null,
                      onPanStart: tap
                          ? null
                          : (d) {
                              _strokeStart();
                              _brush(d.localPosition, shown);
                            },
                      onPanUpdate: tap ? null : (d) => _brush(d.localPosition, shown),
                      onPanEnd: tap ? null : (_) => _strokeEnd(),
                      child: CustomPaint(
                        painter: _CutPainter(full, _maskImg, shown, !tap || !_found, _exposure, _touched, _up, _glow,
                            MediaQuery.disableAnimationsOf(context) ? 0 : 0.06),
                        size: Size.infinite,
                        child: switch (_looking) {
                          null => null,
                          final at => Stack(children: [
                              Positioned(
                                // round the finger, not under it
                                left: shown.left + (at.$1 + 0.5) / _small!.w * shown.width - 40,
                                top: shown.top + (at.$2 + 0.5) / _small!.h * shown.height - 40,
                                width: 80,
                                height: 80,
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: cs.onSurface, semanticsLabel: 'Looking there'),
                              ),
                            ]),
                        },
                      ),
                    ),
                  );
                })
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: widget.piece == null ? const SizedBox.shrink() : WornPhoto(widget.piece!),
                ),
        ),
      ]),
    );

    return ListView(
        // a brush stroke must not scroll the page away under the finger
        physics: _tool == 'tap' ? null : const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          preview,
          if (canCut) ...[
            const SizedBox(height: 8),
            if (_hint)
              Text('Touch and hold a piece in the photo to lift it.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cs.onSurface)),
            Text(
              _found ? 'Not quite? Tap the piece to keep only it, or brush the edges.' : 'Tap the piece to cut it out of the photo.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
            for (final face in widget.views.keys)
              Text(
                switch (_sides[face]) {
                  null => 'Cutting out its ${face.name}…',
                  (m: null, full: _, w: _, h: _, cls: _, mirror: _) => 'Its ${face.name} didn’t come away, so it is left out.',
                  _ => 'Its ${face.name} is cut out too, for the 360°.',
                },
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              ),
            const SizedBox(height: 8),
            // one line of tools, scrolled sideways on a narrow phone
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final chip in [
                  tool('tap', Icons.touch_app_outlined, 'Tap the piece'),
                  tool('erase', Icons.cleaning_services_outlined, 'Erase'),
                  tool('keep', Icons.brush_outlined, 'Restore'),
                  ActionChip(
                    avatar: const Icon(Icons.undo_rounded, size: 17),
                    label: const Text('Undo'),
                    onPressed: _history.isEmpty || _stroke != null
                        ? null
                        : () {
                            _setMask(_history.removeLast(), record: false);
                            _readAgain();
                          },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.restart_alt_rounded, size: 17),
                    label: const Text('Start again'),
                    onPressed: _first == null
                        ? null
                        : () {
                            _setMask(_first!);
                            _readAgain();
                          },
                  ),
                ])
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: chip),
              ]),
            ),
          ],
          if (!canCut && editing)
            if (photoOf(widget.piece!) case final again?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _photo = again;
                        _making = true;
                        _step = 0;
                      });
                      _start(again);
                    },
                    icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                    label: Text(widget.piece!.cutout ? 'Cut out the photo again' : 'Cut out the background'),
                    style: TextButton.styleFrom(foregroundColor: cs.onSurface),
                  ),
                ),
              ),
          const SizedBox(height: 18),
          TextField(
            controller: _name,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: cs.onSurface),
            decoration: const InputDecoration(border: InputBorder.none, hintText: 'Name it', isDense: true),
            onChanged: (_) {
              _named = true;
              _lookAgain(); // "full sleeve" counts
            },
          ),
          const SizedBox(height: 10),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            pill('Where it goes', options: [for (final c in railCategories) c.label], value: railCategories.firstWhere((c) => c.id == _category).label,
                onPick: (label) {
              setState(() {
                _category = railCategories.firstWhere((c) => c.label == label).id;
                if (!(kTypes[_category]?.contains(_type) ?? false)) _type = kTypes[_category]?.first;
                if (_category != kTop && _category != kBottom) _fit = null;
              });
              _rename();
            }),
            pill('Type', options: kTypes[_category] ?? const [], value: _type, onPick: (v) {
              setState(() => _type = v);
              _rename();
            }),
            pill('Colour',
                lead: _Dot(_colour == null ? Colors.transparent : Color(kColours[_colour] ?? 0xFF9E9E9E)),
                options: kColours.keys.toList(),
                value: _colour, onPick: (v) {
              setState(() {
                _colour = v;
                _colourSet = true;
              });
              _rename();
            }),
            pill('Pattern', options: kPatterns, value: _pattern, onPick: (v) {
              setState(() {
                _pattern = v;
                _patternSet = true;
              });
              _rename();
            }),
            if (_category == kTop || _category == kBottom) pill('Fit', options: kFits, value: _fit, onPick: (v) {
                setState(() => _fit = v);
                _lookAgain(); // how wide a bottom's legs are
              }),
          ]),
          if (_looks case final looks?) ...[
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(
                width: 64,
                height: 80,
                child: Image(
                    image: _asPhoto ? imageOf(_photo!) : MemoryImage(looks),
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    semanticLabel: _asPhoto ? 'Your photo' : 'How it will hang'),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Wrap(spacing: 8, runSpacing: 4, children: [
                  for (final (label, photo) in [('Like your other ${_category == kBottom ? 'bottoms' : 'tops'}', false), ('As in the photo', true)])
                    ChoiceChip(label: Text(label), selected: _asPhoto == photo, showCheckmark: false, onSelected: (_) => setState(() => _asPhoto = photo)),
                ]),
              ),
            ]),
          ],
          const SizedBox(height: 18),
          Text('Occasions', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            for (final t in _occasions)
              FilterChip(
                label: Text(t),
                selected: _tags.contains(t),
                onSelected: (on) => setState(() => on ? _tags.add(t) : _tags.remove(t)),
              ),
            ActionChip(avatar: const Icon(Icons.add_rounded, size: 17), label: const Text('Add tag'), onPressed: _addTag),
          ]),
          // the brand, the size bought and the price paid, as a link or a screenshot said them: a tap changes one
          if ((widget.draft != null || _known?.link != null) && _details.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Details', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              for (final d in [..._details])
                InputChip(
                    label: Text(d),
                    tooltip: 'Change “$d”',
                    onPressed: () => _editDetail(d),
                    deleteButtonTooltipMessage: 'Take out “$d”',
                    onDeleted: () => setState(() => _details.remove(d))),
            ]),
          ],
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: _saving || (_photo != null && !canCut) ? null : _save,
            icon:
                _saving ? SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: cs.surface)) : const Icon(Icons.check_rounded),
            label: Text(editing ? 'Save changes' : 'Save to wardrobe'),
            style: FilledButton.styleFrom(
                backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size.fromHeight(52), shape: const StadiumBorder()),
          ),
        ]);
  }

  /// Where a picture of [image] size stands when fitted, centred, into [box].
  static Rect _fitted(Size image, Size box) {
    final k = math.min(box.width / image.width, box.height / image.height);
    final w = image.width * k, h = image.height * k;
    return Rect.fromLTWH((box.width - w) / 2, (box.height - h) / 2, w, h);
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.colour);
  final Color colour;

  @override
  Widget build(BuildContext context) => Container(
        width: 14,
        height: 14,
        decoration:
            BoxDecoration(shape: BoxShape.circle, color: colour, border: Border.all(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.25))),
      );
}

/// A lifted piece's soft outline (glowOf) and the piece's middle, in fractions of the photo.
typedef _Glow = ({ui.Image image, Offset middle});

/// The photo with only the piece left; [faint], or a finger on it ([touched]), shows what was taken away, faintly,
/// to aim at. Held, the piece comes up by [rise] of its size with its [glow] under it, as far as [up] says. Repaints
/// by itself when any of them changes (a brush move rebuilds nothing).
class _CutPainter extends CustomPainter {
  _CutPainter(this.photo, this.masked, this.shown, this.faint, this.exposure, this.touched, this.up, this.glow, this.rise)
      : super(repaint: Listenable.merge([masked, touched, up]));

  final ui.Image photo;
  final ValueNotifier<ui.Image?> masked;
  final int exposure;
  final Rect shown;
  final bool faint;
  final ValueNotifier<bool> touched;
  final Animation<double> up;
  final _Glow? glow;
  final double rise;

  @override
  void paint(Canvas canvas, Size size) {
    final mask = masked.value;
    if (mask == null) return;
    final src = Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble());
    if (faint || touched.value) canvas.drawImageRect(photo, src, shown, Paint()..color = const Color(0x33000000));
    final t = Curves.easeOutCubic.transform(up.value), g = glow;
    canvas.save();
    if (t > 0 && g != null) {
      final c = shown.topLeft + Offset(g.middle.dx * shown.width, g.middle.dy * shown.height), px = shown.width / mask.width, py = shown.height / mask.height;
      canvas
        ..translate(c.dx, c.dy)
        ..scale(1 + rise * t)
        ..translate(-c.dx, -c.dy)
        ..drawImageRect(
            g.image,
            Rect.fromLTWH(0, 0, g.image.width.toDouble(), g.image.height.toDouble()),
            Rect.fromLTRB(shown.left - kGlow * px, shown.top - kGlow * py, shown.right + kGlow * px, shown.bottom + kGlow * py),
            Paint()
              ..color = Color.fromRGBO(0, 0, 0, t)
              ..filterQuality = FilterQuality.medium);
    }
    canvas.saveLayer(shown, Paint());
    // a hair inside the mask's own edge: where the two shared one that falls between pixels (a lifted piece is scaled),
    // the mask couldn't take all of the photo's edge away and a faint frame showed
    canvas
      ..save()
      ..clipRect(shown.deflate(0.6))
      ..drawImageRect(photo, src, shown, exposed(exposure))
      ..restore();
    canvas.drawImageRect(
        mask,
        Rect.fromLTWH(0, 0, mask.width.toDouble(), mask.height.toDouble()),
        shown,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..filterQuality = FilterQuality.medium);
    canvas
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_CutPainter old) =>
      old.photo != photo ||
      old.masked != masked ||
      old.shown != shown ||
      old.faint != faint ||
      old.exposure != exposure ||
      old.glow != glow ||
      old.rise != rise;
}

/// Where the photo was held while it is still being cut out: a ring at [at] (fractions of it).
class _Here extends CustomPainter {
  const _Here(this.at, this.colour);
  final Offset at;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawCircle(
      Offset(at.dx * size.width, at.dy * size.height),
      22,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = colour);

  @override
  bool shouldRepaint(_Here old) => old.at != at || old.colour != colour;
}

/// A line of light sweeping down the photo while it is cut out.
class _Scan extends StatefulWidget {
  const _Scan({required this.colour});
  final Color colour;

  @override
  State<_Scan> createState() => _ScanState();
}

class _ScanState extends State<_Scan> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 0.5;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // its own layer: each frame paints the line again, never the photo under it, and rebuilds and lays out nothing
  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(painter: _ScanLine(_c, widget.colour), size: Size.infinite));
}

/// The 2-px line at [at] of the way down, eased, with its glow: the same two rectangles the BoxShadow
/// (blur 14, spread 2) and colour of a DecoratedBox drew.
class _ScanLine extends CustomPainter {
  _ScanLine(this.at, this.colour) : super(repaint: at);

  final Animation<double> at;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Rect.fromLTWH(0, Curves.easeInOut.transform(at.value) * (size.height - 2), size.width, 2);
    canvas.drawRect(
        line.inflate(2),
        Paint()
          ..color = colour.withValues(alpha: 0.8)
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, ui.Shadow.convertRadiusToSigma(14)));
    canvas.drawRect(line, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(_ScanLine old) => old.at != at || old.colour != colour;
}
