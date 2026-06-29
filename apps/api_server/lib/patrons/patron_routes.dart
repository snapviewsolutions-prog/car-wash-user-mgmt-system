import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import 'patron_service.dart';

const _patronRoles = ['OWNER', 'SUPERVISOR'];
const _ownerRoles = ['OWNER'];

Router createPatronRouter({
  required PatronService patronService,
  required AuthService authService,
}) {
  final router = Router();

  router.get(
    '/resolve-phone',
    withAuth(
      authService: authService,
      handler: (Request request) async {
        try {
          final phone = request.url.queryParameters['phone'];
          if (phone == null || phone.trim().isEmpty) {
            return jsonResponse(400, {'error': 'phone query parameter is required'});
          }
          final result = await patronService.resolvePhone(request.auth, phone);
          return jsonResponse(200, result);
        } on PatronValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        }
      },
    ),
  );

  router.get(
    '/lookup-plate',
    withAuthAndRoles(
      authService: authService,
      roles: _patronRoles,
      handler: (Request request) async {
        try {
          final registrationNumber =
              request.url.queryParameters['registrationNumber'];
          if (registrationNumber == null ||
              registrationNumber.trim().isEmpty) {
            return jsonResponse(400, {
              'error': 'registrationNumber query parameter is required',
            });
          }
          final result = await patronService.lookupByPlate(
            request.auth,
            registrationNumber,
          );
          return jsonResponse(200, result);
        } on PatronValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        }
      },
    ),
  );

  router.get(
    '/',
    withAuthAndRoles(
      authService: authService,
      roles: _patronRoles,
      handler: (Request request) async {
        try {
          final patrons = await patronService.listPatrons(
            request.auth,
            phone: request.url.queryParameters['phone'],
            tier: request.url.queryParameters['tier'],
            query: request.url.queryParameters['q'],
          );
          return jsonResponse(200, patrons);
        } on PatronValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        }
      },
    ),
  );

  router.post(
    '/merge',
    withAuthAndRoles(
      authService: authService,
      roles: _ownerRoles,
      handler: (Request request) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final sourcePatronId = body['sourcePatronId'] as String?;
          final targetPatronId = body['targetPatronId'] as String?;
          if (sourcePatronId == null ||
              sourcePatronId.isEmpty ||
              targetPatronId == null ||
              targetPatronId.isEmpty) {
            return jsonResponse(400, {
              'error': 'sourcePatronId and targetPatronId are required',
            });
          }
          final patron = await patronService.mergePatrons(
            auth: request.auth,
            sourcePatronId: sourcePatronId,
            targetPatronId: targetPatronId,
          );
          return jsonResponse(200, patron);
        } on PatronNotFoundException catch (error) {
          return jsonResponse(404, {
            'error': 'Patron not found',
            'patronId': error.patronId,
          });
        } on PatronForbiddenException catch (error) {
          return jsonResponse(403, {'error': error.message});
        } on PatronValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  router.get('/<patronId>/vehicles', (Request request, String patronId) async {
    patronId = Uri.decodeComponent(patronId);
    return runWithAuth(
      request,
      authService,
      roles: _patronRoles,
      action: (authedRequest) async {
        try {
          final vehicles = await patronService.listPatronVehicles(
            authedRequest.auth,
            patronId,
          );
          return jsonResponse(200, vehicles);
        } on PatronNotFoundException {
          return jsonResponse(404, {
            'error': 'Patron not found',
            'patronId': patronId,
          });
        }
      },
    );
  });

  router.post('/<patronId>/secondary-phones', (Request request, String patronId) async {
    patronId = Uri.decodeComponent(patronId);
    return runWithAuth(
      request,
      authService,
      roles: _patronRoles,
      action: (authedRequest) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final phone = body['phone'] as String?;
          if (phone == null || phone.isEmpty) {
            return jsonResponse(400, {'error': 'phone is required'});
          }
          final result = await patronService.addSecondaryPhone(
            auth: authedRequest.auth,
            patronId: patronId,
            rawPhone: phone,
          );
          return jsonResponse(201, result);
        } on PatronNotFoundException {
          return jsonResponse(404, {
            'error': 'Patron not found',
            'patronId': patronId,
          });
        } on PatronValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    );
  });

  router.delete(
    '/<patronId>/secondary-phones/<phone>',
    (Request request, String patronId, String phone) async {
      patronId = Uri.decodeComponent(patronId);
      phone = Uri.decodeComponent(phone);
      return runWithAuth(
        request,
        authService,
        roles: _ownerRoles,
        action: (authedRequest) async {
          try {
            await patronService.removeSecondaryPhone(
              auth: authedRequest.auth,
              patronId: patronId,
              rawPhone: phone,
            );
            return Response(204);
          } on PatronValidationException catch (error) {
            return jsonResponse(400, {'error': error.message});
          }
        },
      );
    },
  );

  router.patch('/<patronId>/primary-phone', (Request request, String patronId) async {
    patronId = Uri.decodeComponent(patronId);
    return runWithAuth(
      request,
      authService,
      roles: _ownerRoles,
      action: (authedRequest) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final phone = body['phone'] as String?;
          if (phone == null || phone.isEmpty) {
            return jsonResponse(400, {'error': 'phone is required'});
          }
          final patron = await patronService.changePrimaryPhone(
            auth: authedRequest.auth,
            patronId: patronId,
            rawPhone: phone,
          );
          return jsonResponse(200, patron);
        } on PatronNotFoundException {
          return jsonResponse(404, {
            'error': 'Patron not found',
            'patronId': patronId,
          });
        } on PatronPhoneConflictException catch (error) {
          return jsonResponse(409, {
            'code': 'PHONE_IS_SECONDARY',
            'message':
                'This number is a secondary contact for another account.',
            'existingPatronId': error.existingPatronId,
            'displayName': error.displayName,
            'maskedPrimaryPhone': error.maskedPrimaryPhone,
          });
        } on PatronForbiddenException catch (error) {
          return jsonResponse(403, {'error': error.message});
        } on PatronValidationException catch (error) {
          return jsonResponse(400, {'error': error.message});
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    );
  });

  router.get('/<patronId>', (Request request, String patronId) async {
    patronId = Uri.decodeComponent(patronId);
    return runWithAuth(
      request,
      authService,
      roles: _patronRoles,
      action: (authedRequest) async {
        try {
          final patron =
              await patronService.getPatron(authedRequest.auth, patronId);
          return jsonResponse(200, patron);
        } on PatronNotFoundException {
          return jsonResponse(404, {
            'error': 'Patron not found',
            'patronId': patronId,
          });
        }
      },
    );
  });

  return router;
}
