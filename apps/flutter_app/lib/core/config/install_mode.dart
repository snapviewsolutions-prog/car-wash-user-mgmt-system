import 'package:flutter/foundation.dart';

/// Build-time install behaviour. Production store builds set [productionInstall].
class InstallMode {
  const InstallMode._();

  static const productionInstall = bool.fromEnvironment(
    'PRODUCTION_INSTALL',
    defaultValue: false,
  );

  static const discoveryBaseUrl = String.fromEnvironment(
    'DISCOVERY_BASE_URL',
    defaultValue: '',
  );

  static bool get showDeveloperPresets =>
      !productionInstall && (kDebugMode || kProfileMode);

  static bool get allowLocalImageStorage => showDeveloperPresets;
}
