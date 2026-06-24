class UserRecord {
  UserRecord({
    required this.userId,
    required this.enterpriseId,
    required this.email,
    required this.displayName,
    required this.passwordHash,
    required this.role,
    required this.isActive,
    this.centerId,
  });

  final String userId;
  final String enterpriseId;
  final String email;
  final String displayName;
  final String passwordHash;
  final String role;
  final String? centerId;
  final bool isActive;

  factory UserRecord.fromRow(Map<String, dynamic> row) {
    return UserRecord(
      userId: row['user_id'] as String,
      enterpriseId: row['enterprise_id'] as String,
      email: row['email'] as String,
      displayName: row['display_name'] as String,
      passwordHash: row['password_hash'] as String,
      role: row['role'] as String,
      centerId: row['center_id'] as String?,
      isActive: row['is_active'] as bool,
    );
  }

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'enterpriseId': enterpriseId,
    'email': email,
    'displayName': displayName,
    'role': role,
    if (centerId != null) 'centerId': centerId,
    'isActive': isActive,
  };
}
