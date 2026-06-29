import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import '../images/job_image_service.dart';
import 'job_service.dart';

String _jobIdFromPath(String raw) => Uri.decodeComponent(raw);

Router createJobRouter({
  required JobService jobService,
  required JobImageService jobImageService,
  required AuthService authService,
}) {
  final router = Router();

  router.get(
    '/queue',
    withAuth(
      authService: authService,
      handler: (Request request) async {
        try {
          final centerId = request.url.queryParameters['centerId'];
          if (centerId == null || centerId.isEmpty) {
            return jsonResponse(400, {'error': 'centerId is required'});
          }

          final jobs = await jobService.getLiveQueue(
            request.auth,
            centerId: centerId,
          );

          return jsonResponse(200, jobs);
        } on JobValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        }
      },
    ),
  );

  router.get(
    '/',
    withAuth(
      authService: authService,
      handler: (Request request) async {
        try {
          final centerId = request.url.queryParameters['centerId'];
          final status = request.url.queryParameters['status'];
          final vehicleId = request.url.queryParameters['vehicleId'];

          final jobs = await jobService.listJobs(
            request.auth,
            centerId: centerId,
            status: status,
            vehicleId: vehicleId,
          );

          return jsonResponse(200, jobs);
        } on JobValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        }
      },
    ),
  );

  router.post(
    '/',
    withAuth(
      authService: authService,
      handler: (Request request) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final vehicleId = body['vehicleId'] as String?;
          final centerId = body['centerId'] as String?;
          final technicianId = body['technicianId'] as String?;
          final price = body['price'];
          final make = body['make'] as String?;
          final model = body['model'] as String?;
          final color = body['color'] as String?;
          final vehicleType = body['vehicleType'] as String?;
          final jobType = body['jobType'] as String?;
          final deliveryDeadlineTime = body['deliveryDeadlineTime'] as String?;
          final requestedDeliveryAt = body['requestedDeliveryAt'] as String?;
          final insertAfterJobId = body['insertAfterJobId'] as String?;

          if (vehicleId == null || vehicleId.isEmpty) {
            return jsonResponse(400, {'error': 'vehicleId is required'});
          }
          if (centerId == null || centerId.isEmpty) {
            return jsonResponse(400, {'error': 'centerId is required'});
          }

          final job = await jobService.createJob(
            auth: request.auth,
            vehicleId: vehicleId,
            centerId: centerId,
            technicianId: technicianId,
            price: price is num ? price : num.tryParse(price?.toString() ?? ''),
            make: make,
            model: model,
            color: color,
            vehicleType: vehicleType,
            jobType: jobType,
            deliveryDeadlineTime: deliveryDeadlineTime,
            requestedDeliveryAtIso: requestedDeliveryAt,
            insertAfterJobId: insertAfterJobId,
          );

          return jsonResponse(201, job);
        } on JobValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  router.get('/<jobId>', (Request request, String jobId) async {
    jobId = _jobIdFromPath(jobId);
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final job = await jobService.getJob(authedRequest.auth, jobId);
          return jsonResponse(200, job);
        } on JobNotFoundException {
          return jsonResponse(404, {
            'error': 'Job not found',
            'jobId': jobId,
          });
        }
      },
    );
  });

  router.patch('/<jobId>', (Request request, String jobId) async {
    jobId = _jobIdFromPath(jobId);
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final status = body['status'] as String?;
          final bayId = body['bayId'] as String?;
          final technicianId = body['technicianId'] as String?;
          final price = body['price'];
          final jobType = body['jobType'] as String?;
          final paymentMethod = body['paymentMethod'] as String?;
          final amountPaid = body['amountPaid'];
          final cashAmount = body['cashAmount'];
          final upiAmount = body['upiAmount'];

          final job = await jobService.patchJob(
            auth: authedRequest.auth,
            jobId: jobId,
            status: status,
            bayId: bayId,
            technicianId: technicianId,
            price: price is num ? price : num.tryParse(price?.toString() ?? ''),
            jobType: jobType,
            paymentMethod: paymentMethod,
            amountPaid: amountPaid is num
                ? amountPaid
                : num.tryParse(amountPaid?.toString() ?? ''),
            cashAmount: cashAmount is num
                ? cashAmount
                : num.tryParse(cashAmount?.toString() ?? ''),
            upiAmount: upiAmount is num
                ? upiAmount
                : num.tryParse(upiAmount?.toString() ?? ''),
            clearBayId: body.containsKey('bayId') && body['bayId'] == null,
            clearTechnicianId:
                body.containsKey('technicianId') && body['technicianId'] == null,
          );

          return jsonResponse(200, job);
        } on JobNotFoundException {
          return jsonResponse(404, {
            'error': 'Job not found',
            'jobId': jobId,
          });
        } on JobTransitionException catch (error) {
          return jsonResponse(409, {
            'error': error.message,
            'fromStatus': error.fromStatus,
            'toStatus': error.toStatus,
          });
        } on JobValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    );
  });

  router.get('/<jobId>/images', (Request request, String jobId) async {
    jobId = _jobIdFromPath(jobId);
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final images = await jobImageService.listImagesForJob(
            authedRequest.auth,
            jobId,
          );
          return jsonResponse(200, images);
        } on JobNotFoundException {
          return jsonResponse(404, {
            'error': 'Job not found',
            'jobId': jobId,
          });
        }
      },
    );
  });

  router.get('/<jobId>/images/<imageId>', (Request request, String jobId, String imageId) async {
    jobId = _jobIdFromPath(jobId);
    imageId = Uri.decodeComponent(imageId);
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final image = await jobImageService.getJobImageContent(
            authedRequest.auth,
            jobId,
            imageId,
          );
          return jsonResponse(200, image);
        } on JobNotFoundException {
          return jsonResponse(404, {
            'error': 'Job not found',
            'jobId': jobId,
          });
        } on JobImageNotFoundException {
          return jsonResponse(404, {
            'error': 'Image not found',
            'imageId': imageId,
          });
        }
      },
    );
  });

  router.post('/<jobId>/images', (Request request, String jobId) async {
    jobId = _jobIdFromPath(jobId);
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final contentBase64 = body['contentBase64'] as String?;
          final segment = body['segment'] as String?;
          final contentType = body['contentType'] as String?;

          if (contentBase64 == null || contentBase64.isEmpty) {
            return jsonResponse(400, {'error': 'contentBase64 is required'});
          }
          if (segment == null || segment.isEmpty) {
            return jsonResponse(400, {'error': 'segment is required'});
          }

          List<int> content;
          try {
            content = base64Decode(contentBase64);
          } on FormatException {
            return jsonResponse(400, {'error': 'contentBase64 is invalid'});
          }

          final image = await jobImageService.uploadJobImage(
            auth: authedRequest.auth,
            jobId: jobId,
            content: content,
            segment: segment,
            contentType: contentType,
          );

          return jsonResponse(201, image);
        } on JobNotFoundException {
          return jsonResponse(404, {
            'error': 'Job not found',
            'jobId': jobId,
          });
        } on JobImageValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    );
  });

  return router;
}
