class Shipment {
  final String id;
  final String trackingNumber;
  final String status;
  final String senderName;
  final String senderPhone;
  final String recipientName;
  final String recipientPhone;
  final String pickupAddress;
  final String? pickupCity;
  final String? pickupNotes;
  final double pickupLat;
  final double pickupLng;
  final String deliveryAddress;
  final String? deliveryCity;
  final String? deliveryNotes;
  final double deliveryLat;
  final double deliveryLng;
  final String parcelDescription;
  final String? parcelCategory;
  final double parcelWeightKg;
  final bool isFragile;
  final bool requiresSignature;
  final double distanceKm;
  final double riderEarnings;
  final double totalPrice;
  final String currency;
  final String? paymentStatus;
  final bool isPremierCustomer;
  final DateTime createdAt;
  final DateTime? deliveredAt;

  const Shipment({
    required this.id, required this.trackingNumber, required this.status,
    required this.senderName, required this.senderPhone,
    required this.recipientName, required this.recipientPhone,
    required this.pickupAddress, this.pickupCity, this.pickupNotes,
    required this.pickupLat, required this.pickupLng,
    required this.deliveryAddress, this.deliveryCity, this.deliveryNotes,
    required this.deliveryLat, required this.deliveryLng,
    required this.parcelDescription, this.parcelCategory, required this.parcelWeightKg,
    required this.isFragile, required this.requiresSignature,
    required this.distanceKm, required this.riderEarnings, required this.totalPrice,
    required this.currency, this.paymentStatus = null,
    this.isPremierCustomer = false, required this.createdAt, this.deliveredAt,
  });

  factory Shipment.fromJson(Map<String, dynamic> j) {
    double d(v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);
    DateTime? t(v) => v == null ? null : DateTime.tryParse('$v');
    return Shipment(
      id: j['id'],
      trackingNumber: j['tracking_number'] ?? '',
      status: j['status'] ?? 'assigned',
      senderName: j['sender_name'] ?? '',
      senderPhone: j['sender_phone'] ?? '',
      recipientName: j['recipient_name'] ?? '',
      recipientPhone: j['recipient_phone'] ?? '',
      pickupAddress: j['pickup_address'] ?? '',
      pickupCity: j['pickup_city'],
      pickupNotes: j['pickup_notes'],
      pickupLat: d(j['pickup_lat']),
      pickupLng: d(j['pickup_lng']),
      deliveryAddress: j['delivery_address'] ?? '',
      deliveryCity: j['delivery_city'],
      deliveryNotes: j['delivery_notes'],
      deliveryLat: d(j['delivery_lat']),
      deliveryLng: d(j['delivery_lng']),
      parcelDescription: j['parcel_description'] ?? '',
      parcelCategory: j['parcel_category'],
      parcelWeightKg: d(j['parcel_weight_kg']),
      isFragile: j['is_fragile'] == true,
      requiresSignature: j['requires_signature'] == true,
      distanceKm: d(j['distance_km']),
      riderEarnings: d(j['rider_earnings']),
      totalPrice: d(j['total_price']),
      currency: j['currency'] ?? 'RWF',
      paymentStatus: j['payment_status']?.toString(),
      isPremierCustomer: j['customer_type']?.toString() == 'premier' ||
          j['contract_customer'] == true,
      createdAt: t(j['created_at']) ?? DateTime.now(),
      deliveredAt: t(j['delivered_at']),
    );
  }
}

/// A shipment currently available for self-assignment.
/// Unlike a dispatch assignment, it has no expiry and is claimed directly
/// from the available shipment pool.
class OpenShipment {
  final Shipment shipment;
  final String paymentStatus;
  final bool isPremierCustomer;

  const OpenShipment({
    required this.shipment,
    required this.paymentStatus,
    required this.isPremierCustomer,
  });

  factory OpenShipment.fromJson(Map<String, dynamic> j) {
    final rawPayment = j['payment_status']?.toString() ?? 'unpaid';
    final premier = j['customer_type']?.toString() == 'premier' ||
        j['contract_customer'] == true;
    return OpenShipment(
      shipment: Shipment.fromJson(j),
      paymentStatus: rawPayment,
      isPremierCustomer: premier,
    );
  }
}

/// A job offer awaiting accept/reject. Expires ~15 minutes after dispatch.
class Assignment {
  final String id;
  final String shipmentId;
  final String status;
  final DateTime? expiresAt;
  final Shipment? shipment;

  const Assignment({
    required this.id, required this.shipmentId, required this.status,
    this.expiresAt, this.shipment,
  });

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now());

  factory Assignment.fromJson(Map<String, dynamic> j) {
    final raw = j['shipment'];
    return Assignment(
      id: j['id'],
      shipmentId: j['shipment_id'] ?? raw?['id'] ?? '',
      status: j['status'] ?? 'offered',
      expiresAt: j['expires_at'] == null ? null : DateTime.tryParse('${j['expires_at']}'),
      shipment: raw is Map ? Shipment.fromJson(Map<String, dynamic>.from(raw)) : null,
    );
  }
}
