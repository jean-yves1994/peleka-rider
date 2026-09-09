class RiderUser {
  final String id;
  final String? email;
  final String? phone;
  final String fullName;
  final String role;
  final String status;
  final String? vehicleType;
  final String? vehiclePlate;
  final double ratingAvg;
  final int ratingCount;
  final int completedJobs;

  const RiderUser({
    required this.id, this.email, this.phone, required this.fullName,
    required this.role, required this.status, this.vehicleType, this.vehiclePlate,
    this.ratingAvg = 0, this.ratingCount = 0, this.completedJobs = 0,
  });

  factory RiderUser.fromJson(Map<String, dynamic> j) {
    double d(v) => v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);
    int i(v) => v == null ? 0 : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);
    return RiderUser(
      id: j['id'],
      email: j['email'],
      phone: j['phone'],
      fullName: j['full_name'] ?? '',
      role: j['role'] ?? 'rider',
      status: j['status'] ?? 'offline',
      vehicleType: j['vehicle_type'],
      vehiclePlate: j['vehicle_plate'],
      ratingAvg: d(j['rating_avg']),
      ratingCount: i(j['rating_count']),
      completedJobs: i(j['completed_jobs']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id, 'email': email, 'phone': phone, 'full_name': fullName,
        'role': role, 'status': status, 'vehicle_type': vehicleType,
        'vehicle_plate': vehiclePlate, 'rating_avg': ratingAvg,
        'rating_count': ratingCount, 'completed_jobs': completedJobs,
      };
}
