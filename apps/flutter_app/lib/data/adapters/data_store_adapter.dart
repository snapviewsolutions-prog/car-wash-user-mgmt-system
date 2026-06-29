import '../../domain/entities/bootstrap.dart';
import '../../domain/entities/center_service_price.dart';
import '../../domain/entities/job.dart';
import '../../domain/entities/job_image.dart';
import '../../domain/entities/patron.dart';
import '../../domain/entities/user.dart';
import '../../domain/entities/vehicle.dart';
import '../../domain/entities/vehicle_lookup.dart';

abstract class DataStoreAdapter {
  Future<Bootstrap> getBootstrap(String enterpriseId);

  Future<List<Job>> listJobs({String? centerId, String? status, String? vehicleId});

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
    String? insertAfterJobId,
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

  Future<List<JobImageRef>> listJobImages(String jobId);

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

  Future<WashCenter> createCenter({required String name});

  Future<WashCenter> updateCenter({required String centerId, required String name});

  Future<void> deleteCenter(String centerId);

  Future<Bay> createBay({required String centerId, required String label});

  Future<Bay> updateBay({
    required String centerId,
    required String bayId,
    String? label,
    bool? isActive,
  });

  Future<void> deleteBay({required String centerId, required String bayId});

  Future<List<CenterServicePrice>> listCenterServicePrices(String centerId);

  Future<List<CenterServicePrice>> replaceCenterServicePrices({
    required String centerId,
    required List<CenterServicePrice> prices,
  });

  Future<Map<String, dynamic>> createDeviceEnrollment();

  Future<List<User>> listUsers();

  Future<User> createUser({
    required String email,
    required String displayName,
    required String password,
    required UserRole role,
    String? centerId,
    bool isActive = true,
  });

  Future<User> updateUser(
    String userId, {
    String? email,
    String? displayName,
    String? password,
    UserRole? role,
    String? centerId,
    bool clearCenterId = false,
    bool? isActive,
  });

  Future<void> deleteUser(String userId);

  Future<List<PatronSummary>> listPatrons({String? phone, String? tier, String? query});

  Future<PatronDetail> getPatron(String patronId);

  Future<List<Vehicle>> listPatronVehicles(String patronId);

  Future<PhoneResolveResult> resolvePhone(String phone);

  Future<PlateLookupResult> lookupPatronByPlate(String registrationNumber);

  Future<void> addSecondaryPhone(String patronId, String phone);

  Future<void> removeSecondaryPhone(String patronId, String phone);

  Future<PatronDetail> changePrimaryPhone(String patronId, String phone);

  Future<PatronDetail> mergePatrons({
    required String sourcePatronId,
    required String targetPatronId,
  });
}
