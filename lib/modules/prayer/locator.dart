import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

/// A named place: a city suggestion or the name of a GPS fix.
typedef Place = ({String city, String country, double lat, double lng});

/// Location seam (PLAN-008 D6, DI-008): coarse, one-shot, no tracking. Tests fake it.
class Locator {
  const Locator({this.client});

  /// Null means a fresh client per search.
  final http.Client? client;

  /// One coarse fix, or null on service off / permission denied / timeout / any error. Never throws.
  Future<({double lat, double lng})?> locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
      Position? pos;
      try {
        // Balanced, not low: Android's low-power request often never delivers a fix. Coarse permission
        // still makes Android return an approximate position.
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 30)),
        );
      } catch (e) {
        debugPrint('locate: no fresh fix (${e.runtimeType}), trying last known');
      }
      pos ??= await Geolocator.getLastKnownPosition();
      return pos == null ? null : (lat: pos.latitude, lng: pos.longitude);
    } catch (e) {
      debugPrint('locate failed: ${e.runtimeType}'); // never the position (NFR-004)
      return null;
    }
  }

  /// City and country of a fix via the phone's own geocoder, or null. Never throws.
  Future<Place?> name(double lat, double lng, String lang) async {
    try {
      final p = (await geo.Geocoding().placemarkFromCoordinates(lat, lng, locale: Locale(lang))).firstOrNull;
      final city = [p?.locality, p?.subAdministrativeArea, p?.administrativeArea]
          .firstWhere((s) => s != null && s.trim().isNotEmpty, orElse: () => null);
      final country = p?.country;
      if (city == null || country == null || country.isEmpty) return null;
      return (city: city.trim(), country: country.trim(), lat: lat, lng: lng);
    } catch (e) {
      debugPrint('name failed: ${e.runtimeType}');
      return null;
    }
  }

  /// Up to 5 places whose name starts with [query] (Open-Meteo search, no key). Empty on any error.
  Future<List<Place>> search(String query, String lang) async {
    final q = query.trim();
    if (q.length < 2) return const [];
    final c = client ?? http.Client();
    try {
      final r = await c
          .get(Uri.https('geocoding-api.open-meteo.com', '/v1/search',
              {'name': q, 'count': '5', 'language': lang, 'format': 'json'}))
          .timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return const [];
      final results = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['results'];
      if (results is! List) return const [];
      return [
        for (final e in results.whereType<Map>())
          if (e['name'] is String && e['country'] is String && e['latitude'] is num && e['longitude'] is num)
            (
              city: e['name'] as String,
              country: e['country'] as String,
              lat: (e['latitude'] as num).toDouble(),
              lng: (e['longitude'] as num).toDouble(),
            ),
      ];
    } catch (e) {
      debugPrint('search failed: ${e.runtimeType}'); // never the query (NFR-004)
      return const [];
    } finally {
      if (client == null) c.close();
    }
  }
}
