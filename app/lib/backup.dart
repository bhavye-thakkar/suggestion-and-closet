// Export and import: one JSON file with the pieces, the photos (as data URLs), the chosen looks, the place and the wants.
// The website reads and writes the same file (web/components/closet/backup.ts), so a closet can move between
// the two. Built-in pictures are named by their path on the site ("/garments/…", "/art/…").
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import 'catalog.dart';
import 'closet_store.dart';
import 'day.dart';
import 'garment.dart';
import 'nav.dart' show railCategories;
import 'shop.dart' show Want;
import 'stylist.dart' show Closet;
import 'taste.dart';
import 'weather.dart';

/// An export, read: pictures are still as the file has them (see [bringIn]).
class Backup {
  const Backup({required this.closet, required this.photos, required this.day, this.taste = Taste.none, this.wants = const []});

  final Closet closet;
  final List<String> photos;
  final DayState day;
  final Taste taste;

  /// What is asked for, never its finds: a want that came in starts unsearched.
  final List<Want> wants;
}

Want _asked(Want w) => Want(id: w.id, words: w.words, minPrice: w.minPrice, maxPrice: w.maxPrice, size: w.size, forWhom: w.forWhom, stores: w.stores);

final _wantId = RegExp(r'^[\w-]{1,80}$');
final _builtIn = RegExp(r'^/(garments|art)/[\w-]+\.webp$');
final _dayKey = RegExp(r'^\d{4}-\d\d-\d\d$');
const _types = {'png': '.png', 'jpeg': '.jpg', 'webp': '.webp'};

/// The bytes and file ending of an embedded photo; null when it isn't one.
(Uint8List, String)? _photo(Object? v) {
  if (v is! String) return null;
  for (final MapEntry(:key, :value) in _types.entries) {
    final head = 'data:image/$key;base64,';
    if (!v.startsWith(head)) continue;
    try {
      final bytes = base64Decode(v.substring(head.length));
      return bytes.isEmpty ? null : (bytes, value);
    } catch (_) {
      return null;
    }
  }
  return null;
}

String? _text(Object? v, int max) => v is String && v.trim().isNotEmpty ? (v.length > max ? v.substring(0, max) : v) : null;

/// Only our own pictures and embedded photos: never an address or a path from a file.
String? _picture(Object? v) => v is String && (_builtIn.hasMatch(v) || v.startsWith('data:image/') && _photo(v) != null) ? v : null;

// The site can also draw a top in any shape and colour; the app shows the nearest of its own.
const _drawnAs = {
  'tee': 'bone-tee',
  'knit': 'cardigan-olive',
  'hoodie': 'hoodie-heather',
  'shirt': 'oxford-sky',
  'jacket': 'cardigan-olive',
  'coat': 'cardigan-olive'
};

RailGarment? _piece(Object? v) {
  if (v is! Map) return null;
  final id = _text(v['id'], 80), name = _text(v['name'], 120);
  if (id == null || name == null) return null;
  var image = _picture(v['image']), back = _picture(v['backImage']), side = _picture(v['sideImage']);
  if (image == null) {
    final like = _drawnAs[v['kind']];
    if (like == null) return null;
    final g = railItems.firstWhere((g) => g.id == like);
    (image, back, side) = (_out(g.image), _out(g.backImage!), _out(g.sideImage!));
  }
  final details = v['details'], tags = v['tags'];
  return RailGarment(
    id: id,
    name: name,
    description: _text(v['description'], 600),
    details: [
      if (details is List)
        for (final d in details.take(12))
          if (_text(d, 60) case final t?) t,
    ],
    image: image,
    backImage: back,
    sideImage: side,
    type: _text(v['type'], 40),
    colour: _text(v['colour'], 30),
    pattern: _text(v['pattern'], 20),
    fit: _text(v['fit'], 20),
    tags: [
      if (tags is List)
        for (final t in tags.take(12))
          if (_text(t, 30) case final x?) x,
    ],
    status: kStatuses.contains(v['status']) ? v['status'] as String : null,
    cutout: v['cutout'] == true && image.startsWith('data:'),
    original: _picture(v['original']),
    link: httpsLink(v['link']),
  );
}

/// Reads an exported file; throws a [FormatException] with words for the screen when it isn't one.
/// Anything odd inside it is left out.
Backup readBackup(String text) {
  const notOne = FormatException('That file is not a closet export.');
  Object? json;
  try {
    json = jsonDecode(text);
  } catch (_) {
    throw notOne;
  }
  if (json is! Map || json['app'] != 'closet' || json['closet'] is! Map) throw notOne;
  if (json['version'] != 1) throw const FormatException('That export is from a newer version.');
  final raw = json['closet'] as Map, closet = <String, List<RailGarment>>{};
  for (final c in railCategories) {
    final list = raw[c.id];
    if (list is! List) continue;
    final seen = <String>{};
    closet[c.id] = [
      for (final v in list)
        if (_piece(v) case final g? when seen.add(g.id)) g,
    ];
  }
  final d = json['day'] is Map ? json['day'] as Map : const {}, p = d['place'], rawLooks = d['looks'];
  final name = p is Map ? _text(p['name'], 120) : null, wants = <String>{};
  return Backup(
    taste: Taste.fromJson(json['taste']),
    wants: [
      for (final v in json['wants'] is List ? (json['wants'] as List).take(200) : const [])
        if (Want.fromJson(v) case final w? when _wantId.hasMatch(w.id) && w.words.trim().isNotEmpty && w.words.length <= 200 && wants.add(w.id)) _asked(w),
    ],
    closet: closet,
    photos: [
      for (final v in json['photos'] is List ? json['photos'] as List : const [])
        if (_photo(v) != null) v as String,
    ],
    day: (
      fahrenheit: d['fahrenheit'] == true,
      looks: {
        if (rawLooks is Map)
          for (final e in rawLooks.entries)
            if (e.key is String && _dayKey.hasMatch(e.key as String) && e.value is Map)
              e.key as String: {
                for (final l in (e.value as Map).entries)
                  if (l.key is String && l.value is String) l.key as String: l.value as String,
              },
      },
      place: name != null && p is Map && p['lat'] is num && p['lon'] is num ? Place(name, (p['lat'] as num).toDouble(), (p['lon'] as num).toDouble()) : null,
    ),
  );
}

/// [readBackup] of a file's bytes, in a background isolate: with its photos a file is megabytes of text to
/// decode and check, which would stop the screen.
Future<Backup> readBackupFile(Uint8List bytes) => compute(_readBytes, bytes);

Backup _readBytes(Uint8List bytes) => readBackup(utf8.decode(bytes, allowMalformed: true));

String _out(String asset) => asset.replaceFirst('assets', '');

/// The file's bytes: everything there is now. The photos are read and turned into text in a background
/// isolate; the photo folder is listed first, here, as only this isolate knows where it is (storeDir).
Future<Uint8List> makeBackup(Closet closet, DayState day, {DateTime? now, Taste taste = Taste.none, List<Want> wants = const []}) async =>
    compute(_pack, (closet, day, now ?? DateTime.now(), taste, [for (final w in wants) _asked(w).toJson()], await savedPhotos()));

Future<Uint8List> _pack((Closet, DayState, DateTime, Taste, List<Map<String, Object?>>, List<String>) job) async {
  final (closet, day, now, taste, wants, saved) = job;
  final seen = <String, String?>{};
  Future<String?> picture(String? url) async {
    if (url == null) return null;
    if (url.startsWith('assets/')) return _out(url);
    if (!isOwnPhoto(url)) return null;
    if (seen.containsKey(url)) return seen[url];
    String? out;
    try {
      final bytes = await File(url).readAsBytes();
      // told by its first byte: a picker may name a JPEG ".png"
      final type = switch (bytes.firstOrNull) { 0xFF => 'jpeg', 0x89 => 'png', 0x52 => 'webp', _ => null };
      if (type != null) out = 'data:image/$type;base64,${base64Encode(bytes)}';
    } catch (_) {} // the file is gone: the piece is exported as a plain drawing
    return seen[url] = out;
  }

  final pieces = <String, List<Map<String, Object?>>>{};
  for (final MapEntry(:key, :value) in closet.entries) {
    pieces[key] = [
      for (final g in value)
        {
          'id': g.id,
          'name': g.name,
          if (g.description != null) 'description': g.description,
          if (g.details.isNotEmpty) 'details': g.details,
          if (await picture(g.image) case final i?) 'image': i else 'kind': 'tee',
          if (await picture(g.backImage) case final i?) 'backImage': i,
          if (await picture(g.sideImage) case final i?) 'sideImage': i,
          if (g.type != null) 'type': g.type,
          if (g.colour != null) 'colour': g.colour,
          if (g.pattern != null) 'pattern': g.pattern,
          if (g.fit != null) 'fit': g.fit,
          if (g.tags.isNotEmpty) 'tags': g.tags,
          if (g.status != null && g.status != 'available') 'status': g.status,
          if (g.cutout) 'cutout': true,
          if (await picture(g.original) case final i?) 'original': i,
          if (g.link != null) 'link': g.link,
        },
    ];
  }
  final photos = [
    for (final p in saved)
      if (await picture(p) case final i?) i,
  ];
  return utf8.encode(jsonEncode({
    'app': 'closet',
    'version': 1,
    'exported': now.toUtc().toIso8601String(),
    'closet': pieces,
    'photos': photos,
    'day': {'fahrenheit': day.fahrenheit, 'looks': day.looks, 'place': day.place?.toJson()},
    if (!taste.isEmpty || taste.wear != null) 'taste': taste.toJson(),
    if (wants.isNotEmpty) 'wants': wants,
  }));
}

/// The export's closet with this app's own pictures: its photos are kept on the phone first.
Future<Closet> bringIn(Backup b) async {
  Future<String?> picture(String? url, [String folder = 'photos']) async {
    if (url == null) return null;
    if (_builtIn.hasMatch(url)) return 'assets$url';
    final p = _photo(url);
    return p == null ? null : keepPhoto(p.$1, p.$2, folder: folder);
  }

  // a store's pictures go back among the store's: never with the owner's photos (the drawing picker, the next export)
  String plain(RailGarment g) => g.link == null ? 'photos' : 'store';
  String look(RailGarment g) => g.cutout ? 'cutouts' : plain(g);

  for (final p in b.photos) {
    await picture(p);
  }
  return {
    for (final MapEntry(:key, :value) in b.closet.entries)
      key: [
        for (final g in value)
          RailGarment(
            id: g.id,
            name: g.name,
            description: g.description,
            details: g.details,
            image: (await picture(g.image, look(g))) ?? startingCloset()[key]!.first.image,
            // of a cut-out, the other views were cut out (or made) too
            backImage: await picture(g.backImage, look(g)),
            sideImage: await picture(g.sideImage, look(g)),
            type: g.type,
            colour: g.colour,
            pattern: g.pattern,
            fit: g.fit,
            tags: g.tags,
            status: g.status,
            cutout: g.cutout,
            original: await picture(g.original, plain(g)),
            link: g.link,
          ),
      ],
  };
}

/// What is there plus what came in; on a clash, what is there stays.
Closet mergeClosets(Closet mine, Closet theirs) {
  final have = idsOf(mine); // on any rail: the kind of a piece may have been changed since the export
  return {
    ...mine,
    for (final MapEntry(:key, :value) in theirs.entries)
      key: [
        ...?mine[key],
        for (final g in value)
          if (!have.contains(g.id)) g,
      ],
  };
}

Set<String> idsOf(Closet c) => {for (final l in c.values) for (final g in l) g.id};

/// [now] without an import: [before] it, and what it [put] there. What was added since stays; after "Add" so do other
/// changes since.
Closet undoImport(Closet now, {required Closet before, required Closet put, required bool replaced}) {
  final had = idsOf(before), came = idsOf(put);
  return {
    for (final MapEntry(:key, :value) in now.entries)
      key: [
        if (replaced) ...?before[key],
        for (final g in value)
          if (had.contains(g.id) ? !replaced : !came.contains(g.id)) g,
      ],
  };
}

DayState mergeDays(DayState mine, DayState theirs) => (
      fahrenheit: mine.fahrenheit,
      looks: {...theirs.looks, ...mine.looks},
      place: mine.place ?? theirs.place,
    );

String _many(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
String countWords({required int pieces, required int photos, required int looks, int wants = 0}) =>
    '${_many(pieces, 'piece')}, ${_many(photos, 'photo')}, ${_many(looks, 'chosen look')}${wants == 0 ? '' : ', ${_many(wants, 'want')}'}';

String countBackup(Backup b) => countWords(
      pieces: b.closet.values.expand((l) => l).length,
      photos: {
        ...b.photos,
        for (final g in b.closet.values.expand((l) => l))
          if (g.image.startsWith('data:')) g.image,
      }.length,
      looks: b.day.looks.length,
      wants: b.wants.length,
    );
