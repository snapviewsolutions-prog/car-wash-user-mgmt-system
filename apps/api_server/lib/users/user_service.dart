import 'package:bcrypt/bcrypt.dart';
import 'package:postgres/postgres.dart';

import '../auth/auth_context.dart';
import '../db/database.dart';
import '../models/user_record.dart';

class UserService {
  UserService(this._connections);

  final ConnectionHolder _connections;
  Connection get _db => _connections.connection;

  static const _roles = {'OWNER', 'SUPERVISOR', 'TECHNICIAN'};

  Future<Map<String, dynamic>> getMe(AuthContext auth) async {
    final user = await _findUser(auth.enterpriseId, auth.userId);
    if (user == null) {
      throw UserNotFoundException(auth.userId);
    }
    return user.toJson();
  }

  Future<List<Map<String, dynamic>>> listUsers(AuthContext auth) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT user_id, enterprise_id, email, display_name, password_hash, role, center_id, is_active
        FROM users
        WHERE enterprise_id = @enterpriseId
          AND is_active = TRUE
        ORDER BY display_name
      '''),
      parameters: {'enterpriseId': auth.enterpriseId},
    );

    return result
        .map((row) => UserRecord.fromRow(row.toColumnMap()).toJson())
        .toList();
  }

  Future<Map<String, dynamic>> getUser(AuthContext auth, String userId) async {
    final user = await _findUser(auth.enterpriseId, userId);
    if (user == null) {
      throw UserNotFoundException(userId);
    }
    return user.toJson();
  }

  Future<Map<String, dynamic>> createUser({
    required AuthContext auth,
    required String email,
    required String displayName,
    required String password,
    required String role,
    String? centerId,
    bool isActive = true,
  }) async {
    _validateRole(role);
    await _validateCenter(auth.enterpriseId, centerId);

    final userId =
        '${auth.enterpriseId}-user-${DateTime.now().millisecondsSinceEpoch}';
    final passwordHash = BCrypt.hashpw(password, BCrypt.gensalt());

    try {
      final result = await _db.execute(
        Sql.named('''
          INSERT INTO users (
            user_id, enterprise_id, email, display_name, password_hash, role, center_id, is_active
          )
          VALUES (
            @userId, @enterpriseId, @email, @displayName, @passwordHash, @role, @centerId, @isActive
          )
          RETURNING user_id, enterprise_id, email, display_name, password_hash, role, center_id, is_active
        '''),
        parameters: {
          'userId': userId,
          'enterpriseId': auth.enterpriseId,
          'email': email.trim().toLowerCase(),
          'displayName': displayName.trim(),
          'passwordHash': passwordHash,
          'role': role,
          'centerId': centerId,
          'isActive': isActive,
        },
      );

      return UserRecord.fromRow(result.first.toColumnMap()).toJson();
    } on UniqueViolationException {
      throw UserConflictException('A user with this email already exists.');
    }
  }

  Future<Map<String, dynamic>> updateUser({
    required AuthContext auth,
    required String userId,
    String? email,
    String? displayName,
    String? password,
    String? role,
    String? centerId,
    bool? isActive,
    bool clearCenterId = false,
  }) async {
    final existing = await _findUser(auth.enterpriseId, userId);
    if (existing == null) {
      throw UserNotFoundException(userId);
    }

    if (role != null) {
      _validateRole(role);
    }
    if (centerId != null || clearCenterId) {
      await _validateCenter(auth.enterpriseId, clearCenterId ? null : centerId);
    }

    final passwordHash =
        password != null ? BCrypt.hashpw(password, BCrypt.gensalt()) : null;

    try {
      final result = await _db.execute(
        Sql.named('''
          UPDATE users
          SET email = COALESCE(@email, email),
              display_name = COALESCE(@displayName, display_name),
              password_hash = COALESCE(@passwordHash, password_hash),
              role = COALESCE(@role, role),
              center_id = CASE
                WHEN @clearCenterId THEN NULL
                WHEN @centerId IS NOT NULL THEN @centerId
                ELSE center_id
              END,
              is_active = COALESCE(@isActive, is_active)
          WHERE user_id = @userId
            AND enterprise_id = @enterpriseId
          RETURNING user_id, enterprise_id, email, display_name, password_hash, role, center_id, is_active
        '''),
        parameters: {
          'userId': userId,
          'enterpriseId': auth.enterpriseId,
          'email': email?.trim().toLowerCase(),
          'displayName': displayName?.trim(),
          'passwordHash': passwordHash,
          'role': role,
          'centerId': centerId,
          'clearCenterId': clearCenterId,
          'isActive': isActive,
        },
      );

      if (result.isEmpty) {
        throw UserNotFoundException(userId);
      }

      return UserRecord.fromRow(result.first.toColumnMap()).toJson();
    } on UniqueViolationException {
      throw UserConflictException('A user with this email already exists.');
    }
  }

  Future<void> deleteUser(AuthContext auth, String userId) async {
    if (userId == auth.userId) {
      throw UserConflictException('You cannot delete your own account.');
    }

    final result = await _db.execute(
      Sql.named('''
        UPDATE users
        SET is_active = FALSE
        WHERE user_id = @userId
          AND enterprise_id = @enterpriseId
      '''),
      parameters: {
        'userId': userId,
        'enterpriseId': auth.enterpriseId,
      },
    );

    if (result.affectedRows == 0) {
      throw UserNotFoundException(userId);
    }
  }

  Future<UserRecord?> _findUser(String enterpriseId, String userId) async {
    final result = await _db.execute(
      Sql.named('''
        SELECT user_id, enterprise_id, email, display_name, password_hash, role, center_id, is_active
        FROM users
        WHERE user_id = @userId
          AND enterprise_id = @enterpriseId
        LIMIT 1
      '''),
      parameters: {
        'userId': userId,
        'enterpriseId': enterpriseId,
      },
    );

    if (result.isEmpty) {
      return null;
    }

    return UserRecord.fromRow(result.first.toColumnMap());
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
      throw UserValidationException('centerId does not belong to this enterprise.');
    }
  }

  void _validateRole(String role) {
    if (!_roles.contains(role)) {
      throw UserValidationException(
        'role must be one of: ${_roles.join(', ')}',
      );
    }
  }
}

class UserNotFoundException implements Exception {
  UserNotFoundException(this.userId);

  final String userId;
}

class UserConflictException implements Exception {
  UserConflictException(this.message);

  final String message;
}

class UserValidationException implements Exception {
  UserValidationException(this.message);

  final String message;
}
