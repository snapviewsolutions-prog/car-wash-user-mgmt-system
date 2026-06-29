import 'subscription.dart';

class ActivationResult {
  const ActivationResult({
    required this.enterpriseId,
    required this.name,
    required this.apiBaseUrl,
    required this.themePreset,
    required this.subscription,
    this.logoUrl,
    this.awsAccountId,
  });

  final String enterpriseId;
  final String name;
  final String apiBaseUrl;
  final String themePreset;
  final Subscription subscription;
  final String? logoUrl;
  final String? awsAccountId;

  factory ActivationResult.fromJson(Map<String, dynamic> json) {
    return ActivationResult(
      enterpriseId: json['enterpriseId'] as String,
      name: json['name'] as String,
      apiBaseUrl: json['apiBaseUrl'] as String,
      themePreset: json['themePreset'] as String? ?? 'golden_premium',
      subscription: Subscription.fromJson(
        json['subscription'] as Map<String, dynamic>?,
      ),
      logoUrl: json['logoUrl'] as String?,
      awsAccountId: json['awsAccountId'] as String?,
    );
  }
}

class DeviceEnrollmentPayload {
  const DeviceEnrollmentPayload({
    required this.enterpriseId,
    required this.apiBaseUrl,
    required this.token,
    required this.exp,
  });

  final String enterpriseId;
  final String apiBaseUrl;
  final String token;
  final int exp;

  factory DeviceEnrollmentPayload.fromJson(Map<String, dynamic> json) {
    return DeviceEnrollmentPayload(
      enterpriseId: json['enterpriseId'] as String,
      apiBaseUrl: json['apiBaseUrl'] as String,
      token: json['token'] as String,
      exp: json['exp'] as int,
    );
  }

  bool get isExpired {
    final nowSeconds = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    return nowSeconds > exp;
  }
}
