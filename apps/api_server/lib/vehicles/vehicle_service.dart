import 'package:postgres/postgres.dart';

import '../auth/auth_context.dart';
import '../db/database.dart';
import '../patrons/patron_service.dart';
import '../patrons/phone_number.dart';
import 'registration_number.dart';
import 'vehicle_types.dart';

class VehicleService {
  VehicleService(this._connections, {PatronService? patronService})
      : _patrons = patronService ?? PatronService(_connections);

  final ConnectionHolder _connections;
  final PatronService _patrons;
  Connection get _db => _connections.connection;

  static const _vehicleSelect = '''
    v.vehicle_id, v.enterprise_id, v.center_id, v.registration_number,
    v.make, v.model, v.color, v.vehicle_type, v.owner_name, v.owner_phone,
    v.patron_id, p.tier AS loyalty_tier
  ''';

  static const _vehicleFrom = '''
    FROM vehicles v
    LEFT JOIN patrons p ON p.patron_id = v.patron_id
  ''';

  Future<List<Map<String, dynamic>>> listVehicles(
    AuthContext auth, {
    String? registrationNumber,
    String? centerId,
  }) async {
    final parameters = <String, dynamic>{
      'enterpriseId': auth.enterpriseId,
    };
    final filters = <String>['v.enterprise_id = @enterpriseId'];

    if (registrationNumber != null && registrationNumber.trim().isNotEmpty) {
      parameters['registrationNumber'] =
          normalizeRegistrationNumber(registrationNumber);
      filters.add('v.registration_number = @registrationNumber');
    }
    if (centerId != null && centerId.isNotEmpty) {
      parameters['centerId'] = centerId;
      filters.add('v.center_id = @centerId');
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT $_vehicleSelect
        $_vehicleFrom
        WHERE ${filters.join(' AND ')}
        ORDER BY v.registration_number
      '''),
      parameters: parameters,
    );

    return result.map((row) => _mapVehicle(row.toColumnMap())).toList();
  }

  /// Returns vehicle + customer contact for quick-fill when a plate is known.
  Future<Map<String, dynamic>?> lookupByRegistration(
    AuthContext auth,
    String registrationNumber,
  ) async {
    final normalized = normalizeRegistrationNumber(registrationNumber);
    if (normalized.isEmpty) {
      return null;
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT $_vehicleSelect
        $_vehicleFrom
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
      return null;
    }

    final vehicle = _mapVehicle(result.first.toColumnMap());
    return {
      'vehicle': vehicle,
      'customer': {
        if (vehicle['ownerName'] != null) 'name': vehicle['ownerName'],
        if (vehicle['ownerPhone'] != null) 'phone': vehicle['ownerPhone'],
      },
      if (vehicle['loyaltyTier'] != null) 'loyaltyTier': vehicle['loyaltyTier'],
    };
  }

  Future<Map<String, dynamic>> getVehicle(
    AuthContext auth,
    String vehicleId,
  ) async {
    final vehicle = await _findVehicle(auth.enterpriseId, vehicleId);
    if (vehicle == null) {
      throw VehicleNotFoundException(vehicleId);
    }
    return _mapVehicle(vehicle);
  }

  Future<Map<String, dynamic>> createVehicle({
    required AuthContext auth,
    required String registrationNumber,
    String? centerId,
    String? make,
    String? model,
    String? color,
    String? vehicleType,
    String? ownerName,
    String? ownerPhone,
  }) async {
    await _validateCenter(auth.enterpriseId, centerId);
    _validateVehicleType(vehicleType);

    final vehicleId =
        '${auth.enterpriseId}-vehicle-${DateTime.now().millisecondsSinceEpoch}';

    try {
      final normalizedPhone = ownerPhone != null
          ? normalizePhoneNumber(ownerPhone)
          : null;

      final result = await _db.execute(
        Sql.named('''
          INSERT INTO vehicles (
            vehicle_id, enterprise_id, center_id, registration_number,
            make, model, color, vehicle_type, owner_name, owner_phone
          )
          VALUES (
            @vehicleId, @enterpriseId, @centerId, @registrationNumber,
            @make, @model, @color, @vehicleType, @ownerName, @ownerPhone
          )
          RETURNING vehicle_id, enterprise_id, center_id, registration_number,
                    make, model, color, vehicle_type, owner_name, owner_phone, patron_id
        '''),
        parameters: {
          'vehicleId': vehicleId,
          'enterpriseId': auth.enterpriseId,
          'centerId': centerId,
          'registrationNumber': normalizeRegistrationNumber(registrationNumber),
          'make': make?.trim(),
          'model': model?.trim(),
          'color': color?.trim(),
          'vehicleType': vehicleType?.trim(),
          'ownerName': ownerName?.trim(),
          'ownerPhone': normalizedPhone,
        },
      );

      var vehicle = _mapVehicle(result.first.toColumnMap());
      if (normalizedPhone != null && isValidPhoneNumber(normalizedPhone)) {
        final patron = await _patrons.ensurePatronForPhone(
          enterpriseId: auth.enterpriseId,
          rawPhone: normalizedPhone,
          displayName: ownerName,
        );
        await _patrons.linkVehicleToPatron(
          enterpriseId: auth.enterpriseId,
          vehicleId: vehicleId,
          patronId: patron['patron_id'] as String,
        );
        final refreshed = await _findVehicle(auth.enterpriseId, vehicleId);
        if (refreshed != null) {
          vehicle = _mapVehicle(refreshed);
        }
      }

      return vehicle;
    } on UniqueViolationException {
      throw VehicleConflictException(
        'A vehicle with this registration number already exists.',
      );
    } on PatronPhoneConflictException catch (error) {
      throw VehiclePhoneConflictException(
        existingPatronId: error.existingPatronId,
        displayName: error.displayName,
        maskedPrimaryPhone: error.maskedPrimaryPhone,
      );
    }
  }

  Future<Map<String, dynamic>> updateVehicle({
    required AuthContext auth,
    required String vehicleId,
    String? registrationNumber,
    String? centerId,
    String? make,
    String? model,
    String? color,
    String? vehicleType,
    String? ownerName,
    String? ownerPhone,
    bool clearCenterId = false,
  }) async {
    if (centerId != null || clearCenterId) {
      await _validateCenter(auth.enterpriseId, clearCenterId ? null : centerId);
    }
    _validateVehicleType(vehicleType);

    try {
      final normalizedPhone = ownerPhone != null
          ? normalizePhoneNumber(ownerPhone)
          : null;

      final result = await _db.execute(
        Sql.named('''
          UPDATE vehicles
          SET registration_number = COALESCE(@registrationNumber, registration_number),
              center_id = CASE
                WHEN @clearCenterId THEN NULL
                WHEN @centerId IS NOT NULL THEN @centerId
                ELSE center_id
              END,
              make = COALESCE(@make, make),
              model = COALESCE(@model, model),
              color = COALESCE(@color, color),
              vehicle_type = COALESCE(@vehicleType, vehicle_type),
              owner_name = COALESCE(@ownerName, owner_name),
              owner_phone = COALESCE(@ownerPhone, owner_phone)
          WHERE vehicle_id = @vehicleId
            AND enterprise_id = @enterpriseId
          RETURNING vehicle_id, enterprise_id, center_id, registration_number,
                    make, model, color, vehicle_type, owner_name, owner_phone, patron_id
        '''),
        parameters: {
          'vehicleId': vehicleId,
          'enterpriseId': auth.enterpriseId,
          'registrationNumber': registrationNumber == null
              ? null
              : normalizeRegistrationNumber(registrationNumber),
          'centerId': centerId,
          'clearCenterId': clearCenterId,
          'make': make?.trim(),
          'model': model?.trim(),
          'color': color?.trim(),
          'vehicleType': vehicleType?.trim(),
          'ownerName': ownerName?.trim(),
          'ownerPhone': normalizedPhone ?? ownerPhone?.trim(),
        },
      );

      if (result.isEmpty) {
        throw VehicleNotFoundException(vehicleId);
      }

      var vehicle = _mapVehicle(result.first.toColumnMap());
      if (normalizedPhone != null && isValidPhoneNumber(normalizedPhone)) {
        final patron = await _patrons.ensurePatronForPhone(
          enterpriseId: auth.enterpriseId,
          rawPhone: normalizedPhone,
          displayName: ownerName,
        );
        await _patrons.linkVehicleToPatron(
          enterpriseId: auth.enterpriseId,
          vehicleId: vehicleId,
          patronId: patron['patron_id'] as String,
        );
        final refreshed = await _findVehicle(auth.enterpriseId, vehicleId);
        if (refreshed != null) {
          vehicle = _mapVehicle(refreshed);
        }
      }

      return vehicle;
    } on UniqueViolationException {
      throw VehicleConflictException(
        'A vehicle with this registration number already exists.',
      );
    } on PatronPhoneConflictException catch (error) {
      throw VehiclePhoneConflictException(
        existingPatronId: error.existingPatronId,
        displayName: error.displayName,
        maskedPrimaryPhone: error.maskedPrimaryPhone,
      );
    }
  }

  Future<void> deleteVehicle(AuthContext auth, String vehicleId) async {
    try {
      final result = await _db.execute(
        Sql.named('''
          DELETE FROM vehicles
          WHERE vehicle_id = @vehicleId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'vehicleId': vehicleId,
          'enterpriseId': auth.enterpriseId,
        },
      );

      if (result.affectedRows == 0) {
        throw VehicleNotFoundException(vehicleId);
      }
    } on ForeignKeyViolationException {
      throw VehicleConflictException(
        'Vehicle cannot be deleted while referenced by jobs.',
      );
    }
  }

  Future<Map<String, dynamic>?> _findVehicle(
    String enterpriseId,
    String vehicleId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT $_vehicleSelect
        $_vehicleFrom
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

    return result.first.toColumnMap();
  }

  Future<void> _validateCenter(String enterpriseId, String? centerId) async {
    if (centerId == null) {
      return;
    }

    final result = await _db.execute(
      Sql.named('''
        SELECT center_id
        FROM centers
        WHERE center_id = @centerId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'centerId': centerId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      throw VehicleValidationException(
        'centerId does not belong to this enterprise.',
      );
    }
  }

  void _validateVehicleType(String? vehicleType) {
    if (!VehicleTypes.isValidStored(vehicleType)) {
      throw VehicleValidationException(
        'vehicleType must be a known type or custom text (not "Others").',
      );
    }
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
      if (row['loyalty_tier'] != null) 'loyaltyTier': row['loyalty_tier'],
    };
  }
}

class VehicleNotFoundException implements Exception {
  VehicleNotFoundException(this.vehicleId);

  final String vehicleId;
}

class VehicleConflictException implements Exception {
  VehicleConflictException(this.message);

  final String message;
}

class VehicleValidationException implements Exception {
  VehicleValidationException(this.message);

  final String message;
}

class VehiclePhoneConflictException implements Exception {
  VehiclePhoneConflictException({
    required this.existingPatronId,
    this.displayName,
    required this.maskedPrimaryPhone,
  });

  final String existingPatronId;
  final String? displayName;
  final String maskedPrimaryPhone;
}
