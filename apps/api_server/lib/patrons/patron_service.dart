import 'package:postgres/postgres.dart';

import '../auth/auth_context.dart';
import '../db/database.dart';
import '../vehicles/registration_number.dart';
import 'loyalty_scoring.dart';
import 'loyalty_service.dart';
import 'phone_number.dart';

class PatronService {
  PatronService(this._connections, {LoyaltyService? loyalty})
      : _loyalty = loyalty ?? LoyaltyService(_connections);

  final ConnectionHolder _connections;
  final LoyaltyService _loyalty;
  Connection get _db => _connections.connection;

  Future<Map<String, dynamic>> resolvePhone(
    AuthContext auth,
    String rawPhone,
  ) async {
    final phone = normalizePhoneNumber(rawPhone);
    if (!isValidPhoneNumber(phone)) {
      throw PatronValidationException('Phone must be a valid 10-digit Indian mobile number.');
    }

    final primary = await _findByPrimaryPhone(auth.enterpriseId, phone);
    if (primary != null) {
      return {
        'status': 'primary',
        'patron': _mapPatronSummary(primary),
      };
    }

    final secondary = await _findSecondaryOwner(auth.enterpriseId, phone);
    if (secondary != null) {
      return {
        'status': 'secondary',
        'conflict': true,
        'code': 'PHONE_IS_SECONDARY',
        'message':
            'This number is a secondary contact for ${secondary['display_name'] ?? 'another customer'}. '
            'Remove it from secondary or add the vehicle to the existing account.',
        'existingPatronId': secondary['patron_id'],
        'displayName': secondary['display_name'],
        'maskedPrimaryPhone': maskPhoneNumber(secondary['primary_phone'] as String),
        'patron': _mapPatronSummary(secondary),
      };
    }

    return {'status': 'not_found'};
  }

  /// Resolves the customer account linked to a vehicle registration number.
  Future<Map<String, dynamic>> lookupByPlate(
    AuthContext auth,
    String rawRegistration,
  ) async {
    final normalized = normalizeRegistrationNumber(rawRegistration);
    if (normalized.isEmpty) {
      throw PatronValidationException('registrationNumber is required');
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT v.vehicle_id, v.registration_number, v.owner_name, v.owner_phone,
               p.patron_id, p.enterprise_id, p.primary_phone, p.display_name,
               p.frequency_score, p.monetary_score, p.weighted_score, p.tier,
               p.visits_last_365d, p.spend_inr_last_365d, p.tier_calculated_at,
               (
                 SELECT COUNT(*)::int
                 FROM vehicles v2
                 WHERE v2.patron_id = p.patron_id
               ) AS vehicle_count
        FROM vehicles v
        LEFT JOIN patrons p
          ON p.patron_id = v.patron_id
         AND p.enterprise_id = v.enterprise_id
        WHERE v.enterprise_id = @enterpriseId
          AND v.registration_number = @registrationNumber
        LIMIT 1
      '''),
      parameters: {
        'enterpriseId': auth.enterpriseId,
        'registrationNumber': normalized,
      },
    );

    if (result.isEmpty) {
      return {'status': 'not_found'};
    }

    final row = result.first.toColumnMap();
    final patronId = row['patron_id'];
    if (patronId != null) {
      return {
        'status': 'found',
        'registrationNumber': row['registration_number'],
        'patron': _serializePatronListItem(auth, row),
      };
    }

    final ownerPhone = row['owner_phone'] as String?;
    if (ownerPhone != null && isValidPhoneNumber(ownerPhone)) {
      final phone = normalizePhoneNumber(ownerPhone);
      final patron = await _findByPrimaryPhone(auth.enterpriseId, phone);
      if (patron != null) {
        final patronRow = await _findPatronRow(
          auth.enterpriseId,
          patron['patron_id'] as String,
        );
        if (patronRow != null) {
          final countResult = await _db.execute(
            Sql.named('''
              SELECT COUNT(*)::int AS vehicle_count
              FROM vehicles
              WHERE patron_id = @patronId
            '''),
            parameters: {'patronId': patron['patron_id']},
          );
          patronRow['vehicle_count'] =
              countResult.first.toColumnMap()['vehicle_count'];
          return {
            'status': 'found',
            'registrationNumber': row['registration_number'],
            'patron': _serializePatronListItem(auth, patronRow),
          };
        }
      }
    }

    return {
      'status': 'vehicle_only',
      'registrationNumber': row['registration_number'],
      if (row['owner_name'] != null) 'ownerName': row['owner_name'],
      'message':
          'Vehicle on file but not linked to a customer account.',
    };
  }

  Future<List<Map<String, dynamic>>> listPatrons(
    AuthContext auth, {
    String? phone,
    String? tier,
    String? query,
  }) async {
    final parameters = <String, dynamic>{'enterpriseId': auth.enterpriseId};
    final filters = <String>['p.enterprise_id = @enterpriseId'];

    if (phone != null && phone.trim().isNotEmpty) {
      final normalized = normalizePhoneNumber(phone);
      parameters['phone'] = normalized;
      filters.add('''
        (
          p.primary_phone = @phone
          OR EXISTS (
            SELECT 1 FROM patron_secondary_phones s
            WHERE s.patron_id = p.patron_id AND s.secondary_phone = @phone
          )
        )
      ''');
    }

    if (tier != null && tier.isNotEmpty) {
      if (!loyaltyTiers.contains(tier)) {
        throw PatronValidationException(
          'tier must be one of: ${loyaltyTiers.join(', ')}',
        );
      }
      parameters['tier'] = tier;
      filters.add('p.tier = @tier');
    }

    if (query != null && query.trim().isNotEmpty) {
      final trimmed = query.trim();
      parameters['query'] = '%$trimmed%';
      parameters['queryPlate'] =
          '%${normalizeRegistrationNumber(trimmed)}%';
      filters.add('''
        (
          p.display_name ILIKE @query
          OR p.primary_phone LIKE @query
          OR EXISTS (
            SELECT 1 FROM vehicles v
            WHERE v.patron_id = p.patron_id
              AND v.registration_number ILIKE @queryPlate
          )
        )
      ''');
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT p.patron_id, p.enterprise_id, p.primary_phone, p.display_name,
               p.frequency_score, p.monetary_score, p.weighted_score, p.tier,
               p.visits_last_365d, p.spend_inr_last_365d, p.tier_calculated_at,
               (
                 SELECT COUNT(*)::int FROM vehicles v WHERE v.patron_id = p.patron_id
               ) AS vehicle_count
        FROM patrons p
        WHERE ${filters.join(' AND ')}
        ORDER BY p.tier DESC, p.display_name NULLS LAST, p.primary_phone
      '''),
      parameters: parameters,
    );

    return result
        .map((row) => _serializePatronListItem(
              auth,
              row.toColumnMap(),
            ))
        .toList();
  }

  Future<Map<String, dynamic>> getPatron(
    AuthContext auth,
    String patronId,
  ) async {
    final row = await _findPatronRow(auth.enterpriseId, patronId);
    if (row == null) {
      throw PatronNotFoundException(patronId);
    }
    return _serializePatronDetail(auth, row);
  }

  Future<List<Map<String, dynamic>>> listPatronVehicles(
    AuthContext auth,
    String patronId,
  ) async {
    await _assertPatronExists(auth.enterpriseId, patronId);

    final result = await _db.execute(
      Sql.named('''
        SELECT vehicle_id, enterprise_id, center_id, registration_number,
               make, model, color, vehicle_type, owner_name, owner_phone, patron_id
        FROM vehicles
        WHERE enterprise_id = @enterpriseId
          AND patron_id = @patronId
        ORDER BY registration_number
      '''),
      parameters: {
        'enterpriseId': auth.enterpriseId,
        'patronId': patronId,
      },
    );

    final patron = await _findPatronRow(auth.enterpriseId, patronId);
    final tier = patron?['tier'] as String?;

    return result.map((row) {
      final vehicle = _mapVehicle(row.toColumnMap());
      vehicle['loyaltyTier'] = tier;
      if (!_canViewFinancials(auth)) {
        vehicle.remove('ownerPhone');
      }
      return vehicle;
    }).toList();
  }

  Future<Map<String, dynamic>> ensurePatronForPhone({
    required String enterpriseId,
    required String rawPhone,
    String? displayName,
  }) async {
    final phone = normalizePhoneNumber(rawPhone);
    if (!isValidPhoneNumber(phone)) {
      throw PatronValidationException('Phone must be a valid 10-digit Indian mobile number.');
    }

    final conflict = await _findSecondaryOwner(enterpriseId, phone);
    if (conflict != null) {
      throw PatronPhoneConflictException(
        existingPatronId: conflict['patron_id'] as String,
        displayName: conflict['display_name'] as String?,
        maskedPrimaryPhone: maskPhoneNumber(conflict['primary_phone'] as String),
      );
    }

    final existing = await _findByPrimaryPhone(enterpriseId, phone);
    if (existing != null) {
      if (displayName != null && displayName.trim().isNotEmpty) {
        await _db.execute(
          Sql.named('''
            UPDATE patrons
            SET display_name = COALESCE(@displayName, display_name),
                updated_at = NOW()
            WHERE patron_id = @patronId
          '''),
          parameters: {
            'patronId': existing['patron_id'],
            'displayName': displayName.trim(),
          },
        );
      }
      return existing;
    }

    final patronId = await _nextPatronId();
    final result = await _db.execute(
      Sql.named('''
        INSERT INTO patrons (
          patron_id, enterprise_id, primary_phone, display_name
        )
        VALUES (@patronId, @enterpriseId, @phone, @displayName)
        RETURNING patron_id, enterprise_id, primary_phone, display_name, tier,
                  visits_last_365d, spend_inr_last_365d, weighted_score
      '''),
      parameters: {
        'patronId': patronId,
        'enterpriseId': enterpriseId,
        'phone': phone,
        'displayName': displayName?.trim(),
      },
    );

    return result.first.toColumnMap();
  }

  Future<void> linkVehicleToPatron({
    required String enterpriseId,
    required String vehicleId,
    required String patronId,
  }) async {
    await _assertPatronExists(enterpriseId, patronId);
    final result = await _db.execute(
      Sql.named('''
        UPDATE vehicles
        SET patron_id = @patronId
        WHERE vehicle_id = @vehicleId
          AND enterprise_id = @enterpriseId
      '''),
      parameters: {
        'patronId': patronId,
        'vehicleId': vehicleId,
        'enterpriseId': enterpriseId,
      },
    );
    if (result.affectedRows == 0) {
      throw PatronValidationException('Vehicle not found for patron link.');
    }
  }

  Future<Map<String, dynamic>> addSecondaryPhone({
    required AuthContext auth,
    required String patronId,
    required String rawPhone,
  }) async {
    final phone = normalizePhoneNumber(rawPhone);
    if (!isValidPhoneNumber(phone)) {
      throw PatronValidationException('Secondary phone must be a valid 10-digit number.');
    }

    final patron = await _findPatronRow(auth.enterpriseId, patronId);
    if (patron == null) {
      throw PatronNotFoundException(patronId);
    }

    if (patron['primary_phone'] == phone) {
      throw PatronValidationException('Secondary phone cannot match the primary phone.');
    }

    final existingPrimary = await _findByPrimaryPhone(auth.enterpriseId, phone);
    if (existingPrimary != null) {
      throw PatronValidationException(
        'This number is already a primary account. Merge accounts instead.',
      );
    }

    try {
      await _db.execute(
        Sql.named('''
          INSERT INTO patron_secondary_phones (patron_id, enterprise_id, secondary_phone)
          VALUES (@patronId, @enterpriseId, @phone)
        '''),
        parameters: {
          'patronId': patronId,
          'enterpriseId': auth.enterpriseId,
          'phone': phone,
        },
      );
    } on UniqueViolationException {
      throw PatronValidationException('This secondary phone is already registered.');
    }

    return {'patronId': patronId, 'secondaryPhone': phone};
  }

  Future<void> removeSecondaryPhone({
    required AuthContext auth,
    required String patronId,
    required String rawPhone,
  }) async {
    final phone = normalizePhoneNumber(rawPhone);
    final result = await _db.execute(
      Sql.named('''
        DELETE FROM patron_secondary_phones
        WHERE patron_id = @patronId
          AND enterprise_id = @enterpriseId
          AND secondary_phone = @phone
      '''),
      parameters: {
        'patronId': patronId,
        'enterpriseId': auth.enterpriseId,
        'phone': phone,
      },
    );
    if (result.affectedRows == 0) {
      throw PatronValidationException('Secondary phone not found.');
    }
  }

  Future<Map<String, dynamic>> changePrimaryPhone({
    required AuthContext auth,
    required String patronId,
    required String rawPhone,
  }) async {
    if (auth.role != 'OWNER') {
      throw PatronForbiddenException('Only owners can change a primary phone number.');
    }

    final phone = normalizePhoneNumber(rawPhone);
    if (!isValidPhoneNumber(phone)) {
      throw PatronValidationException('Phone must be a valid 10-digit Indian mobile number.');
    }

    final patron = await _findPatronRow(auth.enterpriseId, patronId);
    if (patron == null) {
      throw PatronNotFoundException(patronId);
    }

    final secondaryConflict = await _findSecondaryOwner(auth.enterpriseId, phone);
    if (secondaryConflict != null && secondaryConflict['patron_id'] != patronId) {
      throw PatronPhoneConflictException(
        existingPatronId: secondaryConflict['patron_id'] as String,
        displayName: secondaryConflict['display_name'] as String?,
        maskedPrimaryPhone: maskPhoneNumber(secondaryConflict['primary_phone'] as String),
      );
    }

    final existingPrimary = await _findByPrimaryPhone(auth.enterpriseId, phone);
    if (existingPrimary != null && existingPrimary['patron_id'] != patronId) {
      throw PatronValidationException(
        'This number is already the primary phone for another account. Merge accounts instead.',
      );
    }

    try {
      await _db.execute(
        Sql.named('''
          UPDATE patrons
          SET primary_phone = @phone, updated_at = NOW()
          WHERE patron_id = @patronId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'phone': phone,
          'patronId': patronId,
          'enterpriseId': auth.enterpriseId,
        },
      );
    } on UniqueViolationException {
      throw PatronValidationException('Primary phone is already in use.');
    }

    await _db.execute(
      Sql.named('''
        UPDATE vehicles
        SET owner_phone = @phone
        WHERE patron_id = @patronId
          AND enterprise_id = @enterpriseId
      '''),
      parameters: {
        'phone': phone,
        'patronId': patronId,
        'enterpriseId': auth.enterpriseId,
      },
    );

    final updated = await _findPatronRow(auth.enterpriseId, patronId);
    return _serializePatronDetail(auth, updated!);
  }

  Future<Map<String, dynamic>> mergePatrons({
    required AuthContext auth,
    required String sourcePatronId,
    required String targetPatronId,
  }) async {
    if (auth.role != 'OWNER') {
      throw PatronForbiddenException('Only owners can merge patron accounts.');
    }
    if (sourcePatronId == targetPatronId) {
      throw PatronValidationException('Cannot merge a patron into itself.');
    }

    final source = await _findPatronRow(auth.enterpriseId, sourcePatronId);
    final target = await _findPatronRow(auth.enterpriseId, targetPatronId);
    if (source == null || target == null) {
      throw PatronNotFoundException(
        source == null ? sourcePatronId : targetPatronId,
      );
    }

    await _db.execute(
      Sql.named('''
        INSERT INTO patron_secondary_phones (patron_id, enterprise_id, secondary_phone)
        VALUES (@patronId, @enterpriseId, @phone)
        ON CONFLICT (enterprise_id, secondary_phone) DO NOTHING
      '''),
      parameters: {
        'patronId': targetPatronId,
        'enterpriseId': auth.enterpriseId,
        'phone': source['primary_phone'],
      },
    );

    await _db.execute(
        Sql.named('''
          UPDATE patron_secondary_phones
          SET patron_id = @targetPatronId
          WHERE patron_id = @sourcePatronId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'targetPatronId': targetPatronId,
          'sourcePatronId': sourcePatronId,
          'enterpriseId': auth.enterpriseId,
        },
      );

      await _db.execute(
        Sql.named('''
          UPDATE vehicles
          SET patron_id = @targetPatronId,
              owner_phone = @targetPhone
          WHERE patron_id = @sourcePatronId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'targetPatronId': targetPatronId,
          'targetPhone': target['primary_phone'],
          'sourcePatronId': sourcePatronId,
          'enterpriseId': auth.enterpriseId,
        },
      );

      await _db.execute(
        Sql.named('''
          UPDATE jobs
          SET patron_id = @targetPatronId
          WHERE patron_id = @sourcePatronId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'targetPatronId': targetPatronId,
          'sourcePatronId': sourcePatronId,
          'enterpriseId': auth.enterpriseId,
        },
      );

      await _db.execute(
        Sql.named('''
          UPDATE patron_tier_overrides
          SET patron_id = @targetPatronId
          WHERE patron_id = @sourcePatronId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'targetPatronId': targetPatronId,
          'sourcePatronId': sourcePatronId,
          'enterpriseId': auth.enterpriseId,
        },
      );

    await _db.execute(
      Sql.named('''
        DELETE FROM patrons
        WHERE patron_id = @sourcePatronId
          AND enterprise_id = @enterpriseId
      '''),
      parameters: {
        'sourcePatronId': sourcePatronId,
        'enterpriseId': auth.enterpriseId,
      },
    );

    await _loyalty.refreshPatron(targetPatronId);
    return getPatron(auth, targetPatronId);
  }

  Future<String?> resolvePatronIdByPhone(String enterpriseId, String rawPhone) async {
    final phone = normalizePhoneNumber(rawPhone);
    if (!isValidPhoneNumber(phone)) {
      return null;
    }

    final primary = await _findByPrimaryPhone(enterpriseId, phone);
    if (primary != null) {
      return primary['patron_id'] as String;
    }

    final secondary = await _findSecondaryOwner(enterpriseId, phone);
    return secondary?['patron_id'] as String?;
  }

  Future<Map<String, dynamic>?> getPatronTierForVehicle(
    String enterpriseId,
    String vehicleId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT p.patron_id, p.tier, p.display_name, p.primary_phone
        FROM vehicles v
        JOIN patrons p ON p.patron_id = v.patron_id
        WHERE v.vehicle_id = @vehicleId
          AND v.enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'vehicleId': vehicleId,
        'enterpriseId': enterpriseId,
      },
    );
    if (result.isEmpty) {
      return null;
    }
    final row = result.first.toColumnMap();
    return {
      'patronId': row['patron_id'],
      'loyaltyTier': row['tier'],
      'displayName': row['display_name'],
      'primaryPhone': row['primary_phone'],
    };
  }

  bool _canViewFinancials(AuthContext auth) =>
      auth.role == 'OWNER';

  Map<String, dynamic> _serializePatronListItem(
    AuthContext auth,
    Map<String, dynamic> row,
  ) {
    final base = {
      'patronId': row['patron_id'],
      'displayName': row['display_name'],
      'tier': row['tier'],
      'vehicleCount': row['vehicle_count'],
    };

    if (_canViewFinancials(auth)) {
      base['primaryPhone'] = row['primary_phone'];
      base['visitsLast365d'] = row['visits_last_365d'];
      base['spendInrLast365d'] = _parseNum(row['spend_inr_last_365d']);
      base['weightedScore'] = _parseNumNullable(row['weighted_score']);
    } else {
      base['maskedPrimaryPhone'] = maskPhoneNumber(row['primary_phone'] as String);
    }

    return base;
  }

  Future<Map<String, dynamic>> _serializePatronDetail(
    AuthContext auth,
    Map<String, dynamic> row,
  ) async {
    final fastTrack = await _activeFastTrack(row['patron_id'] as String);

    if (!_canViewFinancials(auth)) {
      return {
        'patronId': row['patron_id'],
        'displayName': row['display_name'],
        'maskedPrimaryPhone': maskPhoneNumber(row['primary_phone'] as String),
        'tier': row['tier'],
        'fastTrackActive': fastTrack != null,
        if (fastTrack != null) 'fastTrackExpiresAt': fastTrack,
      };
    }

    final secondaries = await _listSecondaryPhones(row['patron_id'] as String);

    return {
      'patronId': row['patron_id'],
      'displayName': row['display_name'],
      'primaryPhone': row['primary_phone'],
      'tier': row['tier'],
      'frequencyScore': row['frequency_score'],
      'monetaryScore': row['monetary_score'],
      'weightedScore': _parseNumNullable(row['weighted_score']),
      'visitsLast365d': row['visits_last_365d'],
      'spendInrLast365d': _parseNum(row['spend_inr_last_365d']),
      'tierCalculatedAt': _formatTimestampNullable(row['tier_calculated_at']),
      'fastTrackActive': fastTrack != null,
      if (fastTrack != null) 'fastTrackExpiresAt': fastTrack,
      'secondaryPhones': secondaries,
    };
  }

  Map<String, dynamic> _mapPatronSummary(Map<String, dynamic> row) {
    return {
      'patronId': row['patron_id'],
      'displayName': row['display_name'],
      'tier': row['tier'],
      'primaryPhone': row['primary_phone'],
    };
  }

  Map<String, dynamic> _mapVehicle(Map<String, dynamic> row) {
    return {
      'vehicleId': row['vehicle_id'],
      'enterpriseId': row['enterprise_id'],
      'registrationNumber': row['registration_number'],
      if (row['center_id'] != null) 'centerId': row['center_id'],
      if (row['make'] != null) 'make': row['make'],
      if (row['model'] != null) 'model': row['model'],
      if (row['color'] != null) 'color': row['color'],
      if (row['vehicle_type'] != null) 'vehicleType': row['vehicle_type'],
      if (row['owner_name'] != null) 'ownerName': row['owner_name'],
      if (row['owner_phone'] != null) 'ownerPhone': row['owner_phone'],
      if (row['patron_id'] != null) 'patronId': row['patron_id'],
    };
  }

  Future<List<String>> _listSecondaryPhones(String patronId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT secondary_phone
        FROM patron_secondary_phones
        WHERE patron_id = @patronId
        ORDER BY secondary_phone
      '''),
      parameters: {'patronId': patronId},
    );
    return result
        .map((row) => row.toColumnMap()['secondary_phone'] as String)
        .toList();
  }

  Future<String?> _activeFastTrack(String patronId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT expires_at
        FROM patron_tier_overrides
        WHERE patron_id = @patronId
          AND expires_at > NOW()
        ORDER BY expires_at DESC
        LIMIT 1
      '''),
      parameters: {'patronId': patronId},
    );
    if (result.isEmpty) {
      return null;
    }
    return _formatTimestampNullable(result.first.toColumnMap()['expires_at']);
  }

  Future<Map<String, dynamic>?> _findByPrimaryPhone(
    String enterpriseId,
    String phone,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT patron_id, enterprise_id, primary_phone, display_name, tier,
               visits_last_365d, spend_inr_last_365d, weighted_score,
               frequency_score, monetary_score, tier_calculated_at
        FROM patrons
        WHERE enterprise_id = @enterpriseId
          AND primary_phone = @phone
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId, 'phone': phone},
    );
    if (result.isEmpty) {
      return null;
    }
    return result.first.toColumnMap();
  }

  Future<Map<String, dynamic>?> _findSecondaryOwner(
    String enterpriseId,
    String phone,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT p.patron_id, p.primary_phone, p.display_name, p.tier,
               p.visits_last_365d, p.spend_inr_last_365d, p.weighted_score,
               p.frequency_score, p.monetary_score, p.tier_calculated_at
        FROM patron_secondary_phones s
        JOIN patrons p ON p.patron_id = s.patron_id
        WHERE s.enterprise_id = @enterpriseId
          AND s.secondary_phone = @phone
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId, 'phone': phone},
    );
    if (result.isEmpty) {
      return null;
    }
    return result.first.toColumnMap();
  }

  Future<Map<String, dynamic>?> _findPatronRow(
    String enterpriseId,
    String patronId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT patron_id, enterprise_id, primary_phone, display_name, tier,
               visits_last_365d, spend_inr_last_365d, weighted_score,
               frequency_score, monetary_score, tier_calculated_at
        FROM patrons
        WHERE enterprise_id = @enterpriseId
          AND patron_id = @patronId
        LIMIT 1
      '''),
      parameters: {'enterpriseId': enterpriseId, 'patronId': patronId},
    );
    if (result.isEmpty) {
      return null;
    }
    return result.first.toColumnMap();
  }

  Future<void> _assertPatronExists(String enterpriseId, String patronId) async {
    final row = await _findPatronRow(enterpriseId, patronId);
    if (row == null) {
      throw PatronNotFoundException(patronId);
    }
  }

  Future<String> _nextPatronId() async {
    final result = await _db.execute('SELECT gen_random_uuid()::text AS id');
    return result.first.toColumnMap()['id'] as String;
  }

  num _parseNum(dynamic value) {
    if (value is num) {
      return value;
    }
    return num.parse(value.toString());
  }

  num? _parseNumNullable(dynamic value) {
    if (value == null) {
      return null;
    }
    return _parseNum(value);
  }

  String? _formatTimestampNullable(dynamic value) {
    if (value == null) {
      return null;
    }
    if (value is DateTime) {
      return value.toUtc().toIso8601String();
    }
    return DateTime.parse(value.toString()).toUtc().toIso8601String();
  }
}

class PatronNotFoundException implements Exception {
  PatronNotFoundException(this.patronId);
  final String patronId;
}

class PatronValidationException implements Exception {
  PatronValidationException(this.message);
  final String message;
}

class PatronForbiddenException implements Exception {
  PatronForbiddenException(this.message);
  final String message;
}

class PatronPhoneConflictException implements Exception {
  PatronPhoneConflictException({
    required this.existingPatronId,
    this.displayName,
    required this.maskedPrimaryPhone,
  });

  final String existingPatronId;
  final String? displayName;
  final String maskedPrimaryPhone;
}
