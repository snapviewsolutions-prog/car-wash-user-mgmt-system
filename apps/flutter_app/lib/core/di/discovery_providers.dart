import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/adapters/discovery_adapter.dart';
import '../../data/adapters/rest/rest_discovery_adapter.dart';
import '../../domain/entities/activation_result.dart';

final discoveryAdapterProvider = Provider<DiscoveryAdapter>(
  (ref) => RestDiscoveryAdapter(),
);

DeviceEnrollmentPayload? parseDeviceEnrollmentQr(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  try {
    final json = jsonDecode(trimmed) as Map<String, dynamic>;
    if (json['type'] != 'device_enrollment') {
      return null;
    }
    return DeviceEnrollmentPayload.fromJson(json);
  } catch (_) {
    return null;
  }
}
