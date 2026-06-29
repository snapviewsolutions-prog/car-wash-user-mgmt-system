import 'package:postgres/postgres.dart';

import '../auth/auth_context.dart';
import '../config/env.dart';
import '../db/database.dart';
import 'analytics_policy.dart';
import 'analytics_query_backend.dart';
import 'analytics_query_models.dart';
import 'athena_analytics_query_backend.dart';
import 'athena_query_executor.dart';
import 'postgres_analytics_query_backend.dart';

class AnalyticsQueryService {
  AnalyticsQueryService(
    this._connections, {
    AnalyticsQueryBackend? backend,
    AnalyticsPolicyService? policyService,
  })  : _policyService = policyService ?? AnalyticsPolicyService(),
        _backend = backend ?? _defaultBackend(_connections);

  final ConnectionHolder _connections;
  final AnalyticsPolicyService _policyService;
  final AnalyticsQueryBackend _backend;

  Connection get _db => _connections.connection;

  static AnalyticsQueryBackend _defaultBackend(ConnectionHolder connections) {
    if (AthenaQueryExecutor.isConfigured) {
      return AthenaAnalyticsQueryBackend(connections);
    }
    if (Env.analyticsUsePostgresDev) {
      return PostgresAnalyticsQueryBackend(connections);
    }
    return UnconfiguredAnalyticsQueryBackend();
  }

  bool get isReady => _backend.isConfigured;

  Future<Map<String, dynamic>> getStatus({
    required AuthContext auth,
  }) async {
    final settings = await _loadSettings(auth.enterpriseId);
    final access = _policyService.resolveAccess(auth: auth, settings: settings);
    return {
      'ready': isReady && access.hasAnyAccess,
      'summaryReady': access.hasAnyAccess,
      'athenaEnabled': AthenaQueryExecutor.isConfigured,
      'capabilities': {
        'summary': access.hasAnyAccess,
        'operations': access.canViewOperations && isReady,
        'financial': access.canViewFinancial && isReady,
      },
      'analyticsSettings': settings.toJson(),
    };
  }

  Future<Map<String, dynamic>> query({
    required AuthContext auth,
    required AnalyticsQueryRequest request,
  }) async {
    request.validate();

    if (!_backend.isConfigured) {
      throw AnalyticsBackendNotConfiguredException();
    }

    final settings = await _loadSettings(auth.enterpriseId);
    final access = _policyService.resolveAccess(auth: auth, settings: settings);
    if (!access.hasAnyAccess) {
      throw AnalyticsPolicyException('Analytics access denied for this role.');
    }

    final centerIds = _policyService.resolveCenterFilter(
      access: access,
      requestedCenterIds: request.centerIds,
    );
    final singleCenterScope =
        access.enforcedCenterIds != null && access.enforcedCenterIds!.length == 1;

    final metadata = await _loadMetadata(auth.enterpriseId, centerIds);
    final activeBayCount = await _countActiveBays(
      enterpriseId: auth.enterpriseId,
      centerIds: centerIds,
      bayIds: request.bayIds,
    );

    return _backend.query(
      enterpriseId: auth.enterpriseId,
      request: request,
      centerIds: centerIds,
      bayIds: request.bayIds,
      vehicleTypes: request.vehicleTypes,
      jobTypes: request.jobTypes,
      includeFinancial: access.canViewFinancial,
      includeOperations: access.canViewOperations,
      activeBayCount: activeBayCount,
      centerNames: metadata.centerNames,
      bayLabels: metadata.bayLabels,
      singleCenterScope: singleCenterScope,
    );
  }

  Future<Map<String, dynamic>> dailySummary({
    required AuthContext auth,
    required DailySummaryRequest request,
  }) async {
    request.validate();

    final settings = await _loadSettings(auth.enterpriseId);
    final access = _policyService.resolveAccess(auth: auth, settings: settings);
    if (!access.hasAnyAccess) {
      throw AnalyticsPolicyException('Analytics access denied for this role.');
    }

    final requestedCenterIds =
        request.centerId == null ? <String>[] : [request.centerId!];
    final centerIds = _policyService.resolveCenterFilter(
      access: access,
      requestedCenterIds: requestedCenterIds,
    );

    final metadata = await _loadMetadata(auth.enterpriseId, centerIds);
    final live = PostgresAnalyticsQueryBackend(_connections);

    return live.dailySummary(
      enterpriseId: auth.enterpriseId,
      dayStart: request.dayStart,
      dayEnd: request.dayEnd,
      centerIds: centerIds,
      includeFinancial: access.canViewFinancial,
      includeOperations: access.canViewOperations,
      centerNames: metadata.centerNames,
    );
  }

  Future<EnterpriseAnalyticsSettings> loadSettings(String enterpriseId) =>
      _loadSettings(enterpriseId);

  Future<EnterpriseAnalyticsSettings> updateSettings({
    required String enterpriseId,
    bool? supervisorAnalyticsEnabled,
    bool? supervisorFinancialAccessEnabled,
  }) async {
    final current = await _loadSettings(enterpriseId);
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
    return next;
  }

  Future<EnterpriseAnalyticsSettings> _loadSettings(String enterpriseId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT supervisor_analytics_enabled,
               supervisor_financial_access_enabled
        FROM enterprises
        WHERE enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );
    if (result.isEmpty) {
      return const EnterpriseAnalyticsSettings(
        supervisorAnalyticsEnabled: true,
        supervisorFinancialAccessEnabled: false,
      );
    }
    return EnterpriseAnalyticsSettings.fromRow(result.first.toColumnMap());
  }

  Future<_Metadata> _loadMetadata(
    String enterpriseId,
    List<String> centerIds,
  ) async {
    final centers = await _db.execute(
      Sql.named('''
        SELECT center_id, name
        FROM centers
        WHERE enterprise_id = @enterpriseId
          AND (
            cardinality(@centerIds::text[]) = 0
            OR center_id = ANY(@centerIds)
          )
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'centerIds': centerIds,
      },
    );

    final bays = await _db.execute(
      Sql.named('''
        SELECT bay_id, label
        FROM bays
        WHERE enterprise_id = @enterpriseId
          AND is_active = TRUE
          AND (
            cardinality(@centerIds::text[]) = 0
            OR center_id = ANY(@centerIds)
          )
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'centerIds': centerIds,
      },
    );

    return _Metadata(
      centerNames: {
        for (final row in centers)
          row.toColumnMap()['center_id'] as String:
              row.toColumnMap()['name'] as String,
      },
      bayLabels: {
        for (final row in bays)
          row.toColumnMap()['bay_id'] as String:
              row.toColumnMap()['label'] as String,
      },
    );
  }

  Future<int> _countActiveBays({
    required String enterpriseId,
    required List<String> centerIds,
    required List<String> bayIds,
  }) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT COUNT(*)::int AS bay_count
        FROM bays
        WHERE enterprise_id = @enterpriseId
          AND is_active = TRUE
          AND (
            cardinality(@centerIds::text[]) = 0
            OR center_id = ANY(@centerIds)
          )
          AND (
            cardinality(@bayIds::text[]) = 0
            OR bay_id = ANY(@bayIds)
          )
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'centerIds': centerIds,
        'bayIds': bayIds,
      },
    );
    final count = result.first.toColumnMap()['bay_count'] as int;
    return count > 0 ? count : 1;
  }
}

class _Metadata {
  _Metadata({required this.centerNames, required this.bayLabels});

  final Map<String, String> centerNames;
  final Map<String, String> bayLabels;
}

/// Test-only factory.
AnalyticsQueryService analyticsQueryServiceForTests(ConnectionHolder connections) {
  return AnalyticsQueryService(
    connections,
    backend: PostgresAnalyticsQueryBackend(connections),
  );
}
