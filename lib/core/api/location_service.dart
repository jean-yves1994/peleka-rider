import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'api_client.dart';

/// One GPS subscription feeding two endpoints:
///
///   POST /api/rider/location        → heartbeat for the admin live map
///   POST /api/shipments/:id/track   → live trail on the customer's screen
///
/// Throttled to one ping per 10s with a 15m distance filter, so a stationary
/// rider doesn't drain battery or hammer the database. A failed ping never
/// kills the stream — riders lose signal constantly in Kigali.
class LocationService {
  final ApiClient _api;
  StreamSubscription<Position>? _sub;
  DateTime _lastPing = DateTime.fromMillisecondsSinceEpoch(0);
  String? _activeShipmentId;
  Position? _last;

  LocationService(this._api);

  bool get isRunning => _sub != null;

  /// The job currently being worked, so tracking pings reach the customer.
  void setActiveShipment(String? id) => _activeShipmentId = id;

  Future<bool> start() async {
    if (_sub != null) return true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return false;
      }

      _sub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
        ),
      ).listen(_onPosition, onError: (e) {
        if (kDebugMode) debugPrint('[location] stream error: $e');
      });
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('[location] start failed: $e');
      return false;
    }
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _activeShipmentId = null;
  }

  /// Always request a fresh fix. Cached stream positions can be stale when a
  /// rider taps pickup/delivery after waiting at the stop.
  Future<Position?> currentPosition() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.best),
      ).timeout(const Duration(seconds: 15));
      _last = position;
      return position;
    } catch (e) {
      if (kDebugMode) debugPrint('[location] fresh position failed: $e');
      return null;
    }
  }

  Future<void> _onPosition(Position p) async {
    _last = p;
    if (DateTime.now().difference(_lastPing).inSeconds < 10) return;
    _lastPing = DateTime.now();

    final body = {
      'lat': p.latitude,
      'lng': p.longitude,
      if (p.heading >= 0) 'heading': p.heading,
      if (p.speed >= 0) 'speed_kph': p.speed * 3.6,
      'accuracy_m': p.accuracy,
    };

    // Heartbeat — admin live map.
    try {
      await _api.post('/api/rider/location', body: body);
    } catch (e) {
      if (kDebugMode) debugPrint('[location] heartbeat failed: $e');
    }

    // Trail — customer tracking screen.
    final id = _activeShipmentId;
    if (id != null) {
      try {
        await _api.post('/api/shipments/$id/track', body: body);
      } catch (e) {
        if (kDebugMode) debugPrint('[location] track failed: $e');
      }
    }
  }
}

final locationServiceProvider =
    Provider<LocationService>((ref) => LocationService(ref.watch(apiClientProvider)));
