import 'package:postgres/postgres.dart';

import '../db/database.dart';

class LicenseService {
  LicenseService(this._connections);

  final ConnectionHolder _connections;
  Connection get _db => _connections.connection;

  static const renewalWarningDays = 15;

  Future<Map<String, dynamic>?> loadEnterpriseLicense(String enterpriseId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT subscription_plan, subscription_expires_at, subscription_status
        FROM enterprises
        WHERE enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );
    if (result.isEmpty) {
      return null;
    }
    return _mapSubscription(result.first.toColumnMap());
  }

  Future<void> ensureActive(String enterpriseId) async {
    final subscription = await loadEnterpriseLicense(enterpriseId);
    if (subscription == null) {
      throw LicenseException('Enterprise not found.', code: 'ENTERPRISE_NOT_FOUND');
    }

    final status = subscription['status'] as String;
    if (status == 'suspended') {
      throw LicenseException(
        'Subscription suspended. Contact SnapView to renew.',
        code: 'LICENSE_SUSPENDED',
      );
    }

    if (status == 'expired') {
      throw LicenseException(
        'Subscription expired. Contact SnapView to renew.',
        code: 'LICENSE_EXPIRED',
      );
    }

    final expiresAtRaw = subscription['expiresAt'];
    if (expiresAtRaw is String) {
      final expiresAt = DateTime.parse(expiresAtRaw).toUtc();
      if (DateTime.now().toUtc().isAfter(expiresAt) && status != 'grace') {
        throw LicenseException(
          'Subscription expired. Contact SnapView to renew.',
          code: 'LICENSE_EXPIRED',
        );
      }
    }
  }

  Map<String, dynamic> _mapSubscription(Map<String, dynamic> row) {
    final expiresAt = row['subscription_expires_at'] as DateTime?;
    final status = row['subscription_status'] as String;
    final now = DateTime.now().toUtc();
    int? daysUntilExpiry;
    var showRenewalWarning = false;

    if (expiresAt != null) {
      daysUntilExpiry = expiresAt.toUtc().difference(now).inDays;
      showRenewalWarning =
          status == 'active' && daysUntilExpiry <= renewalWarningDays;
    }

    return {
      'plan': row['subscription_plan'] as String,
      if (expiresAt != null) 'expiresAt': expiresAt.toUtc().toIso8601String(),
      'status': status,
      if (daysUntilExpiry != null) 'daysUntilExpiry': daysUntilExpiry,
      'showRenewalWarning': showRenewalWarning,
    };
  }
}

class LicenseException implements Exception {
  LicenseException(this.message, {required this.code});

  final String message;
  final String code;
}
