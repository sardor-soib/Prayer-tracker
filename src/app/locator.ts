import * as Location from 'expo-location';

/** A named place: a city suggestion or the name of a GPS fix. */
export type Place = { city: string; country: string; lat: number; lng: number };

/** One coarse fix, or null on service off / permission denied / timeout / any error. Never throws. */
export async function locate(): Promise<{ lat: number; lng: number } | null> {
  try {
    if (!(await Location.hasServicesEnabledAsync())) return null;
    if (!(await Location.requestForegroundPermissionsAsync()).granted) return null;
    const fresh = await Promise.race([
      Location.getCurrentPositionAsync({ accuracy: Location.Accuracy.Balanced }).catch(() => null),
      new Promise<null>((r) => setTimeout(() => r(null), 30000)),
    ]);
    const pos = fresh ?? (await Location.getLastKnownPositionAsync());
    return pos ? { lat: pos.coords.latitude, lng: pos.coords.longitude } : null;
  } catch {
    return null;
  }
}

/** City and country of a fix via the phone's geocoder, or null. Never throws. */
export async function nameOf(lat: number, lng: number): Promise<Place | null> {
  try {
    const [p] = await Location.reverseGeocodeAsync({ latitude: lat, longitude: lng });
    const city = [p?.city, p?.subregion, p?.region].find((s) => s && s.trim());
    if (!city || !p?.country) return null;
    return { city: city.trim(), country: p.country.trim(), lat, lng };
  } catch {
    return null;
  }
}

/** Up to 5 places whose name starts with query (Open-Meteo, no key). Empty on any error. */
export async function searchPlaces(query: string, lang: string): Promise<Place[]> {
  const q = query.trim();
  if (q.length < 2) return [];
  try {
    const u = `https://geocoding-api.open-meteo.com/v1/search?${new URLSearchParams({ name: q, count: '5', language: lang, format: 'json' })}`;
    const r = await fetch(u);
    if (r.status !== 200) return [];
    const res = (await r.json()).results;
    if (!Array.isArray(res)) return [];
    return res
      .filter((e) => typeof e.name === 'string' && typeof e.country === 'string' && typeof e.latitude === 'number')
      .map((e) => ({ city: e.name, country: e.country, lat: e.latitude, lng: e.longitude }));
  } catch {
    return [];
  }
}
