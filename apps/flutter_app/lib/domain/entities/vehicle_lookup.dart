import '../entities/vehicle.dart';

class VehicleLookup {
  const VehicleLookup({
    required this.vehicle,
    this.customerName,
    this.customerPhone,
  });

  final Vehicle vehicle;
  final String? customerName;
  final String? customerPhone;

  factory VehicleLookup.fromJson(Map<String, dynamic> json) {
    final customer = json['customer'] as Map<String, dynamic>?;
    return VehicleLookup(
      vehicle: Vehicle.fromJson(json['vehicle'] as Map<String, dynamic>),
      customerName: customer?['name'] as String?,
      customerPhone: customer?['phone'] as String?,
    );
  }
}
