import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'api_client.dart';

/// One GPS subscription feeding the admin live map and customer tracking trail.
class LocationService {
  final ApiClient _api;
  StreamSubscription<Position>? _sub;
  DateTime _lastPing = DateTime.fromMillisecondsSinceEpoch(0);
  String? _activeShipmentId;
  Position? _last;

  LocationService(this._api);

  bool get isRunning => _sub != null;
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

  /// Fetch a fresh GPS fix for a pickup/delivery confirmation.
  ///
  /// Do not reuse the background stream's last position: it may be stale by
  /// the time the rider has driven to the next stop or finished taking a photo.
  Future<Position?> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 12));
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

    try {
      await _api.post('/api/rider/location', body: body);
    } catch (e) {
      if (kDebugMode) debugPrint('[location] heartbeat failed: $e');
    }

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
