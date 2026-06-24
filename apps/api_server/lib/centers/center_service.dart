import 'package:postgres/postgres.dart';

import '../auth/auth_context.dart';
import '../db/database.dart';

class CenterService {
  CenterService(this._connections);

  final ConnectionHolder _connections;
  Connection get _db => _connections.connection;

  Future<List<Map<String, dynamic>>> listCenters(AuthContext auth) async {
    final centersResult = await _db.execute(
      Sql.named('''
        SELECT center_id, enterprise_id, name
        FROM centers
        WHERE enterprise_id = @enterpriseId
        ORDER BY name
      '''),
      parameters: {'enterpriseId': auth.enterpriseId},
    );

    final baysByCenter = await _baysByCenter(auth.enterpriseId);

    return centersResult.map((row) {
      final center = row.toColumnMap();
      final centerId = center['center_id'] as String;
      return _mapCenter(center, bays: baysByCenter[centerId] ?? []);
    }).toList();
  }

  Future<Map<String, dynamic>> getCenter(
    AuthContext auth,
    String centerId,
  ) async {
    final center = await _findCenter(auth.enterpriseId, centerId);
    if (center == null) {
      throw CenterNotFoundException(centerId);
    }

    final bays = await _listBaysForCenter(auth.enterpriseId, centerId);
    return _mapCenter(center, bays: bays);
  }

  Future<Map<String, dynamic>> createCenter({
    required AuthContext auth,
    required String name,
  }) async {
    final centerId =
        '${auth.enterpriseId}-center-${DateTime.now().millisecondsSinceEpoch}';

    final result = await _db.execute(
      Sql.named('''
        INSERT INTO centers (center_id, enterprise_id, name)
        VALUES (@centerId, @enterpriseId, @name)
        RETURNING center_id, enterprise_id, name
      '''),
      parameters: {
        'centerId': centerId,
        'enterpriseId': auth.enterpriseId,
        'name': name,
      },
    );

    return _mapCenter(result.first.toColumnMap(), bays: const []);
  }

  Future<Map<String, dynamic>> updateCenter({
    required AuthContext auth,
    required String centerId,
    required String name,
  }) async {
    final result = await _db.execute(
      Sql.named('''
        UPDATE centers
        SET name = @name
        WHERE center_id = @centerId
          AND enterprise_id = @enterpriseId
        RETURNING center_id, enterprise_id, name
      '''),
      parameters: {
        'centerId': centerId,
        'enterpriseId': auth.enterpriseId,
        'name': name,
      },
    );

    if (result.isEmpty) {
      throw CenterNotFoundException(centerId);
    }

    final bays = await _listBaysForCenter(auth.enterpriseId, centerId);
    return _mapCenter(result.first.toColumnMap(), bays: bays);
  }

  Future<void> deleteCenter(AuthContext auth, String centerId) async {
    final center = await _findCenter(auth.enterpriseId, centerId);
    if (center == null) {
      throw CenterNotFoundException(centerId);
    }

    try {
      await _db.execute(
        Sql.named('''
          DELETE FROM bays
          WHERE center_id = @centerId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'centerId': centerId,
          'enterpriseId': auth.enterpriseId,
        },
      );

      final result = await _db.execute(
        Sql.named('''
          DELETE FROM centers
          WHERE center_id = @centerId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'centerId': centerId,
          'enterpriseId': auth.enterpriseId,
        },
      );

      if (result.affectedRows == 0) {
        throw CenterNotFoundException(centerId);
      }
    } on ForeignKeyViolationException {
      throw CenterConflictException(
        'Center cannot be deleted while referenced by users or jobs',
      );
    }
  }

  Future<List<Map<String, dynamic>>> listBays(
    AuthContext auth,
    String centerId,
  ) async {
    final center = await _findCenter(auth.enterpriseId, centerId);
    if (center == null) {
      throw CenterNotFoundException(centerId);
    }

    return _listBaysForCenter(auth.enterpriseId, centerId);
  }

  Future<Map<String, dynamic>> getBay(
    AuthContext auth,
    String centerId,
    String bayId,
  ) async {
    final bay = await _findBay(auth.enterpriseId, centerId, bayId);
    if (bay == null) {
      throw BayNotFoundException(bayId);
    }

    return _mapBay(bay);
  }

  Future<Map<String, dynamic>> createBay({
    required AuthContext auth,
    required String centerId,
    required String label,
    bool isActive = true,
  }) async {
    final center = await _findCenter(auth.enterpriseId, centerId);
    if (center == null) {
      throw CenterNotFoundException(centerId);
    }

    final bayId =
        '${auth.enterpriseId}-bay-${DateTime.now().millisecondsSinceEpoch}';

    final result = await _db.execute(
      Sql.named('''
        INSERT INTO bays (bay_id, center_id, enterprise_id, label, is_active)
        VALUES (@bayId, @centerId, @enterpriseId, @label, @isActive)
        RETURNING bay_id, center_id, label, is_active
      '''),
      parameters: {
        'bayId': bayId,
        'centerId': centerId,
        'enterpriseId': auth.enterpriseId,
        'label': label,
        'isActive': isActive,
      },
    );

    return _mapBay(result.first.toColumnMap());
  }

  Future<Map<String, dynamic>> updateBay({
    required AuthContext auth,
    required String centerId,
    required String bayId,
    required String label,
    required bool isActive,
  }) async {
    final result = await _db.execute(
      Sql.named('''
        UPDATE bays
        SET label = @label,
            is_active = @isActive
        WHERE bay_id = @bayId
          AND center_id = @centerId
          AND enterprise_id = @enterpriseId
        RETURNING bay_id, center_id, label, is_active
      '''),
      parameters: {
        'bayId': bayId,
        'centerId': centerId,
        'enterpriseId': auth.enterpriseId,
        'label': label,
        'isActive': isActive,
      },
    );

    if (result.isEmpty) {
      throw BayNotFoundException(bayId);
    }

    return _mapBay(result.first.toColumnMap());
  }

  Future<void> deleteBay(
    AuthContext auth,
    String centerId,
    String bayId,
  ) async {
    try {
      final result = await _db.execute(
        Sql.named('''
          DELETE FROM bays
          WHERE bay_id = @bayId
            AND center_id = @centerId
            AND enterprise_id = @enterpriseId
        '''),
        parameters: {
          'bayId': bayId,
          'centerId': centerId,
          'enterpriseId': auth.enterpriseId,
        },
      );

      if (result.affectedRows == 0) {
        throw BayNotFoundException(bayId);
      }
    } on ForeignKeyViolationException {
      throw BayConflictException(
        'Bay cannot be deleted while referenced by jobs',
      );
    }
  }

  Future<Map<String, dynamic>?> _findCenter(
    String enterpriseId,
    String centerId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT center_id, enterprise_id, name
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
      return null;
    }

    return result.first.toColumnMap();
  }

  Future<Map<String, dynamic>?> _findBay(
    String enterpriseId,
    String centerId,
    String bayId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT bay_id, center_id, label, is_active
        FROM bays
        WHERE bay_id = @bayId
          AND center_id = @centerId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'bayId': bayId,
        'centerId': centerId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first.toColumnMap();
  }

  Future<List<Map<String, dynamic>>> _listBaysForCenter(
    String enterpriseId,
    String centerId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT bay_id, center_id, label, is_active
        FROM bays
        WHERE enterprise_id = @enterpriseId
          AND center_id = @centerId
        ORDER BY label
      '''),
      parameters: {
        'enterpriseId': enterpriseId,
        'centerId': centerId,
      },
    );

    return result.map((row) => _mapBay(row.toColumnMap())).toList();
  }

  Future<Map<String, List<Map<String, dynamic>>>> _baysByCenter(
    String enterpriseId,
  ) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT bay_id, center_id, label, is_active
        FROM bays
        WHERE enterprise_id = @enterpriseId
        ORDER BY label
      '''),
      parameters: {'enterpriseId': enterpriseId},
    );

    final baysByCenter = <String, List<Map<String, dynamic>>>{};
    for (final row in result) {
      final bay = row.toColumnMap();
      final centerId = bay['center_id'] as String;
      baysByCenter.putIfAbsent(centerId, () => []).add(_mapBay(bay));
    }

    return baysByCenter;
  }

  Map<String, dynamic> _mapCenter(
    Map<String, dynamic> row, {
    required List<Map<String, dynamic>> bays,
  }) {
    return {
      'centerId': row['center_id'],
      'enterpriseId': row['enterprise_id'],
      'name': row['name'],
      'bays': bays,
    };
  }

  Map<String, dynamic> _mapBay(Map<String, dynamic> row) {
    return {
      'bayId': row['bay_id'],
      'centerId': row['center_id'],
      'label': row['label'],
      'isActive': row['is_active'],
    };
  }
}

class CenterNotFoundException implements Exception {
  CenterNotFoundException(this.centerId);

  final String centerId;
}

class BayNotFoundException implements Exception {
  BayNotFoundException(this.bayId);

  final String bayId;
}

class CenterConflictException implements Exception {
  CenterConflictException(this.message);

  final String message;
}

class BayConflictException implements Exception {
  BayConflictException(this.message);

  final String message;
}
