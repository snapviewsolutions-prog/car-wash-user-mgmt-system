import '../auth/auth_context.dart';

/// Resolved analytics capabilities for the current request.
class AnalyticsAccess {
  const AnalyticsAccess({
    required this.canViewOperations,
    required this.canViewFinancial,
    required this.enforcedCenterIds,
    required this.supervisorAnalyticsEnabled,
    required this.supervisorFinancialAccessEnabled,
  });

  final bool canViewOperations;
  final bool canViewFinancial;
  final List<String>? enforcedCenterIds;
  final bool supervisorAnalyticsEnabled;
  final bool supervisorFinancialAccessEnabled;

  bool get hasAnyAccess => canViewOperations || canViewFinancial;
}

class EnterpriseAnalyticsSettings {
  const EnterpriseAnalyticsSettings({
    required this.supervisorAnalyticsEnabled,
    required this.supervisorFinancialAccessEnabled,
  });

  final bool supervisorAnalyticsEnabled;
  final bool supervisorFinancialAccessEnabled;

  factory EnterpriseAnalyticsSettings.fromRow(Map<String, dynamic> row) {
    return EnterpriseAnalyticsSettings(
      supervisorAnalyticsEnabled: row['supervisor_analytics_enabled'] as bool? ?? true,
      supervisorFinancialAccessEnabled:
          row['supervisor_financial_access_enabled'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'supervisorAnalyticsEnabled': supervisorAnalyticsEnabled,
    'supervisorFinancialAccessEnabled': supervisorFinancialAccessEnabled,
  };
}

class AnalyticsPolicyService {
  AnalyticsAccess resolveAccess({
    required AuthContext auth,
    required EnterpriseAnalyticsSettings settings,
  }) {
    switch (auth.role) {
      case 'OWNER':
        return const AnalyticsAccess(
          canViewOperations: true,
          canViewFinancial: true,
          enforcedCenterIds: null,
          supervisorAnalyticsEnabled: true,
          supervisorFinancialAccessEnabled: true,
        );
      case 'SUPERVISOR':
        if (!settings.supervisorAnalyticsEnabled) {
          return AnalyticsAccess(
            canViewOperations: false,
            canViewFinancial: false,
            enforcedCenterIds: auth.centerId == null ? [] : [auth.centerId!],
            supervisorAnalyticsEnabled: false,
            supervisorFinancialAccessEnabled: false,
          );
        }
        return AnalyticsAccess(
          canViewOperations: true,
          canViewFinancial: settings.supervisorFinancialAccessEnabled,
          enforcedCenterIds: auth.centerId == null ? [] : [auth.centerId!],
          supervisorAnalyticsEnabled: true,
          supervisorFinancialAccessEnabled: settings.supervisorFinancialAccessEnabled,
        );
      default:
        return const AnalyticsAccess(
          canViewOperations: false,
          canViewFinancial: false,
          enforcedCenterIds: [],
          supervisorAnalyticsEnabled: false,
          supervisorFinancialAccessEnabled: false,
        );
    }
  }

  List<String> resolveCenterFilter({
    required AnalyticsAccess access,
    List<String>? requestedCenterIds,
  }) {
    final enforced = access.enforcedCenterIds;
    if (enforced != null) {
      if (enforced.isEmpty) {
        throw AnalyticsPolicyException('Supervisor is not assigned to a center.');
      }
      if (requestedCenterIds != null && requestedCenterIds.isNotEmpty) {
        final invalid = requestedCenterIds.where((id) => !enforced.contains(id));
        if (invalid.isNotEmpty) {
          throw AnalyticsPolicyException(
            'Access denied for center(s): ${invalid.join(', ')}',
          );
        }
      }
      return enforced;
    }
    if (requestedCenterIds == null || requestedCenterIds.isEmpty) {
      return const [];
    }
    return requestedCenterIds;
  }
}

class AnalyticsPolicyException implements Exception {
  AnalyticsPolicyException(this.message);

  final String message;
}
