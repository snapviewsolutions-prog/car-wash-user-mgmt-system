import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../http/json_response.dart';
import 'enterprise_service.dart';

Router createEnterpriseRouter(EnterpriseService enterpriseService) {
  final router = Router();

  router.get('/<enterpriseId>/bootstrap', (Request request, String enterpriseId) async {
    try {
      final bootstrap = await enterpriseService.getBootstrap(enterpriseId);
      return jsonResponse(200, bootstrap);
    } on EnterpriseNotFoundException {
      return jsonResponse(404, {
        'error': 'Enterprise not found',
        'enterpriseId': enterpriseId,
      });
    }
  });

  return router;
}
