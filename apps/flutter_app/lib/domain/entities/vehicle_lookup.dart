import '../entities/vehicle.dart';

class VehicleLookup {
  const VehicleLookup({
    required this.vehicle,
    this.customerName,
    this.customerPhone,
    this.loyaltyTier,
  });

  final Vehicle vehicle;
  final String? customerName;
  final String? customerPhone;
  final String? loyaltyTier;

  factory VehicleLookup.fromJson(Map<String, dynamic> json) {
    final customer = json['customer'] as Map<String, dynamic>?;
    return VehicleLookup(
      vehicle: Vehicle.fromJson(json['vehicle'] as Map<String, dynamic>),
      customerName: customer?['name'] as String?,
      customerPhone: customer?['phone'] as String?,
      loyaltyTier: json['loyaltyTier'] as String? ??
          (json['vehicle'] as Map<String, dynamic>?)?['loyaltyTier'] as String?,
    );
  }
}
