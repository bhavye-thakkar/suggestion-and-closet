// Where you are, the weather there, and what you chose to wear on which day.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import 'closet_store.dart';
import 'stylist.dart';
import 'taste.dart';
import 'weather.dart';

/// What an export holds of the day (the forecast is fetched again).
typedef DayState = ({bool fahrenheit, Map<String, Map<String, String>> looks, Place? place});

class DayModel extends ChangeNotifier {
  DayModel({http.Client? client, DateTime Function()? now, this.stored = true})
      : client = client ?? http.Client(),
        _now = now ?? DateTime.now;

  final http.Client client;
  final DateTime Function() _now;

  /// False in tests: nothing is read from or written to disk.
  final bool stored;

  Place? place;
  Forecast? forecast;
  DateTime? _fetched;
  Object? _raw;
  bool fahrenheit = false, loading = false;

  /// Why there is no (fresh) weather, in words for the screen.
  String? error;

  /// Chosen looks: day → slot → piece id.
  final looks = <String, Map<String, String>>{};

  /// What the owner likes (the Shell keeps it up to date): looks lean that way.
  Taste taste = Taste.none;

  void setTaste(Taste t) {
    if (identical(t, taste)) return;
    taste = t;
    notifyListeners();
  }

  /// Ideas not chosen yet: how many times you asked for another, and the pieces you swapped in.
  final _ideas = <String, ({int shuffle, Map<String, String> fixed})>{};

  /// Pieces a look was asked to be built round ("What goes with this?"): other ideas keep them.
  final _pins = <String, Map<String, String>>{};
  int _asked = 0;

  // ---- days ----------------------------------------------------------------------------------

  DateTime get today => _now();
  DateTime get tomorrow => DateTime(today.year, today.month, today.day + 1); // not +24 h: clocks change
  static DateTime _before(DateTime d, int days) => DateTime(d.year, d.month, d.day - days);

  DayWeather? weatherOn(DateTime d) => forecast?.on(dayKey(d));

  bool chosen(DateTime d) => looks.containsKey(dayKey(d));

  // Looks already made for this closet, until anything changes (every change notifies): Stylist asks for
  // tomorrow's look five times a build (why, wornBefore), and each ask scores the whole closet.
  final _made = <String, Look>{};
  Closet? _madeFor;

  @override
  void notifyListeners() {
    _made.clear();
    super.notifyListeners();
  }

  /// What to wear on [d]: what you chose, else the current idea for it.
  Look lookFor(DateTime d, Closet closet) {
    if (!identical(closet, _madeFor)) {
      _made.clear();
      _madeFor = closet;
    }
    return _made['${dayKey(d)} ${dayKey(today)}'] ??= _lookFor(d, closet);
  }

  Look _lookFor(DateTime d, Closet closet) {
    final key = dayKey(d), idea = _ideas[key];
    return suggestLook(
      closet,
      day: weatherOn(d),
      seed: key,
      worn: wornBefore(d, closet),
      shuffle: idea?.shuffle ?? 0,
      fixed: looks[key] ?? idea?.fixed ?? const {},
      taste: taste,
    );
  }

  /// The looks of the two days before [d], the latest first.
  List<Look> wornBefore(DateTime d, Closet closet) => [
        for (var i = 1; i <= 2; i++)
          if (_before(d, i) case final b)
            if (looks[dayKey(b)] case final ids?)
              {
                for (final e in ids.entries)
                  for (final g in closet[e.key] ?? const [])
                    if (g.id == e.value) e.key: g,
              }
            else if (dayKey(b) == dayKey(today))
              lookFor(b, closet) // tomorrow follows today's idea until you choose
            else
              const {},
      ];

  List<String> why(DateTime d, Closet closet) => whyLook(
        lookFor(d, closet),
        day: weatherOn(d),
        before: dayKey(d) == dayKey(today) ? null : weatherOn(today),
        worn: wornBefore(d, closet),
        taste: taste,
      );

  /// "What goes with this?": the idea for [d] is built round [id] in [slot]. False when [d] is already chosen.
  bool pin(DateTime d, String slot, String id) {
    final key = dayKey(d);
    if (looks.containsKey(key)) return false;
    _ideas[key] = (shuffle: 0, fixed: _pins[key] = {slot: id});
    notifyListeners();
    return true;
  }

  void another(DateTime d) {
    final key = dayKey(d);
    if (looks.containsKey(key)) return;
    _ideas[key] = (shuffle: (_ideas[key]?.shuffle ?? 0) + 1, fixed: _pins[key] ?? const {});
    notifyListeners();
  }

  /// Changes one piece of an unchosen look for the next one in the closet; the rest stays.
  void swap(DateTime d, String slot, Closet closet) {
    final key = dayKey(d);
    if (looks.containsKey(key)) return;
    final look = lookFor(d, closet), next = nextPiece(closet, look, slot);
    if (next == null) return;
    _ideas[key] = (
      shuffle: _ideas[key]?.shuffle ?? 0,
      fixed: {for (final e in look.entries) e.key: e.value.id, slot: next.id},
    );
    notifyListeners();
  }

  void choose(DateTime d, Closet closet) {
    looks[dayKey(d)] = {for (final e in lookFor(d, closet).entries) e.key: e.value.id};
    _changed();
  }

  void unchoose(DateTime d) {
    final key = dayKey(d), ids = looks.remove(key);
    if (ids == null) return;
    _ideas[key] = (shuffle: _ideas[key]?.shuffle ?? 0, fixed: ids); // the same look, open to change again
    _changed();
  }

  void toggleUnits() {
    fahrenheit = !fahrenheit;
    _changed();
  }

  DayState get data => (
        fahrenheit: fahrenheit,
        looks: {
          for (final e in looks.entries) e.key: {...e.value}
        },
        place: place,
      );

  void restore(DayState d) {
    fahrenheit = d.fahrenheit;
    looks
      ..clear()
      ..addAll({
        for (final e in d.looks.entries) e.key: {...e.value}
      });
    _ideas.clear();
    _pins.clear();
    if (d.place?.lat != place?.lat || d.place?.lon != place?.lon) {
      forecast = null;
      _raw = _fetched = error = null;
      _asked++; // an answer still on its way is for the old place
      loading = false;
    }
    place = d.place;
    _changed();
    refresh().ignore();
  }

  String deg(double c) => '${(fahrenheit ? c * 9 / 5 + 32 : c).round()}°';

  // ---- weather -------------------------------------------------------------------------------

  /// True while the forecast is still the last place's and this place's is on its way: the look and the
  /// sky keep it, so they change once, but it is not shown as this place's weather.
  bool get forLastPlace => forecast != null && _raw == null;

  Future<void> setPlace(Place p) {
    place = p;
    // Only what is saved goes now; the forecast stays until this place's is read (refresh drops it if that fails).
    _raw = _fetched = error = null;
    _changed();
    return refresh();
  }

  /// Gets the weather unless what we have is fresh (half an hour) and reaches today.
  Future<void> refresh({bool force = false}) async {
    final p = place;
    if (p == null) return;
    final age = _fetched == null ? null : today.difference(_fetched!);
    if (!force && age != null && age.inMinutes < 30 && !age.isNegative && weatherOn(today) != null) return;
    final ask = ++_asked;
    loading = true;
    notifyListeners();
    try {
      final raw = await fetchForecast(p, client);
      if (ask != _asked) return; // another place was asked for meanwhile
      forecast = Forecast.parse(raw);
      _raw = raw;
      _fetched = today;
      error = null;
    } catch (_) {
      if (ask != _asked) return;
      if (_raw == null) forecast = null; // still the last place's (see setPlace): not this place's weather
      error = forecast == null ? 'No weather right now' : 'Last known weather';
    }
    loading = false;
    _changed();
  }

  /// Sets the place from the phone; returns what went wrong, or null.
  Future<String?> useMyLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return 'Location is switched off on this device.';
      var ok = await Geolocator.checkPermission();
      if (ok == LocationPermission.denied) ok = await Geolocator.requestPermission();
      if (ok == LocationPermission.denied || ok == LocationPermission.deniedForever) return 'Without the location permission, search for your city instead.';
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
      );
      setPlace(Place('My location', p.latitude, p.longitude)).ignore();
      return null;
    } catch (_) {
      return 'Could not find your location. Search for your city instead.';
    }
  }

  // ---- disk ----------------------------------------------------------------------------------

  Future<void> load() async {
    if (stored) {
      try {
        final text = await readSaved('day.json');
        if (text != null) read(text);
      } catch (_) {} // no storage (tests, a broken plugin): start without a place
    }
    notifyListeners();
    await refresh();
  }

  /// Takes in what [write] wrote; anything unreadable is left out.
  void read(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      fahrenheit = j['fahrenheit'] == true;
      for (final e in (j['looks'] as Map<String, dynamic>? ?? const {}).entries) {
        looks[e.key] = (e.value as Map).cast<String, String>();
      }
      if (j['place'] case final Map<String, dynamic> p) place = Place.fromJson(p);
      if (j['forecast'] != null) {
        forecast = Forecast.parse(_raw = j['forecast']);
        _fetched = DateTime.tryParse(j['fetched'] as String? ?? '');
      }
    } catch (_) {}
  }

  String write() {
    final oldest = dayKey(_before(today, 30));
    looks.removeWhere((day, _) => day.compareTo(oldest) < 0);
    return jsonEncode({
      'fahrenheit': fahrenheit,
      'looks': looks,
      if (place != null) 'place': place!.toJson(),
      if (_raw != null) 'forecast': _raw,
      if (_fetched != null) 'fetched': _fetched!.toIso8601String(),
    });
  }

  void _changed() {
    notifyListeners();
    if (stored) writeSaved('day.json', write()).catchError((Object _) {}); // the next change tries again
  }
}
