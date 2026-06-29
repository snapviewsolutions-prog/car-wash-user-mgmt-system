import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import '../images/job_image_service.dart';
import 'vehicle_service.dart';

Router createVehicleRouter({
  required VehicleService vehicleService,
  required JobImageService jobImageService,
  required AuthService authService,
}) {
  final router = Router();

  router.get(
    '/lookup',
    withAuth(
      authService: authService,
      handler: (Request request) async {
        final registrationNumber =
            request.url.queryParameters['registrationNumber'];
        if (registrationNumber == null ||
            registrationNumber.trim().isEmpty) {
          return jsonResponse(422, {
            'error': 'registrationNumber query parameter is required',
          });
        }

        final hit = await vehicleService.lookupByRegistration(
          request.auth,
          registrationNumber,
        );

        if (hit == null) {
          return jsonResponse(200, null);
        }

        return jsonResponse(200, hit);
      },
    ),
  );

  router.get(
    '/',
    withAuth(
      authService: authService,
      handler: (Request request) async {
        final registrationNumber =
            request.url.queryParameters['registrationNumber'];
        final centerId = request.url.queryParameters['centerId'];

        final vehicles = await vehicleService.listVehicles(
          request.auth,
          registrationNumber: registrationNumber,
          centerId: centerId,
        );

        return jsonResponse(200, vehicles);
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
          final registrationNumber = body['registrationNumber'] as String?;
          final centerId = body['centerId'] as String?;
          final make = body['make'] as String?;
          final model = body['model'] as String?;
          final color = body['color'] as String?;
          final vehicleType = body['vehicleType'] as String?;
          final ownerName = body['ownerName'] as String?;
          final ownerPhone = body['ownerPhone'] as String?;

          if (registrationNumber == null || registrationNumber.trim().isEmpty) {
            return jsonResponse(400, {'error': 'registrationNumber is required'});
          }

          final vehicle = await vehicleService.createVehicle(
            auth: request.auth,
            registrationNumber: registrationNumber,
            centerId: centerId,
            make: make,
            model: model,
            color: color,
            vehicleType: vehicleType,
            ownerName: ownerName,
            ownerPhone: ownerPhone,
          );

          return jsonResponse(201, vehicle);
        } on VehicleValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on VehicleConflictException catch (error) {
          return jsonResponse(409, {'error': error.message});
        } on VehiclePhoneConflictException catch (error) {
          return jsonResponse(409, {
            'code': 'PHONE_IS_SECONDARY',
            'error':
                'This number is a secondary contact for ${error.displayName ?? 'another customer'}. '
                'Remove it from secondary or add the vehicle to the existing account.',
            'existingPatronId': error.existingPatronId,
            'displayName': error.displayName,
            'maskedPrimaryPhone': error.maskedPrimaryPhone,
          });
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  router.get('/<vehicleId>/images', (Request request, String vehicleId) async {
    vehicleId = Uri.decodeComponent(vehicleId);
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final limitParam = request.url.queryParameters['limit'];
          final limit = limitParam == null ? 20 : int.tryParse(limitParam) ?? 20;

          await vehicleService.getVehicle(authedRequest.auth, vehicleId);

          final images = await jobImageService.listImagesForVehicle(
            authedRequest.auth,
            vehicleId,
            limit: limit,
          );
          return jsonResponse(200, images);
        } on VehicleNotFoundException {
          return jsonResponse(404, {
            'error': 'Vehicle not found',
            'vehicleId': vehicleId,
          });
        } on JobImageValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        }
      },
    );
  });

  router.get('/<vehicleId>', (Request request, String vehicleId) async {
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final vehicle =
              await vehicleService.getVehicle(authedRequest.auth, vehicleId);
          return jsonResponse(200, vehicle);
        } on VehicleNotFoundException {
          return jsonResponse(404, {
            'error': 'Vehicle not found',
            'vehicleId': vehicleId,
          });
        }
      },
    );
  });

  router.put('/<vehicleId>', (Request request, String vehicleId) async {
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;

          final vehicle = await vehicleService.updateVehicle(
            auth: authedRequest.auth,
            vehicleId: vehicleId,
            registrationNumber: body['registrationNumber'] as String?,
            centerId: body['centerId'] as String?,
            make: body['make'] as String?,
            model: body['model'] as String?,
            color: body['color'] as String?,
            vehicleType: body['vehicleType'] as String?,
            ownerName: body['ownerName'] as String?,
            ownerPhone: body['ownerPhone'] as String?,
            clearCenterId:
                body.containsKey('centerId') && body['centerId'] == null,
          );

          return jsonResponse(200, vehicle);
        } on VehicleNotFoundException {
          return jsonResponse(404, {
            'error': 'Vehicle not found',
            'vehicleId': vehicleId,
          });
        } on VehicleValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on VehicleConflictException catch (error) {
          return jsonResponse(409, {'error': error.message});
        } on VehiclePhoneConflictException catch (error) {
          return jsonResponse(409, {
            'code': 'PHONE_IS_SECONDARY',
            'error':
                'This number is a secondary contact for ${error.displayName ?? 'another customer'}. '
                'Remove it from secondary or add the vehicle to the existing account.',
            'existingPatronId': error.existingPatronId,
            'displayName': error.displayName,
            'maskedPrimaryPhone': error.maskedPrimaryPhone,
          });
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    );
  });

  router.delete('/<vehicleId>', (Request request, String vehicleId) async {
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          await vehicleService.deleteVehicle(authedRequest.auth, vehicleId);
          return Response(204);
        } on VehicleNotFoundException {
          return jsonResponse(404, {
            'error': 'Vehicle not found',
            'vehicleId': vehicleId,
          });
        } on VehicleConflictException catch (error) {
          return jsonResponse(409, {'error': error.message});
        }
      },
    );
  });

  return router;
}
