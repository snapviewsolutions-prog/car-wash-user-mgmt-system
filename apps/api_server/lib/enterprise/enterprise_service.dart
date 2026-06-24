import 'package:postgres/postgres.dart';

import '../db/database.dart';

class EnterpriseService {
  EnterpriseService(this._connections);

  final ConnectionHolder _connections;
  Connection get _db => _connections.connection;

  Future<Map<String, dynamic>> getBootstrap(String enterpriseId) async {
    final enterpriseResult = await _db.execute(
      Sql.named('''
        SELECT enterprise_id, name
        FROM enterprises
        WHERE enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );

    if (enterpriseResult.isEmpty) {
      throw EnterpriseNotFoundException(enterpriseId);
    }

    final enterprise = enterpriseResult.first.toColumnMap();

    final centersResult = await _db.execute(
      Sql.named('''
        SELECT center_id, name
        FROM centers
        WHERE enterprise_id = @enterpriseId
        ORDER BY name
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );

    final baysResult = await _db.execute(
      Sql.named('''
        SELECT bay_id, center_id, label, is_active
        FROM bays
        WHERE enterprise_id = @enterpriseId
        ORDER BY label
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );

    final baysByCenter = <String, List<Map<String, dynamic>>>{};
    for (final row in baysResult) {
      final bay = row.toColumnMap();
      final centerId = bay['center_id'] as String;
      baysByCenter.putIfAbsent(centerId, () => []).add({
        'bayId': bay['bay_id'],
        'label': bay['label'],
        'isActive': bay['is_active'],
      });
    }

    final centers = centersResult.map((row) {
      final center = row.toColumnMap();
      final centerId = center['center_id'] as String;
      return {
        'centerId': centerId,
        'name': center['name'],
        'bays': baysByCenter[centerId] ?? [],
      };
    }).toList();

    return {
      'enterpriseId': enterprise['enterprise_id'],
      'name': enterprise['name'],
      'featureFlags': const {
        'analytics': true,
        'jobs': true,
        'imageUpload': true,
      },
      'centers': centers,
    };
  }
}

class EnterpriseNotFoundException implements Exception {
  EnterpriseNotFoundException(this.enterpriseId);

  final String enterpriseId;
}
