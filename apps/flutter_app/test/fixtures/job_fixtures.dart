import 'package:flutter_app/domain/entities/job.dart';

Job testJob({
  String jobId = 'job-1',
  String enterpriseId = 'ent-1',
  String centerId = 'center-1',
  String vehicleId = 'veh-1',
  String status = 'Queued',
  String? registrationNumber = 'KA01AB1234',
  String? bayId,
  num? price,
  String? make = 'Hyundai',
  String? model = 'i20',
  String? jobType = 'Full Wash',
  String? createdAt,
  String? startedAt,
  String? completedAt,
  String? cancelledAt,
  int? queuePosition,
}) {
  return Job(
    jobId: jobId,
    enterpriseId: enterpriseId,
    centerId: centerId,
    vehicleId: vehicleId,
    status: status,
    registrationNumber: registrationNumber,
    bayId: bayId,
    price: price,
    make: make,
    model: model,
    jobType: jobType,
    createdAt: createdAt,
    startedAt: startedAt,
    completedAt: completedAt,
    cancelledAt: cancelledAt,
    queuePosition: queuePosition,
  );
}
