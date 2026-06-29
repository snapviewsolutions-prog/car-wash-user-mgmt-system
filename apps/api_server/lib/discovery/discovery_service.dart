import 'package:bcrypt/bcrypt.dart';
import 'package:postgres/postgres.dart';

import '../config/env.dart';
import '../db/database.dart';
import '../license/license_service.dart' show LicenseException, LicenseService;

class DiscoveryService {
  DiscoveryService(this._connections, this._license);

  final ConnectionHolder _connections;
  final LicenseService _license;
  Connection get _db => _connections.connection;

  Future<Map<String, dynamic>> activate({
    required String enterpriseId,
    String? installCode,
  }) async {
    final row = await _loadRegistryRow(enterpriseId);
    if (row == null) {
      throw DiscoveryException('Enterprise not found.', code: 'ENTERPRISE_NOT_FOUND');
    }

    final activatedAt = row['activated_at'] as DateTime?;
    final installCodeHash = row['install_code_hash'] as String?;

    if (activatedAt == null) {
      if (installCode == null || installCode.trim().isEmpty) {
        throw DiscoveryException(
          'Install code is required for first-time activation.',
          code: 'INSTALL_CODE_REQUIRED',
        );
      }
      if (installCodeHash == null ||
          !BCrypt.checkpw(installCode.trim(), installCodeHash)) {
        throw DiscoveryException('Invalid install code.', code: 'INSTALL_CODE_INVALID');
      }

      await _db.execute(
        Sql.named('''
          UPDATE enterprises
          SET activated_at = NOW(),
              install_code_hash = NULL
          WHERE enterprise_id = @enterpriseId
        '''),
        parameters: {'enterpriseId': enterpriseId},
      );
    } else if (installCode != null &&
        installCode.trim().isNotEmpty &&
        installCodeHash != null &&
        !BCrypt.checkpw(installCode.trim(), installCodeHash)) {
      throw DiscoveryException('Invalid install code.', code: 'INSTALL_CODE_INVALID');
    }

    return _activationPayload(row, enterpriseId);
  }

  Future<Map<String, dynamic>> resolveActivated(String enterpriseId) async {
    final row = await _loadRegistryRow(enterpriseId);
    if (row == null) {
      throw DiscoveryException('Enterprise not found.', code: 'ENTERPRISE_NOT_FOUND');
    }
    if (row['activated_at'] == null) {
      throw DiscoveryException(
        'Enterprise is not activated yet. Use install code or scan owner QR.',
        code: 'NOT_ACTIVATED',
      );
    }
    return _activationPayload(row, enterpriseId);
  }

  Future<Map<String, dynamic>?> _loadRegistryRow(String enterpriseId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT enterprise_id, name, aws_account_id, api_base_url, logo_url,
               theme_preset, activated_at, install_code_hash
        FROM enterprises
        WHERE enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );
    if (result.isEmpty) {
      return null;
    }
    return result.first.toColumnMap();
  }

  Future<Map<String, dynamic>> _activationPayload(
    Map<String, dynamic> row,
    String enterpriseId,
  ) async {
    try {
      await _license.ensureActive(enterpriseId);
    } on LicenseException catch (error) {
      throw DiscoveryException(error.message, code: error.code);
    }

    final subscription = await _license.loadEnterpriseLicense(enterpriseId);
    final apiBaseUrl =
        (row['api_base_url'] as String?)?.trim().isNotEmpty == true
            ? (row['api_base_url'] as String).trim()
            : Env.publicApiBaseUrl;

    return {
      'enterpriseId': enterpriseId,
      'name': row['name'] as String,
      'apiBaseUrl': apiBaseUrl,
      if (row['aws_account_id'] != null) 'awsAccountId': row['aws_account_id'],
      if (row['logo_url'] != null) 'logoUrl': row['logo_url'],
      'themePreset': row['theme_preset'] as String? ?? 'golden_premium',
      'subscription': subscription,
    };
  }
}

class DiscoveryException implements Exception {
  DiscoveryException(this.message, {required this.code});

  final String message;
  final String code;
}
