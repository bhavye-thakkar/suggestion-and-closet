// Weather from Open-Meteo (free, no key): now, today and the next days, and its city search.
// The website reads the same service the same way (web/components/closet/weather.ts).
import 'dart:convert';

import 'package:http/http.dart' as http;

enum Sky { clear, cloudy, fog, rain, snow, storm }

/// WMO weather code → what the sky looks like.
Sky skyOf(int code) => switch (code) {
      0 || 1 => Sky.clear,
      45 || 48 => Sky.fog,
      (>= 51 && <= 67) || (>= 80 && <= 82) => Sky.rain,
      (>= 71 && <= 77) || 85 || 86 => Sky.snow,
      >= 95 => Sky.storm,
      _ => Sky.cloudy,
    };

/// WMO weather code in words.
String skyWord(int code) => switch (code) {
      0 => 'Clear',
      1 => 'Mostly clear',
      2 => 'Partly cloudy',
      45 || 48 => 'Fog',
      >= 51 && <= 57 => 'Drizzle',
      >= 61 && <= 67 => 'Rain',
      (>= 71 && <= 77) || 85 || 86 => 'Snow',
      >= 80 && <= 82 => 'Showers',
      >= 95 => 'Thunderstorm',
      _ => 'Cloudy',
    };

/// '2026-11-24': the key every day is stored under.
String dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Place {
  Place(this.name, double lat, double lon)
      : lat = _round(lat),
        lon = _round(lon);

  final String name;
  final double lat, lon;

  /// About 1 km: enough for weather, and the service never gets an exact address.
  static double _round(double v) => (v * 100).roundToDouble() / 100;

  Map<String, Object?> toJson() => {'name': name, 'lat': lat, 'lon': lon};
  static Place fromJson(Map<String, dynamic> j) => Place(j['name'] as String, (j['lat'] as num).toDouble(), (j['lon'] as num).toDouble());
}

class DayWeather {
  const DayWeather({
    required this.date,
    required this.code,
    required this.hi,
    required this.lo,
    required this.feelsHi,
    required this.feelsLo,
    this.rainChance = 0,
    this.wind = 0,
  });

  /// [dayKey] of the day, in the place's own time zone.
  final String date;
  final int code;

  /// °C.
  final double hi, lo, feelsHi, feelsLo;

  /// Percent.
  final int rainChance;

  /// km/h.
  final double wind;

  Sky get sky => skyOf(code);

  /// Wet enough to dress for: rain is likely, or the day is a rainy one by its code.
  bool get wet => rainChance >= 50 || ((sky == Sky.rain || sky == Sky.storm || sky == Sky.snow) && rainChance >= 30);

  /// What the day feels like while you are out in it (nearer the afternoon than the night).
  double get feels => feelsHi * 0.7 + feelsLo * 0.3;
}

class Forecast {
  const Forecast({required this.temp, required this.code, required this.isDay, required this.days});

  /// Now.
  final double temp;
  final int code;
  final bool isDay;

  /// Today first.
  final List<DayWeather> days;

  DayWeather? on(String date) {
    for (final d in days) {
      if (d.date == date) return d;
    }
    return null;
  }

  /// Reads Open-Meteo's answer; throws [FormatException] when it isn't one.
  static Forecast parse(Object? json) {
    try {
      final j = json as Map<String, dynamic>;
      final now = j['current'] as Map<String, dynamic>, d = j['daily'] as Map<String, dynamic>;
      final dates = (d['time'] as List).cast<String>();
      double n(String key, int i) => ((d[key] as List)[i] as num).toDouble();
      double opt(String key, int i) => (((d[key] as List?)?[i]) as num? ?? 0).toDouble(); // missing for some places
      return Forecast(
        temp: (now['temperature_2m'] as num).toDouble(),
        code: (now['weather_code'] as num).toInt(),
        isDay: now['is_day'] != 0,
        days: [
          for (var i = 0; i < dates.length; i++)
            DayWeather(
              date: dates[i],
              code: n('weather_code', i).toInt(),
              hi: n('temperature_2m_max', i),
              lo: n('temperature_2m_min', i),
              feelsHi: n('apparent_temperature_max', i),
              feelsLo: n('apparent_temperature_min', i),
              rainChance: opt('precipitation_probability_max', i).round(),
              wind: opt('wind_speed_10m_max', i),
            ),
        ],
      );
    } catch (_) {
      throw const FormatException('Not a forecast');
    }
  }
}

const _timeout = Duration(seconds: 12);

Future<Object?> _get(http.Client client, Uri url) async {
  final r = await client.get(url).timeout(_timeout);
  if (r.statusCode != 200) throw http.ClientException('The weather service answered ${r.statusCode}', url);
  return jsonDecode(utf8.decode(r.bodyBytes));
}

/// The raw answer (kept as it is for offline use); read it with [Forecast.parse].
Future<Object?> fetchForecast(Place p, http.Client client) => _get(
      client,
      Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '${p.lat}',
        'longitude': '${p.lon}',
        'current': 'temperature_2m,weather_code,is_day',
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,apparent_temperature_max,apparent_temperature_min,precipitation_probability_max,wind_speed_10m_max',
        'timezone': 'auto',
        'forecast_days': '3',
      }),
    );

/// Cities matching [text], best first ("Ahmedabad, Gujarat, India").
Future<List<Place>> searchCity(String text, http.Client client) async {
  final j = await _get(client, Uri.https('geocoding-api.open-meteo.com', '/v1/search', {'name': text, 'count': '6', 'language': 'en'}));
  return [
    for (final r in ((j as Map<String, dynamic>)['results'] as List? ?? const []).cast<Map<String, dynamic>>())
      Place(
        [r['name'], r['admin1'], r['country']].whereType<String>().toSet().join(', '),
        (r['latitude'] as num).toDouble(),
        (r['longitude'] as num).toDouble(),
      ),
  ];
}
