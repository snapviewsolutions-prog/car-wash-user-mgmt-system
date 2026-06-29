import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 30-minute device-side cache for sync-type API responses.
class ApiCacheService {
  ApiCacheService._();
  static final ApiCacheService instance = ApiCacheService._();

  static const _ttl = Duration(minutes: 30);
  final Map<String, _CacheEntry> _memory = {};

  String keyFor(String namespace, Object payload) {
    final raw = jsonEncode(payload);
    return '$namespace:${raw.hashCode}';
  }

  Future<T?> get<T>(
    String cacheKey,
    T Function(Map<String, dynamic> json) decode,
  ) async {
    final mem = _memory[cacheKey];
    if (mem != null && !mem.isExpired) {
      return decode(mem.data);
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('api_cache_$cacheKey');
    final expMs = prefs.getInt('api_cache_exp_$cacheKey');
    if (raw == null || expMs == null) return null;
    if (DateTime.now().millisecondsSinceEpoch > expMs) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    _memory[cacheKey] = _CacheEntry(data, DateTime.fromMillisecondsSinceEpoch(expMs));
    return decode(data);
  }

  Future<void> put(String cacheKey, Map<String, dynamic> data) async {
    final expires = DateTime.now().add(_ttl);
    _memory[cacheKey] = _CacheEntry(data, expires);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('api_cache_$cacheKey', jsonEncode(data));
    await prefs.setInt('api_cache_exp_$cacheKey', expires.millisecondsSinceEpoch);
  }

  Future<void> invalidatePrefix(String namespacePrefix) async {
    _memory.removeWhere((k, _) => k.startsWith(namespacePrefix));
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith('api_cache_'));
    for (final k in keys) {
      if (k.contains(namespacePrefix)) {
        await prefs.remove(k);
      }
    }
  }

  Future<void> remove(String cacheKey) async {
    _memory.remove(cacheKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('api_cache_$cacheKey');
    await prefs.remove('api_cache_exp_$cacheKey');
  }
}

class _CacheEntry {
  _CacheEntry(this.data, this.expiresAt);
  final Map<String, dynamic> data;
  final DateTime expiresAt;
  bool get isExpired => DateTime.now().isAfter(expiresAt);
}
