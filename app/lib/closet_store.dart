// The closet survives a restart: every category's pieces, in order, as one JSON file in the
// app's own documents folder; photos the owner adds are copied in beside it.
// ponytail: one file, rewritten whole on each change (a closet is a few dozen pieces);
// the Rust backend (backend/) takes over when the app is wired to it.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb, listEquals;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'catalog.dart' show startingCloset;
import 'garment.dart';

/// Tests point this at a throwaway folder.
Directory? storeDir;

Future<Directory?> _dir() async => storeDir ?? (kIsWeb ? null : await getApplicationDocumentsDirectory());

/// Encodes a closet for saving; [decodeCloset] reads it back (null when it isn't one).
String encodeCloset(Map<String, List<RailGarment>> closet) => jsonEncode({
      for (final e in closet.entries) e.key: [for (final g in e.value) g.toJson()]
    });

Map<String, List<RailGarment>>? decodeCloset(String text) {
  try {
    final raw = jsonDecode(text) as Map<String, dynamic>;
    return {
      for (final e in raw.entries) e.key: [for (final j in e.value as List) RailGarment.fromJson(j as Map<String, dynamic>)],
    };
  } catch (_) {
    return null; // unreadable: start from the built-in closet rather than crash
  }
}

/// A file the app saved earlier (null on first run, and on the web, where nothing is saved).
Future<String?> readSaved(String name) async {
  final dir = await _dir();
  final f = dir == null ? null : File('${dir.path}/$name');
  if (f == null || !await f.exists()) return null;
  return f.readAsString();
}

Future<void> _writing = Future.value();

/// Writes wait for each other, so the file always ends up with the latest of them.
Future<void> writeSaved(String name, String text) => _writing = _writing.catchError((Object _) {}).then((_) async {
      final dir = await _dir();
      if (dir == null) return;
      final f = File('${dir.path}/$name'), tmp = File('${dir.path}/$name.tmp');
      await tmp.writeAsString(text, flush: true);
      await tmp.rename(f.path); // never leave a half-written file behind
    });

/// The saved files whose name starts with [start].
Future<List<String>> savedNames(String start) async {
  final dir = await _dir();
  if (dir == null) return const [];
  return [
    await for (final e in dir.list())
      if (e.path.split(RegExp(r'[/\\]')).last case final name when e is File && name.startsWith(start) && !name.endsWith('.tmp')) name
  ];
}

/// Deletes a saved file for good.
Future<void> forgetSaved(String name) async => File('${(await _dir())!.path}/$name').delete();

/// Moves a saved file out of the way of the next save, still there to be read.
Future<void> keepAside(String name) async {
  final dir = await _dir();
  await File('${dir!.path}/$name').rename('${dir.path}/unreadable-${DateTime.now().millisecondsSinceEpoch}-$name');
}

/// What [read] makes of a saved file (null: nothing saved yet). One that can't be read is moved aside and this throws:
/// what is saved next then never replaces pieces or wants that could still be got back (2 Dec 2026, NOTES ADR-39).
Future<T?> loadSaved<T extends Object>(String name, T Function(String text) read) async {
  try {
    final text = await readSaved(name);
    return text == null ? null : read(text);
  } catch (_) {
    await keepAside(name);
    rethrow;
  }
}

Future<Map<String, List<RailGarment>>?> loadCloset() =>
    loadSaved('closet.json', (text) => decodeCloset(text) ?? (throw const FormatException('Not a closet')));

/// The closet to open with. A new install has no file of ours at all: it starts empty (the owner, 3 Dec 2026), and that is
/// saved at once, or its second start would look like the next case. An install from before that never changed a piece has
/// other files (its taste, its days) but no closet.json: null, so it keeps the built-in clothes. Only .json is ours: a debug
/// build's engine leaves a time stamp in the same folder.
Future<Map<String, List<RailGarment>>?> firstCloset() async {
  final saved = await loadCloset();
  if (saved != null || await _dir() == null || (await savedNames('')).any((n) => n.endsWith('.json'))) return saved;
  final none = {for (final c in startingCloset().keys) c: <RailGarment>[]};
  await saveCloset(none);
  return none;
}

Future<void> saveCloset(Map<String, List<RailGarment>> closet) => writeSaved('closet.json', encodeCloset(closet));

Future<Directory?> _photoDir([String folder = 'photos']) async {
  final dir = await _dir();
  return dir == null ? null : Directory('${dir.path}/$folder').create(recursive: true);
}

/// Keeps a photo in the app's own folder and returns its path. The same photo is never kept twice.
/// Cut-outs go in their own [folder], so they don't show among the photos to choose from.
Future<String> keepPhoto(Uint8List bytes, String ext, {String folder = 'photos'}) async {
  final dir = await _photoDir(folder);
  if (dir == null) throw const FileSystemException('No place to keep photos');
  await for (final e in dir.list()) {
    if (e is File && await e.length() == bytes.length && listEquals(await e.readAsBytes(), bytes)) return e.path;
  }
  final f = File('${dir.path}/${DateTime.now().microsecondsSinceEpoch}$ext'), tmp = File('${f.path}.tmp');
  await tmp.writeAsBytes(bytes, flush: true);
  await tmp.rename(f.path);
  return f.path;
}

/// Every photo added so far, the newest first.
Future<List<String>> savedPhotos() async {
  final dir = await _photoDir();
  if (dir == null) return const [];
  final files = [
    await for (final e in dir.list())
      if (e is File && !e.path.endsWith('.tmp')) (e.path, await e.lastModified()),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final (path, _) in files) path];
}

/// Throws away the store pictures (store/: link_flow.dart's) that no piece in [closet] shows and that were there before
/// this start: the ones skipped, and those of pieces deleted since. None while a closet that couldn't be read is kept aside:
/// its pieces may be got back, and they need theirs.
Future<void> sweepStore(Iterable<RailGarment> closet) async {
  if ((await savedNames('unreadable-')).any((n) => n.endsWith('-closet.json'))) return;
  final dir = await _photoDir('store');
  if (dir == null) return;
  String name(String path) => path.split(RegExp(r'[/\\]')).last;
  final used = {for (final g in closet) for (final p in [g.image, g.backImage, g.sideImage, g.original]) if (p != null) name(p)};
  final before = DateTime.now().subtract(const Duration(minutes: 5));
  await for (final e in dir.list()) {
    if (e is File && !used.contains(name(e.path)) && (await e.lastModified()).isBefore(before)) await e.delete();
  }
}

/// Deletes one of [savedPhotos] for good.
Future<void> forgetPhoto(String path) => File(path).delete();

String _ext(String path) {
  final dot = path.lastIndexOf('.');
  final ext = dot < 0 ? '' : path.substring(dot).toLowerCase();
  return const {'.png', '.webp', '.jpg'}.contains(ext) ? ext : '.jpg';
}

/// Takes or picks a photo and keeps a copy the app owns (the picker's file is temporary).
Future<String?> pickPhoto(ImageSource source) async {
  final x = await ImagePicker().pickImage(source: source, maxWidth: 900, maxHeight: 1400, imageQuality: 85);
  if (x == null) return null;
  if (await _dir() == null) return x.path; // web: a blob: URL for this visit
  return keepPhoto(await x.readAsBytes(), _ext(x.path));
}

/// Android may close the app while the camera is open; the photo then waits here until the next start.
Future<String?> rescuePhoto() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  final x = (await ImagePicker().retrieveLostData()).file;
  return x == null ? null : keepPhoto(await x.readAsBytes(), _ext(x.path));
}
