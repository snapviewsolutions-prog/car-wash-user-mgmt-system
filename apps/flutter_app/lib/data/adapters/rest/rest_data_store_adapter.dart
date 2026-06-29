import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/utils/api_cache_service.dart';
import '../../../domain/entities/bootstrap.dart';
import '../../../domain/entities/center_service_price.dart';
import '../../../domain/entities/job.dart';
import '../../../domain/entities/job_image.dart';
import '../../../domain/entities/patron.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/entities/vehicle.dart';
import '../../../domain/entities/vehicle_lookup.dart';
import '../data_store_adapter.dart';
import 'dio_client.dart';

class RestDataStoreAdapter implements DataStoreAdapter {
  RestDataStoreAdapter(this._client);

  final DioClient _client;

  @override
  Future<Bootstrap> getBootstrap(String enterpriseId) async {
    final cacheKey = ApiCacheService.instance.keyFor('bootstrap', {'enterpriseId': enterpriseId});
    final cached = await ApiCacheService.instance.get<Bootstrap>(
      cacheKey,
      (json) => Bootstrap.fromJson(json),
    );
    if (cached != null) return cached;
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '/enterprise/$enterpriseId/bootstrap',
      );
      await ApiCacheService.instance.put(cacheKey, response.data!);
      return Bootstrap.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<Job>> listLiveQueue({required String centerId}) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/jobs/queue',
        queryParameters: {'centerId': centerId},
      );
      return response.data!
          .map((job) => Job.fromJson(job as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<Job>> listJobs({String? centerId, String? status, String? vehicleId}) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/jobs',
        queryParameters: {
          'centerId': ?centerId,
          'status': ?status,
          'vehicleId': ?vehicleId,
        },
      );
      return response.data!
          .map((job) => Job.fromJson(job as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<Job> getJob(String jobId) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>('/jobs/$jobId');
      return Job.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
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
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/jobs',
        data: {
          'vehicleId': vehicleId,
          'centerId': centerId,
          'bayId': ?bayId,
          'technicianId': ?technicianId,
          'price': ?price,
          'make': ?make,
          'model': ?model,
          'color': ?color,
          'vehicleType': ?vehicleType,
          'jobType': ?jobType,
          'deliveryDeadlineTime': ?deliveryDeadlineTime,
          'insertAfterJobId': ?insertAfterJobId,
        },
      );
      return Job.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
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
  }) async {
    try {
      final response = await _client.dio.patch<Map<String, dynamic>>(
        '/jobs/$jobId',
        data: {
          'status': ?status,
          'bayId': ?bayId,
          'technicianId': ?technicianId,
          'price': ?price,
          'jobType': ?jobType,
          'paymentMethod': ?paymentMethod,
          'amountPaid': ?amountPaid,
          'cashAmount': ?cashAmount,
          'upiAmount': ?upiAmount,
        },
      );
      return Job.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<Vehicle>> listVehicles({String? registrationNumber}) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/vehicles',
        queryParameters: {
          'registrationNumber': ?registrationNumber,
        },
      );
      return response.data!
          .map((vehicle) => Vehicle.fromJson(vehicle as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<VehicleLookup?> lookupVehicleByRegistration(
    String registrationNumber,
  ) async {
    try {
      final response = await _client.dio.get<dynamic>(
        '/vehicles/lookup',
        queryParameters: {'registrationNumber': registrationNumber},
      );
      final data = response.data;
      if (data == null) {
        return null;
      }
      return VehicleLookup.fromJson(data as Map<String, dynamic>);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<JobImageRef>> listVehicleImages(
    String vehicleId, {
    int limit = 20,
  }) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/vehicles/$vehicleId/images',
        queryParameters: {'limit': limit},
      );
      return response.data!
          .map((item) => JobImageRef.fromJson(item as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<JobImageRef>> listJobImages(String jobId) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/jobs/$jobId/images',
      );
      return response.data!
          .map((item) => JobImageRef.fromJson(item as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<JobImageContent> getJobImageContent(String jobId, String imageId) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '/jobs/$jobId/images/$imageId',
      );
      final data = response.data!;
      final base64 = data['contentBase64'] as String;
      return JobImageContent(
        bytes: base64Decode(base64),
        contentType: data['contentType'] as String? ?? 'image/jpeg',
      );
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<Vehicle> createVehicle({
    required String registrationNumber,
    String? centerId,
    String? make,
    String? model,
    String? color,
    String? vehicleType,
    String? ownerName,
    String? ownerPhone,
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/vehicles',
        data: {
          'registrationNumber': registrationNumber,
          'centerId': ?centerId,
          'make': ?make,
          'model': ?model,
          'color': ?color,
          'vehicleType': ?vehicleType,
          'ownerName': ?ownerName,
          'ownerPhone': ?ownerPhone,
        },
      );
      return Vehicle.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<Vehicle> updateVehicle(
    String vehicleId, {
    String? centerId,
    String? make,
    String? model,
    String? color,
    String? vehicleType,
    String? ownerName,
    String? ownerPhone,
  }) async {
    try {
      final response = await _client.dio.put<Map<String, dynamic>>(
        '/vehicles/$vehicleId',
        data: {
          'centerId': ?centerId,
          'make': ?make,
          'model': ?model,
          'color': ?color,
          'vehicleType': ?vehicleType,
          'ownerName': ?ownerName,
          'ownerPhone': ?ownerPhone,
        },
      );
      return Vehicle.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<WashCenter>> listCenters() async {
    try {
      final response = await _client.dio.get<List<dynamic>>('/centers');
      return response.data!
          .map((center) => WashCenter.fromJson(center as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<WashCenter> createCenter({required String name}) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/centers',
        data: {'name': name},
      );
      return WashCenter.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<WashCenter> updateCenter({
    required String centerId,
    required String name,
  }) async {
    try {
      final response = await _client.dio.put<Map<String, dynamic>>(
        '/centers/$centerId',
        data: {'name': name},
      );
      return WashCenter.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<void> deleteCenter(String centerId) async {
    try {
      await _client.deleteNoContent('/centers/$centerId');
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<Bay> createBay({required String centerId, required String label}) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/centers/$centerId/bays',
        data: {'label': label},
      );
      return Bay.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<Bay> updateBay({
    required String centerId,
    required String bayId,
    String? label,
    bool? isActive,
  }) async {
    try {
      final response = await _client.dio.put<Map<String, dynamic>>(
        '/centers/$centerId/bays/$bayId',
        data: {
          if (label != null) 'label': label,
          if (isActive != null) 'isActive': isActive,
        },
      );
      return Bay.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<void> deleteBay({required String centerId, required String bayId}) async {
    try {
      await _client.deleteNoContent('/centers/$centerId/bays/$bayId');
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<CenterServicePrice>> listCenterServicePrices(String centerId) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/centers/$centerId/service-prices',
      );
      return response.data!
          .map(
            (entry) => CenterServicePrice.fromJson(entry as Map<String, dynamic>),
          )
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<CenterServicePrice>> replaceCenterServicePrices({
    required String centerId,
    required List<CenterServicePrice> prices,
  }) async {
    try {
      final response = await _client.dio.put<List<dynamic>>(
        '/centers/$centerId/service-prices',
        data: {
          'prices': prices.map((entry) => entry.toJson()).toList(),
        },
      );
      return response.data!
          .map(
            (entry) => CenterServicePrice.fromJson(entry as Map<String, dynamic>),
          )
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<Map<String, dynamic>> createDeviceEnrollment() async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/enterprise/device-enrollment',
      );
      return response.data!;
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<User>> listUsers() async {
    try {
      final response = await _client.dio.get<List<dynamic>>('/users');
      return response.data!
          .map((user) => User.fromJson(user as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<User> createUser({
    required String email,
    required String displayName,
    required String password,
    required UserRole role,
    String? centerId,
    bool isActive = true,
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/users',
        data: {
          'email': email,
          'displayName': displayName,
          'password': password,
          'role': role.value,
          if (centerId != null) 'centerId': centerId,
          'isActive': isActive,
        },
      );
      return User.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<User> updateUser(
    String userId, {
    String? email,
    String? displayName,
    String? password,
    UserRole? role,
    String? centerId,
    bool clearCenterId = false,
    bool? isActive,
  }) async {
    try {
      final data = <String, dynamic>{
        if (email != null) 'email': email,
        if (displayName != null) 'displayName': displayName,
        if (password != null) 'password': password,
        if (role != null) 'role': role.value,
        if (isActive != null) 'isActive': isActive,
      };
      if (clearCenterId) {
        data['centerId'] = null;
      } else if (centerId != null) {
        data['centerId'] = centerId;
      }

      final response = await _client.dio.put<Map<String, dynamic>>(
        '/users/$userId',
        data: data,
      );
      return User.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<void> deleteUser(String userId) async {
    try {
      await _client.deleteNoContent('/users/$userId');
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<PatronSummary>> listPatrons({
    String? phone,
    String? tier,
    String? query,
  }) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/patrons',
        queryParameters: {
          'phone': ?phone,
          'tier': ?tier,
          'q': ?query,
        },
      );
      return response.data!
          .map((item) => PatronSummary.fromJson(item as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<PatronDetail> getPatron(String patronId) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>('/patrons/$patronId');
      return PatronDetail.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<List<Vehicle>> listPatronVehicles(String patronId) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/patrons/$patronId/vehicles',
      );
      return response.data!
          .map((item) => Vehicle.fromJson(item as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<PhoneResolveResult> resolvePhone(String phone) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '/patrons/resolve-phone',
        queryParameters: {'phone': phone},
      );
      return PhoneResolveResult.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<PlateLookupResult> lookupPatronByPlate(
    String registrationNumber,
  ) async {
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '/patrons/lookup-plate',
        queryParameters: {'registrationNumber': registrationNumber},
      );
      return PlateLookupResult.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<void> addSecondaryPhone(String patronId, String phone) async {
    try {
      await _client.dio.post<void>(
        '/patrons/$patronId/secondary-phones',
        data: {'phone': phone},
      );
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<void> removeSecondaryPhone(String patronId, String phone) async {
    try {
      await _client.deleteNoContent('/patrons/$patronId/secondary-phones/$phone');
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<PatronDetail> changePrimaryPhone(String patronId, String phone) async {
    try {
      final response = await _client.dio.patch<Map<String, dynamic>>(
        '/patrons/$patronId/primary-phone',
        data: {'phone': phone},
      );
      return PatronDetail.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }

  @override
  Future<PatronDetail> mergePatrons({
    required String sourcePatronId,
    required String targetPatronId,
  }) async {
    try {
      final response = await _client.dio.post<Map<String, dynamic>>(
        '/patrons/merge',
        data: {
          'sourcePatronId': sourcePatronId,
          'targetPatronId': targetPatronId,
        },
      );
      return PatronDetail.fromJson(response.data!);
    } on DioException catch (error) {
      throw ApiException(messageFromDio(error), statusCode: error.response?.statusCode);
    }
  }
}
