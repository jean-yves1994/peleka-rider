import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

/// A road route between two points.
class RouteResult {
  /// Every coordinate along the road, ready to feed into a Polyline.
  final List<LatLng> points;
  /// Driving distance along the road — not straight-line distance.
  final double distanceMeters;
  final double durationSeconds;

  const RouteResult({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
  });

  String get distanceLabel => distanceMeters >= 1000
      ? '${(distanceMeters / 1000).toStringAsFixed(1)} km'
      : '${distanceMeters.round()} m';

  String get durationLabel {
    final mins = (durationSeconds / 60).round();
    if (mins < 1) return 'under a minute';
    if (mins < 60) return '$mins min';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}min';
  }
}

/// Fetches real road routes from OSRM — the same OpenStreetMap data the map
/// tiles come from, so the line follows roads the rider can actually see.
///
/// ⚠️ Defaults to OSRM's PUBLIC DEMO server, which is fair-use only. Fine while
/// testing; move to a self-hosted instance or a cached backend endpoint before
/// running a fleet.
const String kOsrmBase = String.fromEnvironment(
  'OSRM_URL',
  defaultValue: 'https://router.project-osrm.org',
);

class RouteService {
  final Dio _dio;

  /// Routes between the same two points don't change, and a rider opens the
  /// same job repeatedly. Caching avoids hammering the routing server on every
  /// rebuild or status change.
  final Map<String, RouteResult> _cache = {};

  RouteService()
      : _dio = Dio(BaseOptions(
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
        ));

  String _key(LatLng a, LatLng b) =>
      '${a.latitude.toStringAsFixed(5)},${a.longitude.toStringAsFixed(5)}'
      '|${b.latitude.toStringAsFixed(5)},${b.longitude.toStringAsFixed(5)}';

  /// Returns the road route, or null if routing is unavailable.
  ///
  /// Null rather than throwing is deliberate: the map falls back to a straight
  /// line. A rider in a dead zone still needs to see roughly where they're going.
  Future<RouteResult?> fetch({required LatLng from, required LatLng to}) async {
    final key = _key(from, to);
    final cached = _cache[key];
    if (cached != null) return cached;

    try {
      // OSRM takes lng,lat — the reverse of LatLng. Getting this backwards
      // silently returns a route somewhere in the Indian Ocean.
      final coords = '${from.longitude},${from.latitude}'
          ';${to.longitude},${to.latitude}';

      final res = await _dio.get(
        '$kOsrmBase/route/v1/driving/$coords',
        queryParameters: {
          'overview': 'full',
          'geometries': 'geojson',
          'alternatives': 'false',
          'steps': 'false', // turn-by-turn is handed off to Google Maps
        },
      );

      final data = res.data;
      if (data is! Map || data['code'] != 'Ok') return null;
      final routes = data['routes'];
      if (routes is! List || routes.isEmpty) return null;

      final route = routes.first as Map;
      final rawCoords = (route['geometry'] as Map?)?['coordinates'];
      if (rawCoords is! List || rawCoords.isEmpty) return null;

      final points = <LatLng>[];
      for (final c in rawCoords) {
        if (c is List && c.length >= 2) {
          // GeoJSON is [lng, lat] — flip it back.
          points.add(LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()));
        }
      }
      if (points.isEmpty) return null;

      final result = RouteResult(
        points: points,
        distanceMeters: (route['distance'] as num?)?.toDouble() ?? 0,
        durationSeconds: (route['duration'] as num?)?.toDouble() ?? 0,
      );
      _cache[key] = result;
      return result;
    } catch (e) {
      if (kDebugMode) debugPrint('[route] unavailable: $e');
      return null; // caller draws a straight line instead
    }
  }
}

final routeServiceProvider = Provider<RouteService>((ref) => RouteService());

/// Road route for a leg of the job. Null when routing is unavailable.
final routeProvider = FutureProvider.autoDispose
    .family<RouteResult?, ({LatLng from, LatLng to})>((ref, leg) {
  final link = ref.keepAlive();
  Future.delayed(const Duration(minutes: 5), link.close);
  return ref.watch(routeServiceProvider).fetch(from: leg.from, to: leg.to);
});
