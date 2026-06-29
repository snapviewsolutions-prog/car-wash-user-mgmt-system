import 'package:postgres/postgres.dart';

import '../config/env.dart';
import '../analytics/analytics_policy.dart';
import '../db/database.dart';
import '../license/license_service.dart';

class EnterpriseService {
  EnterpriseService(this._connections, this._license);

  final ConnectionHolder _connections;
  final LicenseService _license;
  Connection get _db => _connections.connection;

  Future<Map<String, dynamic>> getBootstrap(String enterpriseId) async {
    final enterpriseResult = await _db.execute(
      Sql.named('''
        SELECT enterprise_id,
               name,
               supervisor_analytics_enabled,
               supervisor_financial_access_enabled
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
      'analyticsSettings': EnterpriseAnalyticsSettings.fromRow(enterprise).toJson(),
      'centers': centers,
      'subscription': await _license.loadEnterpriseLicense(enterpriseId),
    };
  }

  Future<Map<String, dynamic>> updateAnalyticsSettings({
    required String enterpriseId,
    bool? supervisorAnalyticsEnabled,
    bool? supervisorFinancialAccessEnabled,
  }) async {
    final currentResult = await _db.execute(
      Sql.named('''
        SELECT supervisor_analytics_enabled,
               supervisor_financial_access_enabled
        FROM enterprises
        WHERE enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );
    if (currentResult.isEmpty) {
      throw EnterpriseNotFoundException(enterpriseId);
    }

    final current = EnterpriseAnalyticsSettings.fromRow(
      currentResult.first.toColumnMap(),
    );
    final next = EnterpriseAnalyticsSettings(
      supervisorAnalyticsEnabled:
          supervisorAnalyticsEnabled ?? current.supervisorAnalyticsEnabled,
      supervisorFinancialAccessEnabled: supervisorFinancialAccessEnabled ??
          current.supervisorFinancialAccessEnabled,
    );

    await _db.execute(
      Sql.named('''
        UPDATE enterprises
        SET supervisor_analytics_enabled = @analyticsEnabled,
            supervisor_financial_access_enabled = @financialEnabled
        WHERE enterprise_id = @enterpriseId
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'analyticsEnabled': next.supervisorAnalyticsEnabled,
        'financialEnabled': next.supervisorFinancialAccessEnabled,
      },
    );

    return next.toJson();
  }

  Future<String> resolveApiBaseUrl(String enterpriseId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT api_base_url
        FROM enterprises
        WHERE enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );
    if (result.isEmpty) {
      throw EnterpriseNotFoundException(enterpriseId);
    }
    final value = result.first.toColumnMap()['api_base_url'] as String?;
    if (value != null && value.trim().isNotEmpty) {
      return value.trim();
    }
    return Env.publicApiBaseUrl;
  }
}

class EnterpriseNotFoundException implements Exception {
  EnterpriseNotFoundException(this.enterpriseId);

  final String enterpriseId;
}
