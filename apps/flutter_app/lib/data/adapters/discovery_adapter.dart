import '../../domain/entities/activation_result.dart';

abstract class DiscoveryAdapter {
  Future<ActivationResult> activate({
    required String discoveryBaseUrl,
    required String enterpriseId,
    String? installCode,
  });

  Future<ActivationResult> resolveActivated({
    required String discoveryBaseUrl,
    required String enterpriseId,
  });

  Future<ActivationResult> verifyEnrollment({
    required String discoveryBaseUrl,
    required String token,
  });
}

class DiscoveryException implements Exception {
  DiscoveryException(this.message, {this.code, this.statusCode});

  final String message;
  final String? code;
  final int? statusCode;

  @override
  String toString() => message;
}
