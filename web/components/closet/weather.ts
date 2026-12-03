// Weather from Open-Meteo (free, no key): now, today and the next days, and its city search.
// The app reads the same service the same way (app/lib/weather.dart).

export type Sky = "clear" | "cloudy" | "fog" | "rain" | "snow" | "storm";

/** WMO weather code → what the sky looks like. */
export function skyOf(code: number): Sky {
  if (code === 0 || code === 1) return "clear";
  if (code === 45 || code === 48) return "fog";
  if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return "rain";
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "snow";
  if (code >= 95) return "storm";
  return "cloudy";
}

/** WMO weather code in words. */
export function skyWord(code: number): string {
  if (code === 0) return "Clear";
  if (code === 1) return "Mostly clear";
  if (code === 2) return "Partly cloudy";
  if (code === 45 || code === 48) return "Fog";
  if (code >= 51 && code <= 57) return "Drizzle";
  if (code >= 61 && code <= 67) return "Rain";
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "Snow";
  if (code >= 80 && code <= 82) return "Showers";
  if (code >= 95) return "Thunderstorm";
  return "Cloudy";
}

/** "2026-11-24" in local time: the key every day is stored under. */
export const dayKey = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
export const addDays = (d: Date, n: number) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); // not +24 h: clocks change

export type Place = { name: string; lat: number; lon: number };
// About 1 km: enough for weather, and the service never gets an exact address.
const round = (v: number) => Math.round(v * 100) / 100;
export const place = (name: string, lat: number, lon: number): Place => ({ name, lat: round(lat), lon: round(lon) });

export type DayWeather = { date: string; code: number; hi: number; lo: number; feelsHi: number; feelsLo: number; rainChance: number; wind: number };

/** Wet enough to dress for: rain is likely, or the day is a rainy one by its code. */
export const isWet = (d: DayWeather) => d.rainChance >= 50 || (["rain", "storm", "snow"].includes(skyOf(d.code)) && d.rainChance >= 30);
/** What the day feels like while you are out in it (nearer the afternoon than the night). */
export const feels = (d: DayWeather) => d.feelsHi * 0.7 + d.feelsLo * 0.3;

export type Forecast = { temp: number; code: number; isDay: boolean; days: DayWeather[] };

/** Reads Open-Meteo's answer; throws when it isn't one. */
export function parseForecast(json: unknown): Forecast {
  const j = json as { current?: Record<string, unknown>; daily?: Record<string, unknown[]> } | null;
  const num = (v: unknown): number => {
    if (typeof v !== "number" || !Number.isFinite(v)) throw new Error("Not a forecast");
    return v;
  };
  const d = j?.daily;
  if (!j?.current || !d || !Array.isArray(d.time)) throw new Error("Not a forecast");
  const opt = (v: unknown) => (typeof v === "number" ? v : 0); // missing for some places
  return {
    temp: num(j.current.temperature_2m),
    code: num(j.current.weather_code),
    isDay: j.current.is_day !== 0,
    days: d.time.map((date, i) => ({
      date: String(date),
      code: num(d.weather_code?.[i]),
      hi: num(d.temperature_2m_max?.[i]),
      lo: num(d.temperature_2m_min?.[i]),
      feelsHi: num(d.apparent_temperature_max?.[i]),
      feelsLo: num(d.apparent_temperature_min?.[i]),
      rainChance: Math.round(opt(d.precipitation_probability_max?.[i])),
      wind: opt(d.wind_speed_10m_max?.[i]),
    })),
  };
}

async function get(url: string): Promise<unknown> {
  const r = await fetch(url, { signal: AbortSignal.timeout(12_000) });
  if (!r.ok) throw new Error(`The weather service answered ${r.status}`);
  return r.json();
}

/** The raw answer (kept as it is for offline use); read it with parseForecast. */
export const fetchForecast = (p: Place) =>
  get(
    "https://api.open-meteo.com/v1/forecast?" +
      new URLSearchParams({
        latitude: String(p.lat),
        longitude: String(p.lon),
        current: "temperature_2m,weather_code,is_day",
        daily: "weather_code,temperature_2m_max,temperature_2m_min,apparent_temperature_max,apparent_temperature_min,precipitation_probability_max,wind_speed_10m_max",
        timezone: "auto",
        forecast_days: "3",
      }),
  );

/** Cities matching the text, best first ("Ahmedabad, Gujarat, India"). */
export async function searchCity(text: string): Promise<Place[]> {
  const j = (await get("https://geocoding-api.open-meteo.com/v1/search?" + new URLSearchParams({ name: text, count: "6", language: "en" }))) as {
    results?: { name: string; admin1?: string; country?: string; latitude: number; longitude: number }[];
  };
  return (j.results ?? []).map((r) => place([...new Set([r.name, r.admin1, r.country].filter(Boolean))].join(", "), r.latitude, r.longitude));
}
