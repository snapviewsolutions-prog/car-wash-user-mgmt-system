import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../domain/entities/bootstrap.dart';
import '../../../domain/entities/job.dart';
import '../../../domain/entities/job_image.dart';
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
    try {
      final response = await _client.dio.get<Map<String, dynamic>>(
        '/enterprise/$enterpriseId/bootstrap',
      );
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
  Future<List<Job>> listJobs({String? centerId, String? status}) async {
    try {
      final response = await _client.dio.get<List<dynamic>>(
        '/jobs',
        queryParameters: {
          'centerId': ?centerId,
          'status': ?status,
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
}
