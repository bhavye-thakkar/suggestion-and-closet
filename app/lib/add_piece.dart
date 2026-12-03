// "Add a piece": asks where it goes, its details and how it looks (a photo you take or pick, or one of
// the category's drawings), and returns the new piece with its category (null if cancelled).
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'catalog.dart';
import 'closet_store.dart';
import 'garment.dart';
import 'nav.dart';

/// [worn] are the photos pieces use: those can't be forgotten.
Future<(String, RailGarment)?> askForPiece(BuildContext context, {required String category, Set<String> worn = const {}}) =>
    showModalBottomSheet<(String, RailGarment)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => BackSheet(child: _AddPiece(category: category, worn: worn)),
    );

/// The piece the form describes. [looks] supplies the drawing when there is no [photo].
RailGarment pieceFrom({
  required String id,
  required String name,
  String description = '',
  String details = '',
  String? photo,
  RailGarment? look,
}) {
  String? opt(String s) => s.trim().isEmpty ? null : s.trim();
  return RailGarment(
    id: id,
    name: name.trim(),
    description: opt(description),
    details: [
      for (final d in details.split(','))
        if (d.trim().isNotEmpty) d.trim()
    ],
    image: photo ?? look!.image,
    backImage: photo == null ? look!.backImage : null,
    sideImage: photo == null ? look!.sideImage : null,
  );
}

class _AddPiece extends StatefulWidget {
  const _AddPiece({required this.category, required this.worn});

  /// The category chosen at first.
  final String category;
  final Set<String> worn;

  @override
  State<_AddPiece> createState() => _AddPieceState();
}

class _AddPieceState extends State<_AddPiece> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _about = TextEditingController(), _details = TextEditingController();
  late String _category = widget.category;
  late final _drawings = startingCloset();
  List<RailGarment> get _looks => _drawings[_category]!;
  String? _photo;
  int _look = 0;
  bool _busy = false;

  /// Every photo added before, the newest first.
  List<String> _photos = const [];

  @override
  void initState() {
    super.initState();
    savedPhotos().then((l) {
      if (mounted) setState(() => _photos = l);
    }, onError: (Object _) {}); // no storage (tests): only new photos
  }

  Future<void> _forget(String path) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forget this photo?'),
        content: const Text('It is deleted from the app. The one in your gallery stays.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Forget')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() {
      _photos = [
        for (final p in _photos)
          if (p != path) p,
      ];
      if (_photo == path) _photo = null;
    });
    forgetPhoto(path).ignore();
  }

  @override
  void dispose() {
    for (final c in [_name, _about, _details]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    setState(() => _busy = true);
    try {
      final p = await pickPhoto(source);
      if (p != null && mounted) {
        setState(() {
          _photo = p;
          _photos = [p, ..._photos.where((x) => x != p)];
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not get the photo: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop((
      _category,
      pieceFrom(
        id: 'mine-${DateTime.now().microsecondsSinceEpoch}',
        name: _name.text,
        description: _about.text,
        details: _details.text,
        photo: _photo,
        look: _looks[_look],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const tileW = 74.0, tileH = tileW / kAspect;

    Widget tile({required bool on, required VoidCallback onTap, required Widget child, required String label}) => Semantics(
          button: true,
          selected: on,
          label: label,
          excludeSemantics: true,
          onTap: onTap,
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: tileW,
              height: tileH,
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: cs.onSurface.withValues(alpha: 0.04),
                border: Border.all(color: on ? cs.onSurface : cs.onSurface.withValues(alpha: 0.12), width: on ? 2 : 1),
              ),
              child: child,
            ),
          ),
        );

    Widget action(IconData icon, String label, ImageSource source) => tile(
          on: false,
          label: label,
          onTap: _busy ? () {} : () => _pick(source),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 24, color: cs.onSurface),
            const SizedBox(height: 6),
            MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3, // a tile keeps its size
                child: Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant))),
          ]),
        );

    InputDecoration field(String label, {String? hint}) => InputDecoration(
          labelText: label,
          hintText: hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          isDense: true,
        );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text('Add a piece', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: cs.onSurface)),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _category,
              isExpanded: true,
              decoration: field('Where it goes'),
              items: [
                for (final c in railCategories)
                  DropdownMenuItem(
                    value: c.id,
                    child: Row(children: [
                      CustomPaint(size: const Size.square(20), painter: IconPainter(c.icon, cs.onSurface, 1.6)),
                      const SizedBox(width: 10),
                      Flexible(child: Text(c.label, overflow: TextOverflow.ellipsis)),
                    ]),
                  ),
              ],
              onChanged: (id) => setState(() {
                _category = id!;
                _look = 0;
              }),
            ),
            const SizedBox(height: 18),
            Text('How it looks', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.onSurface)),
            const SizedBox(height: 8),
            SizedBox(
              height: tileH,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                action(Icons.photo_camera_outlined, 'Take photo', ImageSource.camera),
                action(Icons.photo_library_outlined, 'Choose photo', ImageSource.gallery),
                for (final (i, p) in _photos.indexed)
                  Stack(key: ValueKey(p), children: [
                    tile(on: _photo == p, label: 'Your photo ${i + 1}', onTap: () => setState(() => _photo = p), child: photo(p)),
                    if (!widget.worn.contains(p))
                      Positioned(
                        right: 4,
                        top: 0,
                        child: Semantics(
                          button: true,
                          label: 'Forget photo ${i + 1}',
                          excludeSemantics: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _forget(p),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(15, 5, 11, 21), // 48 to press
                              child: Container(
                                width: 22,
                                height: 22,
                                decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xB3000000)),
                                child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
                for (var i = 0; i < _looks.length; i++)
                  tile(
                    on: _photo == null && _look == i,
                    label: _looks[i].name,
                    onTap: () => setState(() {
                      _photo = null;
                      _look = i;
                    }),
                    child: photo(_looks[i].image),
                  ),
              ]),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: field('Name', hint: 'e.g. Linen shirt · White'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Give it a name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _about,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 4,
              decoration: field('Description (optional)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _details,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _save(),
              decoration: field('Details (optional)', hint: 'Comma separated: 240 gsm, Regular fit'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: cs.onSurface,
                foregroundColor: cs.surface,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: const StadiumBorder(),
              ),
              child: const Text('Hang it in the wardrobe', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}
