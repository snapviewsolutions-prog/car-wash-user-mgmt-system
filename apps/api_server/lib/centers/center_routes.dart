import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../auth/auth_context.dart';
import '../auth/auth_service.dart';
import '../http/json_response.dart';
import '../middleware/auth_middleware.dart';
import 'center_service.dart';

const _ownerRoles = ['OWNER'];

Router createCenterRouter({
  required CenterService centerService,
  required AuthService authService,
}) {
  final router = Router();

  router.get(
    '/',
    withAuth(
      authService: authService,
      handler: (Request request) async {
        final centers = await centerService.listCenters(request.auth);
        return jsonResponse(200, centers);
      },
    ),
  );

  router.post(
    '/',
    withAuthAndRoles(
      authService: authService,
      roles: _ownerRoles,
      handler: (Request request) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final name = body['name'] as String?;

          if (name == null || name.trim().isEmpty) {
            return jsonResponse(400, {'error': 'name is required'});
          }

          final center = await centerService.createCenter(
            auth: request.auth,
            name: name.trim(),
          );

          return jsonResponse(201, center);
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    ),
  );

  router.get('/<centerId>/bays', (Request request, String centerId) async {
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final bays = await centerService.listBays(authedRequest.auth, centerId);
          return jsonResponse(200, bays);
        } on CenterNotFoundException {
          return jsonResponse(404, {
            'error': 'Center not found',
            'centerId': centerId,
          });
        }
      },
    );
  });

  router.post('/<centerId>/bays', (Request request, String centerId) async {
    return runWithAuth(
      request,
      authService,
      roles: _ownerRoles,
      action: (authedRequest) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final label = body['label'] as String?;
          final isActive = body['isActive'] as bool? ?? true;

          if (label == null || label.trim().isEmpty) {
            return jsonResponse(400, {'error': 'label is required'});
          }

          final bay = await centerService.createBay(
            auth: authedRequest.auth,
            centerId: centerId,
            label: label.trim(),
            isActive: isActive,
          );

          return jsonResponse(201, bay);
        } on CenterNotFoundException {
          return jsonResponse(404, {
            'error': 'Center not found',
            'centerId': centerId,
          });
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    );
  });

  router.get(
    '/<centerId>/bays/<bayId>',
    (Request request, String centerId, String bayId) async {
      return runWithAuth(
        request,
        authService,
        action: (authedRequest) async {
          try {
            final bay = await centerService.getBay(
              authedRequest.auth,
              centerId,
              bayId,
            );
            return jsonResponse(200, bay);
          } on BayNotFoundException {
            return jsonResponse(404, {
              'error': 'Bay not found',
              'bayId': bayId,
            });
          }
        },
      );
    },
  );

  router.put(
    '/<centerId>/bays/<bayId>',
    (Request request, String centerId, String bayId) async {
      return runWithAuth(
        request,
        authService,
        roles: _ownerRoles,
        action: (authedRequest) async {
          try {
            final body =
                jsonDecode(await request.readAsString()) as Map<String, dynamic>;
            final label = body['label'] as String?;
            final isActive = body['isActive'] as bool?;

            if (label == null || label.trim().isEmpty) {
              return jsonResponse(400, {'error': 'label is required'});
            }
            if (isActive == null) {
              return jsonResponse(400, {'error': 'isActive is required'});
            }

            final bay = await centerService.updateBay(
              auth: authedRequest.auth,
              centerId: centerId,
              bayId: bayId,
              label: label.trim(),
              isActive: isActive,
            );

            return jsonResponse(200, bay);
          } on BayNotFoundException {
            return jsonResponse(404, {
              'error': 'Bay not found',
              'bayId': bayId,
            });
          } on FormatException {
            return jsonResponse(400, {'error': 'Invalid JSON body'});
          }
        },
      );
    },
  );

  router.delete(
    '/<centerId>/bays/<bayId>',
    (Request request, String centerId, String bayId) async {
      return runWithAuth(
        request,
        authService,
        roles: _ownerRoles,
        action: (authedRequest) async {
          try {
            await centerService.deleteBay(authedRequest.auth, centerId, bayId);
            return Response(204);
          } on BayNotFoundException {
            return jsonResponse(404, {
              'error': 'Bay not found',
              'bayId': bayId,
            });
          } on BayConflictException catch (error) {
            return jsonResponse(409, {'error': error.message});
          }
        },
      );
    },
  );

  router.get(
    '/<centerId>/service-prices',
    (Request request, String centerId) async {
      return runWithAuth(
        request,
        authService,
        action: (authedRequest) async {
          try {
            final prices = await centerService.listServicePrices(
              authedRequest.auth,
              centerId,
            );
            return jsonResponse(200, prices);
          } on CenterNotFoundException {
            return jsonResponse(404, {
              'error': 'Center not found',
              'centerId': centerId,
            });
          }
        },
      );
    },
  );

  router.put(
    '/<centerId>/service-prices',
    (Request request, String centerId) async {
      return runWithAuth(
        request,
        authService,
        roles: _ownerRoles,
        action: (authedRequest) async {
          try {
            final body =
                jsonDecode(await request.readAsString()) as Map<String, dynamic>;
            final prices = body['prices'] as List<dynamic>?;
            if (prices == null) {
              return jsonResponse(400, {'error': 'prices is required'});
            }

            final updated = await centerService.replaceServicePrices(
              auth: authedRequest.auth,
              centerId: centerId,
              prices: prices.cast<Map<String, dynamic>>(),
            );
            return jsonResponse(200, updated);
          } on CenterNotFoundException {
            return jsonResponse(404, {
              'error': 'Center not found',
              'centerId': centerId,
            });
          } on CenterValidationException catch (error) {
            return jsonResponse(400, {'error': error.message});
          } on FormatException {
            return jsonResponse(400, {'error': 'Invalid JSON body'});
          }
        },
      );
    },
  );

  router.get('/<centerId>', (Request request, String centerId) async {
    return runWithAuth(
      request,
      authService,
      action: (authedRequest) async {
        try {
          final center =
              await centerService.getCenter(authedRequest.auth, centerId);
          return jsonResponse(200, center);
        } on CenterNotFoundException {
          return jsonResponse(404, {
            'error': 'Center not found',
            'centerId': centerId,
          });
        }
      },
    );
  });

  router.put('/<centerId>', (Request request, String centerId) async {
    return runWithAuth(
      request,
      authService,
      roles: _ownerRoles,
      action: (authedRequest) async {
        try {
          final body =
              jsonDecode(await request.readAsString()) as Map<String, dynamic>;
          final name = body['name'] as String?;

          if (name == null || name.trim().isEmpty) {
            return jsonResponse(400, {'error': 'name is required'});
          }

          final center = await centerService.updateCenter(
            auth: authedRequest.auth,
            centerId: centerId,
            name: name.trim(),
          );

          return jsonResponse(200, center);
        } on CenterNotFoundException {
          return jsonResponse(404, {
            'error': 'Center not found',
            'centerId': centerId,
          });
        } on FormatException {
          return jsonResponse(400, {'error': 'Invalid JSON body'});
        }
      },
    );
  });

  router.delete('/<centerId>', (Request request, String centerId) async {
    return runWithAuth(
      request,
      authService,
      roles: _ownerRoles,
      action: (authedRequest) async {
        try {
          await centerService.deleteCenter(authedRequest.auth, centerId);
          return Response(204);
        } on CenterNotFoundException {
          return jsonResponse(404, {
            'error': 'Center not found',
            'centerId': centerId,
          });
        } on CenterConflictException catch (error) {
          return jsonResponse(409, {'error': error.message});
        }
      },
    );
  });

  return router;
}
