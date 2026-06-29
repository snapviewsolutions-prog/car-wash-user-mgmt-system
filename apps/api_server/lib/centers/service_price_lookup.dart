import '../jobs/job_types.dart';
import '../vehicles/vehicle_types.dart';

class ServicePriceLookup {
  ServicePriceLookup._();

  static const matrixVehicleTypes = [
    VehicleTypes.hatchback,
    VehicleTypes.bike,
    VehicleTypes.sedan,
    VehicleTypes.suv,
    VehicleTypes.miniSuv,
    VehicleTypes.others,
  ];

  static String vehicleTypeKey(String? vehicleType) {
    if (vehicleType == null || vehicleType.trim().isEmpty) {
      return VehicleTypes.others;
    }
    final trimmed = vehicleType.trim();
    if (VehicleTypes.predefined.contains(trimmed)) {
      return trimmed;
    }
    return VehicleTypes.others;
  }

  static bool isValidMatrixVehicleType(String value) =>
      matrixVehicleTypes.contains(value);

  static num priceFromEntries(
    List<Map<String, dynamic>> entries, {
    required String? vehicleType,
    required String? jobType,
  }) {
    if (jobType == null || !JobTypes.isValid(jobType)) {
      return 0;
    }
    final vtKey = vehicleTypeKey(vehicleType);
    for (final entry in entries) {
      if (entry['vehicleType'] == vtKey && entry['jobType'] == jobType) {
        final price = entry['price'];
        if (price == null) {
          return 0;
        }
        return price is num ? price : num.tryParse(price.toString()) ?? 0;
      }
    }
    return 0;
  }
}
