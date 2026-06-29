import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../data/adapters/auth_adapter.dart';
import '../../data/adapters/rest/dio_client.dart';
import '../../data/adapters/rest/rest_auth_adapter.dart';
import '../../domain/entities/analytics.dart';
import '../../domain/entities/bootstrap.dart';
import '../../domain/entities/user.dart';
import '../config/api_url_presets.dart';
import '../../data/adapters/discovery_adapter.dart';
import '../../domain/entities/activation_result.dart';
import '../../domain/entities/subscription.dart';
import '../config/app_config.dart';
import '../config/install_mode.dart';
import '../theme/theme_state.dart';
import 'discovery_providers.dart';
import '../storage/secure_storage_service.dart';
import 'providers.dart';

enum SessionStatus {
  loading,
  needsInstall,
  needsBootstrap,
  needsLogin,
  needsBiometric,
  authenticated,
}

class SessionState {
  const SessionState({
    required this.status,
    this.apiBaseUrl,
    this.discoveryBaseUrl,
    this.enterpriseId,
    this.bootstrap,
    this.subscription,
    this.user,
    this.accessToken,
    this.refreshToken,
    this.errorMessage,
  });

  final SessionStatus status;
  final String? apiBaseUrl;
  final String? discoveryBaseUrl;
  final String? enterpriseId;
  final Bootstrap? bootstrap;
  final Subscription? subscription;
  final User? user;
  final String? accessToken;
  final String? refreshToken;
  final String? errorMessage;

  SessionState copyWith({
    SessionStatus? status,
    String? apiBaseUrl,
    String? discoveryBaseUrl,
    String? enterpriseId,
    Bootstrap? bootstrap,
    Subscription? subscription,
    User? user,
    String? accessToken,
    String? refreshToken,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SessionState(
      status: status ?? this.status,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      discoveryBaseUrl: discoveryBaseUrl ?? this.discoveryBaseUrl,
      enterpriseId: enterpriseId ?? this.enterpriseId,
      bootstrap: bootstrap ?? this.bootstrap,
      subscription: subscription ?? this.subscription,
      user: user ?? this.user,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class SessionController extends Notifier<SessionState> {
  /// Re-lock only after the app has been backgrounded longer than this.
  static const backgroundLockGracePeriod = Duration(minutes: 2);

  final LocalAuthentication _localAuth = LocalAuthentication();

  int _backgroundLockSuppressCount = 0;
  DateTime? _backgroundedAt;

  SecureStorageService get _storage => ref.read(secureStorageProvider);

  AuthAdapter get _auth => ref.read(authAdapterProvider);

  void _syncAccessToken(String? token) {
    ref.read(dioClientProvider).setAccessToken(token);
    _auth.setAccessToken(token);
  }

  void _setupTokenRefresh() {
    ref.read(dioClientProvider).setTokenRefreshHandler(() async {
      final refreshToken = state.refreshToken ?? await _storage.readRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) return false;
      try {
        final tokens = await _auth.refresh(refreshToken);
        await _storage.writeTokens(
          accessToken: tokens.accessToken,
          refreshToken: tokens.refreshToken,
        );
        _syncAccessToken(tokens.accessToken);
        state = state.copyWith(
          accessToken: tokens.accessToken,
          refreshToken: tokens.refreshToken,
        );
        return true;
      } catch (_) {
        return false;
      }
    });
  }

  void _applyApiBaseUrl(String baseUrl) {
    ref.read(dioClientProvider).setBaseUrl(baseUrl);
  }

  @override
  SessionState build() {
    Future.microtask(_restore);
    return const SessionState(status: SessionStatus.loading);
  }

  DiscoveryAdapter get _discovery => ref.read(discoveryAdapterProvider);

  Future<String> _resolveDiscoveryBaseUrl() async {
    final bakedDiscovery = InstallMode.discoveryBaseUrl.trim();

    if (InstallMode.productionInstall && bakedDiscovery.isNotEmpty) {
      return normalizeApiBaseUrl(bakedDiscovery);
    }

    // Release builds: prefer baked DISCOVERY_BASE_URL over stale secure storage.
    if (bakedDiscovery.isNotEmpty && !InstallMode.showDeveloperPresets) {
      return normalizeApiBaseUrl(bakedDiscovery);
    }

    final stored = await _storage.readDiscoveryBaseUrl();
    if (stored != null && stored.trim().isNotEmpty) {
      return normalizeApiBaseUrl(stored);
    }

    if (bakedDiscovery.isNotEmpty) {
      return normalizeApiBaseUrl(bakedDiscovery);
    }

    final api = await _resolveApiBaseUrl();
    if (api != null) {
      return api;
    }
    return normalizeApiBaseUrl(AppConfig.discoveryBaseUrl);
  }

  Future<void> _restore() async {
    try {
      final discoveryBaseUrl = await _resolveDiscoveryBaseUrl();
      final apiBaseUrl = await _resolveApiBaseUrl();
      final subscription = await _storage.readSubscription();

      if (apiBaseUrl == null && InstallMode.productionInstall) {
        state = SessionState(
          status: SessionStatus.needsInstall,
          discoveryBaseUrl: discoveryBaseUrl,
        );
        return;
      }

      if (apiBaseUrl != null) {
        _applyApiBaseUrl(apiBaseUrl);
      }

      final enterpriseId = await _storage.readEnterpriseId();
      final bootstrap = await _storage.readBootstrap();
      final accessToken = await _storage.readAccessToken();
      final refreshToken = await _storage.readRefreshToken();
      final userJson = await _storage.readUserJson();

      if (enterpriseId == null || bootstrap == null) {
        state = SessionState(
          status: SessionStatus.needsInstall,
          apiBaseUrl: apiBaseUrl,
          discoveryBaseUrl: discoveryBaseUrl,
          subscription: subscription,
        );
        return;
      }

      if (accessToken == null || refreshToken == null || userJson == null) {
        state = SessionState(
          status: SessionStatus.needsLogin,
          apiBaseUrl: apiBaseUrl,
          discoveryBaseUrl: discoveryBaseUrl,
          enterpriseId: enterpriseId,
          bootstrap: bootstrap,
          subscription: subscription ?? bootstrap.subscription,
        );
        return;
      }

      final user = decodeUserJson(userJson);
      _syncAccessToken(accessToken);
      _setupTokenRefresh();
      state = SessionState(
        status: SessionStatus.needsBiometric,
        apiBaseUrl: apiBaseUrl,
        discoveryBaseUrl: discoveryBaseUrl,
        enterpriseId: enterpriseId,
        bootstrap: bootstrap,
        subscription: subscription ?? bootstrap.subscription,
        user: user,
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } catch (_) {
      await _storage.clearAll();
      _syncAccessToken(null);
      state = const SessionState(status: SessionStatus.needsInstall);
    }
  }

  Future<String?> _resolveApiBaseUrl() async {
    final stored = await _storage.readApiBaseUrl();
    if (stored != null && stored.trim().isNotEmpty) {
      return normalizeApiBaseUrl(stored);
    }
    if (InstallMode.productionInstall) {
      return null;
    }
    const compileTime = AppConfig.apiBaseUrl;
    if (compileTime.trim().isNotEmpty) {
      return normalizeApiBaseUrl(compileTime);
    }
    return null;
  }

  Future<void> configureDiscoveryUrl(String rawUrl) async {
    state = state.copyWith(clearError: true);
    try {
      final baseUrl = normalizeApiBaseUrl(rawUrl);
      await _verifyDiscoveryReachable(baseUrl);
      await _storage.writeDiscoveryBaseUrl(baseUrl);
      if (!InstallMode.productionInstall) {
        await _storage.writeApiBaseUrl(baseUrl);
        _applyApiBaseUrl(baseUrl);
      }
      state = state.copyWith(
        discoveryBaseUrl: baseUrl,
        apiBaseUrl: InstallMode.productionInstall ? state.apiBaseUrl : baseUrl,
      );
    } on FormatException catch (error) {
      state = state.copyWith(errorMessage: error.message);
    } on DioException catch (error) {
      state = state.copyWith(
        errorMessage:
            'Cannot reach discovery service. (${error.message})',
      );
    }
  }

  /// Dev-only legacy URL setup (manual API URL before activation).
  Future<void> completeInstall(String rawUrl) async {
    await configureDiscoveryUrl(rawUrl);
  }

  Future<void> completeActivation({
    required String enterpriseId,
    String? installCode,
  }) async {
    state = state.copyWith(clearError: true);
    try {
      final discoveryBase = await _resolveDiscoveryBaseUrl();
      final activation = await _discovery.activate(
        discoveryBaseUrl: discoveryBase,
        enterpriseId: enterpriseId,
        installCode: installCode,
      );
      await _applyActivationResult(activation, discoveryBaseUrl: discoveryBase);
    } on DiscoveryException catch (error) {
      state = state.copyWith(errorMessage: error.message);
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
    }
  }

  Future<void> completeQrEnrollment(String qrRaw) async {
    state = state.copyWith(clearError: true);
    try {
      final payload = parseDeviceEnrollmentQr(qrRaw);
      if (payload == null) {
        state = state.copyWith(errorMessage: 'Invalid device QR code.');
        return;
      }
      if (payload.isExpired) {
        state = state.copyWith(errorMessage: 'QR code expired. Ask the owner for a new one.');
        return;
      }

      final discoveryBase = await _resolveDiscoveryBaseUrl();
      final activation = await _discovery.verifyEnrollment(
        discoveryBaseUrl: discoveryBase,
        token: payload.token,
      );
      await _applyActivationResult(
        activation,
        discoveryBaseUrl: discoveryBase,
      );
    } on DiscoveryException catch (error) {
      state = state.copyWith(errorMessage: error.message);
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
    }
  }

  Future<void> resolveActivatedEnterprise(String enterpriseId) async {
    state = state.copyWith(clearError: true);
    try {
      final discoveryBase = await _resolveDiscoveryBaseUrl();
      final activation = await _discovery.resolveActivated(
        discoveryBaseUrl: discoveryBase,
        enterpriseId: enterpriseId,
      );
      await _applyActivationResult(activation, discoveryBaseUrl: discoveryBase);
    } on DiscoveryException catch (error) {
      state = state.copyWith(errorMessage: error.message);
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
    }
  }

  Future<void> _applyActivationResult(
    ActivationResult activation, {
    required String discoveryBaseUrl,
  }) async {
    final apiBaseUrl = normalizeApiBaseUrl(activation.apiBaseUrl);
    await _verifyApiHealth(apiBaseUrl);
    await _storage.writeDiscoveryBaseUrl(discoveryBaseUrl);
    await _storage.writeApiBaseUrl(apiBaseUrl);
    _applyApiBaseUrl(apiBaseUrl);

    final dataStore = ref.read(dataStoreAdapterProvider);
    final bootstrap = await dataStore.getBootstrap(activation.enterpriseId);
    await _storage.writeEnterpriseId(bootstrap.enterpriseId);
    await _storage.writeBootstrap(bootstrap);
    await _storage.writeSubscription(activation.subscription);

    final preset = ThemePreset.fromStorageKey(activation.themePreset);
    await ref.read(themeStateProvider.notifier).saveAppearance(
          preset: preset,
          emblemUrl: activation.logoUrl,
          imageStorage: ImageStorageType.cloud,
        );

    state = SessionState(
      status: SessionStatus.needsLogin,
      apiBaseUrl: apiBaseUrl,
      discoveryBaseUrl: discoveryBaseUrl,
      enterpriseId: bootstrap.enterpriseId,
      bootstrap: bootstrap,
      subscription: activation.subscription,
    );
  }

  Future<void> _verifyApiHealth(String baseUrl) async {
    final probe = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
      ),
    );
    final response = await probe.get<Map<String, dynamic>>('/health');
    final status = response.data?['status'];
    if (status != 'ok') {
      throw DioException(
        requestOptions: response.requestOptions,
        message: 'Health check failed',
      );
    }
  }

  /// Local Dart API exposes `/health`; the Discovery SAM stack does too after deploy.
  Future<void> _verifyDiscoveryReachable(String baseUrl) async {
    final probe = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    final health = await probe.get<Map<String, dynamic>>('/health');
    if (health.statusCode == 200 && health.data?['status'] == 'ok') {
      return;
    }
    throw DioException(
      requestOptions: health.requestOptions,
      response: health,
      message:
          'Cannot reach discovery service at $baseUrl (expected GET /health → status ok).',
    );
  }

  Future<void> bootstrapEnterprise(String enterpriseId) async {
    state = state.copyWith(clearError: true);
    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final bootstrap = await dataStore.getBootstrap(enterpriseId.trim());
      await _storage.writeEnterpriseId(bootstrap.enterpriseId);
      await _storage.writeBootstrap(bootstrap);
      state = SessionState(
        status: SessionStatus.needsLogin,
        apiBaseUrl: state.apiBaseUrl,
        discoveryBaseUrl: state.discoveryBaseUrl,
        enterpriseId: bootstrap.enterpriseId,
        bootstrap: bootstrap,
        subscription: bootstrap.subscription,
      );
    } on ApiException catch (error) {
      state = state.copyWith(errorMessage: error.message);
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
    }
  }

  Future<void> refreshBootstrap() async {
    final enterpriseId = state.enterpriseId;
    if (enterpriseId == null) {
      return;
    }

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final bootstrap = await dataStore.getBootstrap(enterpriseId);
      await _storage.writeBootstrap(bootstrap);
      state = state.copyWith(bootstrap: bootstrap);
      ref.invalidate(bootstrapProvider);
    } catch (_) {
      // Keep existing bootstrap if refresh fails.
    }
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    final enterpriseId = state.enterpriseId;
    if (enterpriseId == null) {
      state = state.copyWith(errorMessage: 'Enterprise not configured');
      return;
    }

    state = state.copyWith(clearError: true);
    try {
      final result = await _auth.login(
        enterpriseId: enterpriseId,
        email: email.trim(),
        password: password,
      );
      await _storage.writeTokens(
        accessToken: result.tokens.accessToken,
        refreshToken: result.tokens.refreshToken,
      );
      await _storage.writeUserJson(encodeUserJson(result.user));
      _syncAccessToken(result.tokens.accessToken);
      _setupTokenRefresh();
      state = SessionState(
        status: SessionStatus.authenticated,
        apiBaseUrl: state.apiBaseUrl,
        discoveryBaseUrl: state.discoveryBaseUrl,
        enterpriseId: enterpriseId,
        bootstrap: state.bootstrap,
        subscription: state.subscription,
        user: result.user,
        accessToken: result.tokens.accessToken,
        refreshToken: result.tokens.refreshToken,
      );
    } on ApiException catch (error) {
      state = state.copyWith(errorMessage: error.message);
    }
  }

  /// Skips background re-lock while a short-lived full-screen flow runs (e.g. system camera).
  void suppressBackgroundLock() {
    _backgroundLockSuppressCount++;
    _backgroundedAt = null;
  }

  void resumeBackgroundLock() {
    if (_backgroundLockSuppressCount > 0) {
      _backgroundLockSuppressCount--;
    }
  }

  /// Records background time; lock is applied on [onAppForegrounded] after the grace period.
  void onAppBackgrounded() {
    if (state.status != SessionStatus.authenticated) {
      return;
    }
    if (_backgroundLockSuppressCount > 0) {
      return;
    }
    _backgroundedAt = DateTime.now();
  }

  /// Locks the session when backgrounding exceeded [backgroundLockGracePeriod].
  void onAppForegrounded() {
    if (_backgroundLockSuppressCount > 0) {
      _backgroundedAt = null;
      return;
    }
    final backgroundedAt = _backgroundedAt;
    _backgroundedAt = null;
    if (backgroundedAt == null) {
      return;
    }
    if (DateTime.now().difference(backgroundedAt) < backgroundLockGracePeriod) {
      return;
    }
    lockOnBackground();
  }

  /// Returns the app to the biometric gate when backgrounded long enough.
  void lockOnBackground() {
    if (state.status != SessionStatus.authenticated) {
      return;
    }
    state = state.copyWith(status: SessionStatus.needsBiometric);
  }

  Future<bool> unlockWithBiometric() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      if (!canCheck && !isSupported) {
        state = state.copyWith(
          status: SessionStatus.authenticated,
          clearError: true,
        );
        return true;
      }

      final authenticated = await _localAuth.authenticate(
        localizedReason: 'Unlock Car Wash to continue',
        biometricOnly: false,
        // Resume biometric prompt after device screen lock / app backgrounding.
        persistAcrossBackgrounding: true,
      );
      if (authenticated) {
        state = state.copyWith(
          status: SessionStatus.authenticated,
          clearError: true,
        );
        return true;
      }
      return false;
    } on LocalAuthException catch (_) {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> updateAnalyticsSettings(AnalyticsSettings settings) async {
    final bootstrap = state.bootstrap;
    if (bootstrap == null) {
      return;
    }
    state = state.copyWith(
      bootstrap: Bootstrap(
        enterpriseId: bootstrap.enterpriseId,
        name: bootstrap.name,
        featureFlags: bootstrap.featureFlags,
        centers: bootstrap.centers,
        subscription: bootstrap.subscription,
        analyticsSettings: settings,
      ),
    );
    await _storage.writeBootstrap(state.bootstrap!);
  }

  Future<void> logout() async {
    await _storage.clearAuth();
    _syncAccessToken(null);
    state = SessionState(
      status: SessionStatus.needsLogin,
      apiBaseUrl: state.apiBaseUrl,
      discoveryBaseUrl: state.discoveryBaseUrl,
      enterpriseId: state.enterpriseId,
      bootstrap: state.bootstrap,
      subscription: state.subscription,
    );
  }

  Future<void> resetEnterprise() async {
    final apiBaseUrl = state.apiBaseUrl ?? await _storage.readApiBaseUrl();
    final discoveryBaseUrl =
        state.discoveryBaseUrl ?? await _storage.readDiscoveryBaseUrl();
    await _storage.clearEnterpriseSession();
    _syncAccessToken(null);
    state = SessionState(
      status: SessionStatus.needsInstall,
      apiBaseUrl: apiBaseUrl,
      discoveryBaseUrl: discoveryBaseUrl,
    );
  }

  Future<void> resetServer() async {
    await _storage.clearAll();
    _syncAccessToken(null);
    state = const SessionState(status: SessionStatus.needsInstall);
  }
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);
