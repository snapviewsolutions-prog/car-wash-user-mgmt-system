class Vehicle {
  const Vehicle({
    required this.vehicleId,
    required this.enterpriseId,
    required this.registrationNumber,
    this.centerId,
    this.make,
    this.model,
    this.color,
    this.vehicleType,
    this.ownerName,
    this.ownerPhone,
    this.patronId,
    this.loyaltyTier,
  });

  final String vehicleId;
  final String enterpriseId;
  final String registrationNumber;
  final String? centerId;
  final String? make;
  final String? model;
  final String? color;
  final String? vehicleType;
  final String? ownerName;
  final String? ownerPhone;
  final String? patronId;
  final String? loyaltyTier;

  factory Vehicle.fromJson(Map<String, dynamic> json) {
    return Vehicle(
      vehicleId: json['vehicleId'] as String,
      enterpriseId: json['enterpriseId'] as String,
      registrationNumber: json['registrationNumber'] as String,
      centerId: json['centerId'] as String?,
      make: json['make'] as String?,
      model: json['model'] as String?,
      color: json['color'] as String?,
      vehicleType: json['vehicleType'] as String?,
      ownerName: json['ownerName'] as String?,
      ownerPhone: json['ownerPhone'] as String?,
      patronId: json['patronId'] as String?,
      loyaltyTier: json['loyaltyTier'] as String?,
    );
  }
}
