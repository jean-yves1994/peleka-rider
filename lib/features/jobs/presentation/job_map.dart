import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/api/route_service.dart';
import '../../../core/theme/app_theme.dart';

/// Job map: road route, live rider position, and a hand-off to real
/// turn-by-turn navigation.
///
/// Deliberately NOT turn-by-turn itself. Riders keep Google Maps or Waze in a
/// phone mount for guidance — this map answers "where am I relative to the
/// drop, and what shape is the trip", then gets out of the way.
class JobMap extends ConsumerStatefulWidget {
  final LatLng pickup;
  final LatLng delivery;

  /// True before collection (route to pickup), false after (route to delivery).
  final bool headingToPickup;

  /// Opens Google Maps / Waze for the active leg.
  final VoidCallback onNavigate;
  final bool readOnly;

  const JobMap({
    super.key,
    required this.pickup,
    required this.delivery,
    required this.headingToPickup,
    required this.onNavigate,
    this.readOnly = false,
  });

  @override
  ConsumerState<JobMap> createState() => _JobMapState();
}

class _JobMapState extends ConsumerState<JobMap> {
  final MapController _map = MapController();
  StreamSubscription<Position>? _positionSub;
  LatLng? _riderPosition;
  double _riderHeading = 0;
  bool _didInitialFit = false;

  @override
  void initState() {
    super.initState();
    if (!widget.readOnly) _startTrackingRider();
  }

  @override
  void didUpdateWidget(JobMap old) {
    super.didUpdateWidget(old);
    // The leg flipped (parcel collected) — refit so the new destination shows.
    if (old.headingToPickup != widget.headingToPickup || old.readOnly != widget.readOnly) _didInitialFit = false;
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    super.dispose();
  }

  /// Rider's own position, purely for the marker on this screen.
  ///
  /// Separate from LocationService, which pings the backend for the admin live
  /// map and the customer's tracking screen. Reading the stream directly here
  /// keeps the marker smooth without changing ping frequency.
  Future<void> _startTrackingRider() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return; // no marker — the rest of the map still works
      }
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).listen((pos) {
        if (!mounted) return;
        setState(() {
          _riderPosition = LatLng(pos.latitude, pos.longitude);
          // heading is -1 when the device can't determine it (stationary)
          if (pos.heading >= 0) _riderHeading = pos.heading;
        });
      }, onError: (_) {/* keep the map usable if GPS drops */});
    } catch (_) {
      // Location unavailable — pins and route still render.
    }
  }

  LatLng get _target => widget.headingToPickup ? widget.pickup : widget.delivery;

  void _fitToRoute(List<LatLng> routePoints) {
    if (_didInitialFit || !mounted) return;
    _didInitialFit = true;

    // Fit the active leg only. Showing the future drop-off in the initial
    // camera bounds makes it look like the rider should head there already.
    final points = <LatLng>[
      ...routePoints,
      _target,
      if (_riderPosition != null) _riderPosition!,
    ];

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _map.fitCamera(CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.fromLTRB(40, 40, 40, 70),
        ));
      } catch (_) {/* bounds can fail on identical points */}
    });
  }

  void _recenterOnRider() {
    final me = _riderPosition;
    if (me == null) {
      _map.move(_target, 15);
      return;
    }
    try {
      _map.fitCamera(CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([me, _target]),
        padding: const EdgeInsets.fromLTRB(50, 50, 50, 80),
      ));
    } catch (_) {
      _map.move(me, 15);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Always route from the rider's live position. Before pickup, the target
    // is the sender; only after pickup confirmation does it switch to the
    // recipient. Never draw a pickup-to-delivery route as a pre-pickup route.
    final leg = (
      from: widget.readOnly ? widget.pickup : (_riderPosition ?? widget.pickup),
      to: widget.readOnly ? widget.delivery : _target,
    );
    final routeAsync = ref.watch(routeProvider(leg));
    final route = routeAsync.valueOrNull;

    // A straight-line approximation is shown only for the CURRENT leg.
    // It is dashed and never implies that the rider should go to the future
    // delivery destination before collecting the parcel.
    final linePoints = route?.points ?? [leg.from, leg.to];
    final isRealRoute = route != null;

    if (isRealRoute) _fitToRoute(route.points);

    return Stack(children: [
      FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: _target,
          initialZoom: 14,
          interactionOptions: InteractionOptions(
            flags: widget.readOnly
                ? InteractiveFlag.none
                : (InteractiveFlag.pinchZoom |
                    InteractiveFlag.drag |
                    InteractiveFlag.doubleTapZoom),
          ),
        ),
        children: [
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.example.peleka_rider',
          ),
          PolylineLayer(polylines: [
            // White casing underneath makes the route legible over busy map
            // detail — the same trick Google Maps uses.
            if (isRealRoute)
              Polyline(
                points: linePoints,
                strokeWidth: 8,
                color: Colors.white.withValues(alpha: 0.9),
              ),
            Polyline(
              points: linePoints,
              strokeWidth: isRealRoute ? 5 : 3,
              color: isRealRoute
                  ? AppColors.charcoal
                  : AppColors.charcoal.withValues(alpha: 0.4),
              // Dashed while it's only an approximation, so the rider can tell
              // at a glance that it isn't a real route.
              pattern: isRealRoute
                  ? const StrokePattern.solid()
                  : StrokePattern.dashed(segments: const [8, 6]),
            ),
          ]),
          MarkerLayer(markers: [
            Marker(
              point: widget.pickup,
              width: 38,
              height: 38,
              child: _pin(AppColors.charcoal, Icons.trip_origin,
                  dimmed: !widget.headingToPickup),
            ),
            if (!widget.headingToPickup)
              Marker(
                point: widget.delivery,
                width: 38,
                height: 38,
                child: _pin(AppColors.black, Icons.location_on),
              ),
            if (!widget.readOnly && _riderPosition != null)
              Marker(
                point: _riderPosition!,
                width: 44,
                height: 44,
                child: _RiderMarker(heading: _riderHeading),
              ),
          ]),
        ],
      ),

      // Distance + ETA along the actual road
      if (!widget.readOnly && route != null)
        Positioned(
          left: 12,
          top: 12,
          child: _Pill(
            icon: Icons.route,
            text: '${route.distanceLabel} · ${route.durationLabel}',
          ),
        ),
      if (!widget.readOnly && routeAsync.isLoading)
        const Positioned(
          left: 12,
          top: 12,
          child: _Pill(icon: Icons.route, text: 'Finding route…'),
        ),

      // Recenter — riders pan around, and getting back shouldn't be fiddly
      if (!widget.readOnly) Positioned(
        right: 12,
        top: 12,
        child: _RoundButton(
          icon: _riderPosition != null ? Icons.my_location : Icons.place,
          onPressed: _recenterOnRider,
        ),
      ),

      if (!widget.readOnly) Positioned(
        right: 12,
        bottom: 12,
        child: FloatingActionButton.extended(
          heroTag: 'nav',
          backgroundColor: AppColors.black,
          onPressed: widget.onNavigate,
          icon: const Icon(Icons.navigation, color: Colors.white, size: 18),
          label: Text(
            'Navigate to ${widget.headingToPickup ? "Pickup" : "Delivery"}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _pin(Color c, IconData i, {bool dimmed = false}) => Opacity(
        opacity: dimmed ? 0.4 : 1,
        child: Container(
          decoration: BoxDecoration(
            color: c,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: [
              BoxShadow(
                color: c.withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(i, color: Colors.white, size: 16),
        ),
      );
}

/// Rider's own position — a navigation-style arrow that rotates with heading,
/// so it reads differently from the pickup and delivery pins.
class _RiderMarker extends StatelessWidget {
  final double heading;
  const _RiderMarker({required this.heading});

  @override
  Widget build(BuildContext context) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.black.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
          ),
          Transform.rotate(
            angle: heading * math.pi / 180,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: AppColors.black,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(Icons.navigation, color: Colors.white, size: 13),
            ),
          ),
        ],
      );
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Pill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: AppColors.charcoal),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(
              fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.charcoal)),
        ]),
      );
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  const _RoundButton({required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 3,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 18, color: AppColors.charcoal),
          ),
        ),
      );
}
