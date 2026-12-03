// "Find something like this" (docs/shopping S8): a photo, what kind of thing it shows, and the words for the want form
// ("Black striped shirt"), from the cut-out, colour and pattern every new piece gets. The owner edits them there and
// presses Search; until then nothing is sent, and the photo never leaves the phone, nor is it kept among the photos.
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'add_flow.dart' show autoName;
import 'cutout.dart' show kMaskSide;
import 'cutout_io.dart' hide readLook;
import 'garment.dart';
import 'nav.dart' show BackSheet, railCategories;
import 'shop.dart' show readLook;

/// The words to look for: of [piece] (its own, else from its photo), or of a photo chosen or taken now. null: left.
Future<String?> wordsLike(BuildContext context, {RailGarment? piece}) async {
  if (piece != null) {
    // read from its photo when it was added, or chosen by the owner since: nothing to read again
    final look = readLook(piece), photo = photoOf(piece);
    if (look.type != null && (look.colour != null || photo == null)) return _words(look.colour, look.pattern, look.type);
    return photo == null ? piece.name : _fromPhoto(context, photo);
  }
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const BackSheet(child: LikeSheet()),
  );
  if (source == null || !context.mounted) return null;
  final messenger = ScaffoldMessenger.of(context);
  String? path;
  try {
    // the picker's own temporary copy: pickPhoto would keep it with the owner's photos, and in the next export
    path = (await ImagePicker().pickImage(source: source, maxWidth: 900, maxHeight: 1400, imageQuality: 85))?.path;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not get the photo: $e')));
  }
  if (path == null || !context.mounted) return null;
  final words = await _fromPhoto(context, path);
  if (!kIsWeb) File(path).delete().ignore();
  return words;
}

/// A new piece's name as the search's words; a store needs "watch" to know a diver from a swimmer.
String _words(String? colour, String? pattern, String? type) =>
    autoName(colour, pattern, type == 'Diver' || type == 'Chronograph' ? '$type watch' : type);

Future<String?> _fromPhoto(BuildContext context, String photo) =>
    Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => LikePage(photo: photo)));

/// Where the photo comes from.
class LikeSheet extends StatelessWidget {
  const LikeSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Find something like this', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: cs.onSurface)),
        const SizedBox(height: 6),
        Text('Ambara reads its colour and pattern on your phone and fills in the words. You change them and press Search; only the words are sent.',
            style: TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant)),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(ImageSource.gallery),
          icon: const Icon(Icons.photo_library_outlined, size: 20),
          label: const Text('Choose a photo'),
          style: FilledButton.styleFrom(backgroundColor: cs.onSurface, foregroundColor: cs.surface, minimumSize: const Size(0, 50), shape: const StadiumBorder()),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).pop(ImageSource.camera),
          icon: const Icon(Icons.photo_camera_outlined, size: 20),
          label: const Text('Take a photo'),
          style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, minimumSize: const Size(0, 50), shape: const StadiumBorder()),
        ),
      ]),
    );
  }
}

/// "What is it?": a tap on its kind cuts it out of [photo] (that says where in the photo to look), reads its colour and
/// pattern, and leaves with the words.
// ponytail: no tap on the photo to say which piece; the words are there to change. Add tapLook if it often reads wrong.
class LikePage extends StatefulWidget {
  const LikePage({super.key, required this.photo});

  final String photo;

  @override
  State<LikePage> createState() => _LikePageState();
}

class _LikePageState extends State<LikePage> {
  String? _type; // tapped: being read

  Future<void> _read(String category, String type) async {
    setState(() => _type = type);
    try {
      final small = await decodePhoto(widget.photo, side: kMaskSide), pix = await pixelsOf(small);
      small.dispose();
      final look = await firstLook(pix, aim: aimFor(category));
      if (!mounted) return;
      // nothing came away: its colour would be the room's
      Navigator.of(context).pop(look.found ? _words(look.colour, look.pattern, type) : _words(null, null, type));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not read that photo: $e')));
      Navigator.of(context).pop(_words(null, null, type));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, small = TextStyle(fontSize: 13, height: 1.4, color: cs.onSurfaceVariant);
    final reading = _type != null;
    return Scaffold(
      appBar: AppBar(
          leading: const BackButton(),
          titleSpacing: 0,
          centerTitle: true,
          title: Text(reading ? 'Making your cut-out' : 'What is it?', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), children: [
              SizedBox(
                height: reading ? 320 : 180,
                child: Center(
                  child: ClipRRect(borderRadius: BorderRadius.circular(18), child: Image(image: imageOf(widget.photo), fit: BoxFit.contain, semanticLabel: 'Your photo')),
                ),
              ),
              const SizedBox(height: 16),
              if (reading) ...[
                Semantics(
                  liveRegion: true,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.onSurface)),
                    const SizedBox(width: 10),
                    Flexible(
                        child: Text('Reading its colour and pattern', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: cs.onSurface))),
                  ]),
                ),
                const SizedBox(height: 6),
                Text('On your phone. Nothing is uploaded.', textAlign: TextAlign.center, style: small),
              ] else ...[
                Text('Tap what you are looking for.', style: small),
                for (final c in railCategories) ...[
                  const SizedBox(height: 14),
                  Semantics(header: true, child: Text(c.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant))),
                  const SizedBox(height: 4),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final t in kTypes[c.id] ?? const <String>[]) ActionChip(label: Text(t), onPressed: () => _read(c.id, t)),
                  ]),
                ],
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
