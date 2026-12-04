import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// GPS seam (PLAN-008 D6, DI-008): coarse, one-shot, no tracking. Tests fake it.
class Locator {
  const Locator();

  /// One coarse fix, or null on service off / permission denied / timeout / any error. Never throws.
  Future<({double lat, double lng})?> locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 15)),
      );
      return (lat: pos.latitude, lng: pos.longitude);
    } catch (e) {
      debugPrint('locate failed: ${e.runtimeType}'); // never the position (NFR-004)
      return null;
    }
  }
}
