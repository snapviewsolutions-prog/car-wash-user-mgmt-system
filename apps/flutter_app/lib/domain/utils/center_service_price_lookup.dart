import '../entities/center_service_price.dart';
import '../entities/job.dart';
import '../entities/job_types.dart';
import '../entities/vehicle_types.dart';

String vehicleTypePriceKey(String? vehicleType) {
  if (vehicleType == null || vehicleType.trim().isEmpty) {
    return VehicleTypes.others;
  }
  final trimmed = vehicleType.trim();
  if (VehicleTypes.predefined.contains(trimmed)) {
    return trimmed;
  }
  return VehicleTypes.others;
}

num lookupCenterServicePrice(
  List<CenterServicePrice> prices, {
  required String? vehicleType,
  required String? jobType,
}) {
  if (jobType == null || !JobTypes.all.contains(jobType)) {
    return 0;
  }
  final vtKey = vehicleTypePriceKey(vehicleType);
  for (final entry in prices) {
    if (entry.vehicleType == vtKey && entry.jobType == jobType) {
      return entry.price ?? 0;
    }
  }
  return 0;
}

num lookupPriceForJob(List<CenterServicePrice> prices, Job job) {
  return lookupCenterServicePrice(
    prices,
    vehicleType: job.vehicleType,
    jobType: job.jobType,
  );
}

num suggestedTotalForJobPrices(List<Job> jobs, List<CenterServicePrice> prices) {
  num total = 0;
  for (final job in jobs) {
    final stored = job.price;
    if (stored != null) {
      total += stored;
    } else {
      total += lookupPriceForJob(prices, job);
    }
  }
  return total;
}
