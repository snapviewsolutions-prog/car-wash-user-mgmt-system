import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/entities/bootstrap.dart';
import '../../domain/entities/subscription.dart';

class SecureStorageService {
  SecureStorageService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const enterpriseIdKey = 'enterprise_id';
  static const bootstrapKey = 'bootstrap_json';
  static const accessTokenKey = 'access_token';
  static const refreshTokenKey = 'refresh_token';
  static const userKey = 'user_json';
  static const themePresetKey = 'theme_preset';
  static const brandEmblemUrlKey = 'brand_emblem_url';
  static const imageStorageTypeKey = 'image_storage_type';
  static const storageReservationStatusKey = 'storage_reservation_status';
  static const apiBaseUrlKey = 'api_base_url';
  static const subscriptionKey = 'subscription_json';
  static const discoveryBaseUrlKey = 'discovery_base_url';

  Future<String?> readApiBaseUrl() => _storage.read(key: apiBaseUrlKey);

  Future<void> writeApiBaseUrl(String url) =>
      _storage.write(key: apiBaseUrlKey, value: url);

  Future<void> clearApiBaseUrl() => _storage.delete(key: apiBaseUrlKey);

  Future<void> writeEnterpriseId(String enterpriseId) =>
      _storage.write(key: enterpriseIdKey, value: enterpriseId);

  Future<Bootstrap?> readBootstrap() async {
    final raw = await _storage.read(key: bootstrapKey);
    if (raw == null) {
      return null;
    }
    return Bootstrap.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> writeBootstrap(Bootstrap bootstrap) => _storage.write(
    key: bootstrapKey,
    value: jsonEncode(bootstrap.toJson()),
  );

  Future<String?> readAccessToken() => _storage.read(key: accessTokenKey);

  Future<String?> readRefreshToken() => _storage.read(key: refreshTokenKey);

  Future<void> writeTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: accessTokenKey, value: accessToken);
    await _storage.write(key: refreshTokenKey, value: refreshToken);
  }

  Future<void> writeUserJson(String userJson) =>
      _storage.write(key: userKey, value: userJson);

  Future<String?> readUserJson() => _storage.read(key: userKey);

  Future<void> clearAuth() async {
    await _storage.delete(key: accessTokenKey);
    await _storage.delete(key: refreshTokenKey);
    await _storage.delete(key: userKey);
  }

  Future<void> clearAll() async {
    await _storage.deleteAll();
  }

  Future<String?> readEnterpriseId() => _storage.read(key: enterpriseIdKey);

  /// Clears enterprise/bootstrap/auth but keeps install-time API URL.
  Future<void> clearEnterpriseSession() async {
    await _storage.delete(key: enterpriseIdKey);
    await _storage.delete(key: bootstrapKey);
    await clearAuth();
  }

  Future<String?> readThemePreset() => _storage.read(key: themePresetKey);

  Future<void> writeThemePreset(String preset) =>
      _storage.write(key: themePresetKey, value: preset);

  Future<String?> readBrandEmblemUrl() => _storage.read(key: brandEmblemUrlKey);

  Future<void> writeBrandEmblemUrl(String? url) async {
    if (url == null || url.trim().isEmpty) {
      await _storage.delete(key: brandEmblemUrlKey);
      return;
    }
    await _storage.write(key: brandEmblemUrlKey, value: url.trim());
  }

  Future<String?> readImageStorageType() =>
      _storage.read(key: imageStorageTypeKey);

  Future<void> writeImageStorageType(String type) =>
      _storage.write(key: imageStorageTypeKey, value: type);

  Future<String?> readStorageReservationStatus() =>
      _storage.read(key: storageReservationStatusKey);

  Future<void> writeStorageReservationStatus(String status) => _storage.write(
        key: storageReservationStatusKey,
        value: status,
      );

  Future<void> writeDiscoveryBaseUrl(String url) =>
      _storage.write(key: discoveryBaseUrlKey, value: url);

  Future<String?> readDiscoveryBaseUrl() => _storage.read(key: discoveryBaseUrlKey);

  Future<void> writeSubscription(Subscription subscription) => _storage.write(
        key: subscriptionKey,
        value: jsonEncode(subscription.toJson()),
      );

  Future<Subscription?> readSubscription() async {
    final raw = await _storage.read(key: subscriptionKey);
    if (raw == null) {
      return null;
    }
    return Subscription.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}
