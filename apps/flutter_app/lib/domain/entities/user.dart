import 'analytics.dart';

enum UserRole {
  owner('OWNER'),
  supervisor('SUPERVISOR'),
  technician('TECHNICIAN');

  const UserRole(this.value);

  final String value;

  static UserRole fromString(String value) {
    return UserRole.values.firstWhere(
      (role) => role.value == value,
      orElse: () => UserRole.technician,
    );
  }

  bool canViewOperationsAnalytics(AnalyticsSettings? settings) {
    switch (this) {
      case UserRole.owner:
        return true;
      case UserRole.supervisor:
        return settings?.supervisorAnalyticsEnabled ?? true;
      case UserRole.technician:
        return false;
    }
  }

  bool canViewFinancialAnalytics(AnalyticsSettings? settings) {
    switch (this) {
      case UserRole.owner:
        return true;
      case UserRole.supervisor:
        return (settings?.supervisorAnalyticsEnabled ?? true) &&
            (settings?.supervisorFinancialAccessEnabled ?? false);
      case UserRole.technician:
        return false;
    }
  }

  /// Whether the analytics tab should appear at all.
  bool canViewAnalytics(AnalyticsSettings? settings) =>
      canViewOperationsAnalytics(settings);

  bool get canViewCustomers =>
      this == UserRole.owner || this == UserRole.supervisor;

  bool get canViewPatronFinancials => this == UserRole.owner;

  bool get canLoadVehiclePhotos =>
      this == UserRole.owner || this == UserRole.supervisor;

  bool get canManageUsers => this == UserRole.owner;

  bool get canManageCenters => this == UserRole.owner;

  bool get canViewBays => this == UserRole.owner || this == UserRole.supervisor;
}

class User {
  const User({
    required this.userId,
    required this.enterpriseId,
    required this.email,
    required this.displayName,
    required this.role,
    this.centerId,
    this.isActive = true,
  });

  final String userId;
  final String enterpriseId;
  final String email;
  final String displayName;
  final UserRole role;
  final String? centerId;
  final bool isActive;

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      userId: json['userId'] as String,
      enterpriseId: json['enterpriseId'] as String,
      email: json['email'] as String,
      displayName: json['displayName'] as String,
      role: UserRole.fromString(json['role'] as String),
      centerId: json['centerId'] as String?,
      isActive: json['isActive'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'enterpriseId': enterpriseId,
    'email': email,
    'displayName': displayName,
    'role': role.value,
    if (centerId != null) 'centerId': centerId,
    'isActive': isActive,
  };
}

class AuthTokens {
  const AuthTokens({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;

  factory AuthTokens.fromJson(Map<String, dynamic> json) {
    return AuthTokens(
      accessToken: json['accessToken'] as String,
      refreshToken: json['refreshToken'] as String,
    );
  }
}

class AuthResult {
  const AuthResult({
    required this.tokens,
    required this.user,
  });

  final AuthTokens tokens;
  final User user;
}
