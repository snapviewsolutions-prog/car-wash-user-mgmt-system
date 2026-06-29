import 'install_mode.dart';

class AppConfig {
  const AppConfig._();

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );

  static String get discoveryBaseUrl {
    final configured = InstallMode.discoveryBaseUrl.trim();
    if (configured.isNotEmpty) {
      return configured.replaceAll(RegExp(r'/+$'), '');
    }
    return apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
  }
}
