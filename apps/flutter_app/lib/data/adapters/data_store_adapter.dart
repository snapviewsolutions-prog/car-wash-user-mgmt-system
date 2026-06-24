import '../../domain/entities/bootstrap.dart';
import '../../domain/entities/job.dart';
import '../../domain/entities/job_image.dart';
import '../../domain/entities/user.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/entities/vehicle_lookup.dart';

abstract class DataStoreAdapter {
  Future<Bootstrap> getBootstrap(String enterpriseId);

  Future<List<Job>> listJobs({String? centerId, String? status});

  Future<List<Job>> listLiveQueue({required String centerId});

  Future<Job> getJob(String jobId);

  Future<Job> createJob({
    required String vehicleId,
    required String centerId,
    String? bayId,
    String? technicianId,
    num? price,
    String? make,
    String? model,
    String? color,
    String? vehicleType,
    String? jobType,
    String? deliveryDeadlineTime,
  });

  Future<Job> patchJob(
    String jobId, {
    String? status,
    String? bayId,
    String? technicianId,
    num? price,
    String? jobType,
    String? paymentMethod,
    num? amountPaid,
    num? cashAmount,
    num? upiAmount,
  });

  Future<List<Vehicle>> listVehicles({String? registrationNumber});

  Future<VehicleLookup?> lookupVehicleByRegistration(String registrationNumber);

  Future<List<JobImageRef>> listVehicleImages(String vehicleId, {int limit = 20});

  Future<JobImageContent> getJobImageContent(String jobId, String imageId);

  Future<Vehicle> createVehicle({
    required String registrationNumber,
    String? centerId,
    String? make,
    String? model,
    String? color,
    String? vehicleType,
    String? ownerName,
    String? ownerPhone,
  });

  Future<Vehicle> updateVehicle(
    String vehicleId, {
    String? centerId,
    String? make,
    String? model,
    String? color,
    String? vehicleType,
    String? ownerName,
    String? ownerPhone,
  });

  Future<List<WashCenter>> listCenters();

  Future<List<User>> listUsers();
}
