import 'package:latlong2/latlong.dart';

class Kigali {
  static const String name = 'Kigali';
  static const String currency = 'RWF';
  static const LatLng center = LatLng(-1.9441, 30.0619);
}

/// The rider-facing slice of the shipment state machine.
///
/// Defined once so button labels, the progress rail and proof enforcement
/// can never drift apart.
class RiderFlow {
  static const assigned = 'assigned';
  static const enRoute = 'rider_en_route_to_pickup';
  static const pickedUp = 'picked_up';
  static const inTransit = 'in_transit';
  static const outForDelivery = 'out_for_delivery';
  static const delivered = 'delivered';

  static const _order = [assigned, enRoute, pickedUp, inTransit, outForDelivery, delivered];

  /// The status this job moves to next, or null if it's finished.
  static String? next(String current) {
    final i = _order.indexOf(current);
    if (i < 0 || i >= _order.length - 1) return null;
    return _order[i + 1];
  }

  /// Label for the single primary action, written as the rider would say it.
  static String? nextLabel(String current) => switch (current) {
        assigned => "I'm on my way to pickup",
        enRoute => 'Confirm pickup',
        pickedUp => 'Start transit',
        inTransit => 'Out for delivery',
        outForDelivery => 'Confirm delivery',
        _ => null,
      };

  /// The backend rejects these transitions without a proof photo, so the app
  /// captures and uploads one first.
  static String? requiredProofFor(String nextStatus) => switch (nextStatus) {
        pickedUp => 'pickup_photo',
        delivered => 'delivery_photo',
        _ => null,
      };

  static bool isActive(String status) => _order.contains(status) && status != delivered;
}
