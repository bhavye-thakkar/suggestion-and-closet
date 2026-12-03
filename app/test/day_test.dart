import 'dart:async';
import 'dart:convert';

import 'package:closet_rail/catalog.dart';
import 'package:closet_rail/day.dart';
import 'package:closet_rail/stylist.dart';
import 'package:closet_rail/weather.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An Open-Meteo answer for [days], as the service writes it.
Map<String, dynamic> answer(List<String> days, {int code = 61, int rain = 80, double hi = 27, double lo = 19, bool isDay = true}) => {
      'current': {'temperature_2m': 23.6, 'weather_code': code, 'is_day': isDay ? 1 : 0},
      'daily': {
        'time': days,
        'weather_code': [for (final _ in days) code],
        'temperature_2m_max': [for (final _ in days) hi],
        'temperature_2m_min': [for (final _ in days) lo],
        'apparent_temperature_max': [for (final _ in days) hi + 1],
        'apparent_temperature_min': [for (final _ in days) lo - 1],
        'precipitation_probability_max': <Object?>[for (final _ in days) rain],
        'wind_speed_10m_max': [for (final _ in days) 14.2],
      },
    };

void main() {
  final closet = startingCloset();

  test('every weather code becomes a sky and a word', () {
    const codes = [
      (0, Sky.clear),
      (1, Sky.clear),
      (3, Sky.cloudy),
      (48, Sky.fog),
      (55, Sky.rain),
      (67, Sky.rain),
      (75, Sky.snow),
      (81, Sky.rain),
      (86, Sky.snow),
      (99, Sky.storm),
    ];
    for (final (code, sky) in codes) {
      expect(skyOf(code), sky, reason: '$code');
      expect(skyWord(code), isNotEmpty);
    }
  });

  test('a forecast is read, and anything else is refused', () {
    final f = Forecast.parse(answer(['2026-11-24', '2026-11-25', '2026-11-26']));
    expect(f.temp, 23.6);
    expect(f.on('2026-11-25')!.rainChance, 80);
    expect(f.on('2026-11-25')!.wet, isTrue);
    expect(f.on('2026-12-01'), isNull);
    final gaps = answer(['2026-11-24']);
    (gaps['daily'] as Map)['precipitation_probability_max'] = <Object?>[null];
    expect(Forecast.parse(gaps).days.single.rainChance, 0);
    final bad = <Object?>[
      null,
      'x',
      <String, dynamic>{},
      {
        'current': <String, dynamic>{},
        'daily': {
          'time': ['2026-11-24']
        }
      },
    ];
    for (final b in bad) {
      expect(() => Forecast.parse(b), throwsFormatException, reason: '$b');
    }
  });

  test('a place is kept to about a kilometre', () {
    final p = Place('Here', 23.022512345, 72.571362);
    expect([p.lat, p.lon], [23.02, 72.57]);
  });

  test('a city search gives whole names and survives no results', () async {
    Future<List<Place>> find(Object? json) => searchCity('x', MockClient((r) async => http.Response.bytes(utf8.encode(jsonEncode(json)), 200)));
    final found = await find({
      'results': [
        {'name': 'São Paulo', 'admin1': 'São Paulo', 'country': 'Brazil', 'latitude': -23.5475, 'longitude': -46.6361},
        {'name': 'Ahmedabad', 'admin1': 'Gujarat', 'country': 'India', 'latitude': 23.0258, 'longitude': 72.5873},
      ]
    });
    expect([for (final p in found) p.name], ['São Paulo, Brazil', 'Ahmedabad, Gujarat, India']);
    expect(await find({'generationtime_ms': 0.5}), isEmpty);
  });

  group('the day', () {
    var now = DateTime(2026, 11, 24, 9);
    var calls = 0;
    var ok = true;
    late DayModel day;
    http.Client client() => MockClient((r) async {
          calls++;
          expect(r.url.queryParameters['latitude'], '23.02');
          if (!ok) throw http.ClientException('offline');
          return http.Response(jsonEncode(answer(['2026-11-24', '2026-11-25', '2026-11-26'])), 200);
        });
    setUp(() {
      now = DateTime(2026, 11, 24, 9);
      calls = 0;
      ok = true;
      day = DayModel(client: client(), now: () => now, stored: false);
    });

    test('weather is fetched for the place, kept half an hour, and survives being offline', () async {
      await day.refresh();
      expect(calls, 0, reason: 'nothing is asked before there is a place');
      await day.setPlace(Place('Ahmedabad', 23.0225, 72.5714));
      expect(calls, 1);
      expect(day.weatherOn(day.tomorrow)!.hi, 27);
      await day.refresh();
      expect(calls, 1, reason: 'fresh');
      now = now.add(const Duration(minutes: 31));
      ok = false;
      await day.refresh();
      expect(calls, 2);
      expect(day.weatherOn(day.today), isNotNull, reason: 'the last known weather stays');
      expect(day.error, 'Last known weather');
      ok = true;
      await day.refresh(force: true);
      expect(day.error, isNull);
    });

    test('a chosen look stays, rests the next day, and tomorrow differs from today', () {
      final today = day.lookFor(day.today, closet);
      expect(day.lookFor(day.tomorrow, closet)[kTop]!.id, isNot(today[kTop]!.id));
      day.choose(day.today, closet);
      day.another(day.today);
      expect(day.lookFor(day.today, closet)[kTop]!.id, today[kTop]!.id, reason: 'chosen: another idea changes nothing');
      now = DateTime(2026, 11, 25, 8);
      expect(day.chosen(day.today), isFalse);
      expect(day.lookFor(day.today, closet)[kTop]!.id, isNot(today[kTop]!.id));
    });

    test('changing one piece keeps the others', () {
      final before = day.lookFor(day.today, closet);
      day.swap(day.today, kBottom, closet);
      final after = day.lookFor(day.today, closet);
      expect(after[kBottom]!.id, isNot(before[kBottom]!.id));
      for (final s in [kTop, kSocks, kShoes, kWatch]) {
        expect(after[s]!.id, before[s]!.id, reason: s);
      }
      day.choose(day.today, closet);
      day.unchoose(day.today);
      expect(day.lookFor(day.today, closet)[kBottom]!.id, after[kBottom]!.id);
    });

    test('a plan for tomorrow is there the next morning, even if a piece was deleted', () {
      day.choose(day.tomorrow, closet);
      final plan = day.lookFor(day.tomorrow, closet);
      now = DateTime(2026, 11, 25, 7);
      expect(day.chosen(day.today), isTrue);
      expect(day.lookFor(day.today, closet)[kTop]!.id, plan[kTop]!.id);
      final less = {
        ...closet,
        kTop: [...closet[kTop]!]..removeWhere((g) => g.id == plan[kTop]!.id)
      };
      expect(day.lookFor(day.today, less)[kTop], isNotNull);
      expect(day.lookFor(day.today, less)[kBottom]!.id, plan[kBottom]!.id);
    });

    test('what is saved reads back, and a broken file is ignored', () async {
      await day.setPlace(Place('Ahmedabad, Gujarat', 23.0225, 72.5714));
      day.choose(day.today, closet);
      day.toggleUnits();
      day.looks['2026-01-01'] = {kTop: 'bone-tee'}; // long past: not kept
      final text = day.write();
      final back = DayModel(client: client(), now: () => now, stored: false)..read(text);
      expect(back.place!.name, 'Ahmedabad, Gujarat');
      expect(back.looks, day.looks);
      expect(back.looks.keys, ['2026-11-24']);
      expect(back.fahrenheit, isTrue);
      expect(back.deg(0), '32°');
      expect(back.weatherOn(back.tomorrow)!.rainChance, 80);
      final before = calls;
      await back.refresh();
      expect(calls, before, reason: 'the saved forecast is still fresh');
      for (final bad in ['', '{', '[]', '{"looks": 3}', '{"forecast": {"daily": 1}}']) {
        DayModel(client: client(), now: () => now, stored: false).read(bad); // must not throw
      }
    });

    test('an answer that comes after the place was changed is dropped', () async {
      final order = <String>[];
      day = DayModel(
        now: () => now,
        stored: false,
        client: MockClient((r) async {
          final lat = r.url.queryParameters['latitude']!;
          if (lat == '1.0') await Future<void>.delayed(const Duration(milliseconds: 40));
          order.add(lat);
          return http.Response(jsonEncode(answer(['2026-11-24'], hi: lat == '1.0' ? 1 : 2, lo: 0)), 200);
        }),
      );
      await Future.wait([day.setPlace(Place('A', 1, 1)), day.setPlace(Place('B', 2, 2))]);
      expect(order, ['2.0', '1.0']);
      expect(day.weatherOn(day.today)!.hi, 2);
      expect(day.loading, isFalse);
    });

    test('a new place keeps the last weather until its own is read, and drops it when that fails', () async {
      final gate = Completer<void>();
      var fail = false;
      day = DayModel(
        now: () => now,
        stored: false,
        client: MockClient((r) async {
          final lat = r.url.queryParameters['latitude']!;
          if (lat != '1.0') await gate.future;
          if (fail) throw http.ClientException('offline');
          return http.Response(jsonEncode(answer(['2026-11-24'], hi: double.parse(lat), lo: 0)), 200);
        }),
      );
      await day.setPlace(Place('A', 1, 1));
      final going = day.setPlace(Place('B', 2, 2));
      expect(day.weatherOn(day.today)!.hi, 1, reason: 'A’s weather stays while B’s comes: the look and the sky change once');
      expect(day.forLastPlace && day.loading, isTrue, reason: 'and the page says it is getting the weather');
      gate.complete();
      await going;
      expect(day.weatherOn(day.today)!.hi, 2);
      expect(day.forLastPlace, isFalse);
      fail = true;
      await day.setPlace(Place('C', 3, 3));
      expect(day.forecast, isNull, reason: 'B’s weather is not C’s');
      expect(day.error, 'No weather right now');
    });
  });
}
