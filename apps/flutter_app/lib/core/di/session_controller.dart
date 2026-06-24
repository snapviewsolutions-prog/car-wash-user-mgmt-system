import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../../data/adapters/auth_adapter.dart';
import '../../data/adapters/rest/dio_client.dart';
import '../../data/adapters/rest/rest_auth_adapter.dart';
import '../../domain/entities/bootstrap.dart';
import '../../domain/entities/user.dart';
import '../storage/secure_storage_service.dart';
import 'providers.dart';

enum SessionStatus {
  loading,
  needsBootstrap,
  needsLogin,
  needsBiometric,
  authenticated,
}

class SessionState {
  const SessionState({
    required this.status,
    this.enterpriseId,
    this.bootstrap,
    this.user,
    this.accessToken,
    this.refreshToken,
    this.errorMessage,
  });

  final SessionStatus status;
  final String? enterpriseId;
  final Bootstrap? bootstrap;
  final User? user;
  final String? accessToken;
  final String? refreshToken;
  final String? errorMessage;

  SessionState copyWith({
    SessionStatus? status,
    String? enterpriseId,
    Bootstrap? bootstrap,
    User? user,
    String? accessToken,
    String? refreshToken,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SessionState(
      status: status ?? this.status,
      enterpriseId: enterpriseId ?? this.enterpriseId,
      bootstrap: bootstrap ?? this.bootstrap,
      user: user ?? this.user,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class SessionController extends Notifier<SessionState> {
  final LocalAuthentication _localAuth = LocalAuthentication();

  SecureStorageService get _storage => ref.read(secureStorageProvider);

  AuthAdapter get _auth => ref.read(authAdapterProvider);

  void _syncAccessToken(String? token) {
    ref.read(dioClientProvider).setAccessToken(token);
    _auth.setAccessToken(token);
  }

  @override
  SessionState build() {
    Future.microtask(_restore);
    return const SessionState(status: SessionStatus.loading);
  }

  Future<void> _restore() async {
    try {
      final enterpriseId = await _storage.readEnterpriseId();
      final bootstrap = await _storage.readBootstrap();
      final accessToken = await _storage.readAccessToken();
      final refreshToken = await _storage.readRefreshToken();
      final userJson = await _storage.readUserJson();

      if (enterpriseId == null || bootstrap == null) {
        state = const SessionState(status: SessionStatus.needsBootstrap);
        return;
      }

      if (accessToken == null || refreshToken == null || userJson == null) {
        state = SessionState(
          status: SessionStatus.needsLogin,
          enterpriseId: enterpriseId,
          bootstrap: bootstrap,
        );
        return;
      }

      final user = decodeUserJson(userJson);
      _syncAccessToken(accessToken);
      state = SessionState(
        status: SessionStatus.needsBiometric,
        enterpriseId: enterpriseId,
        bootstrap: bootstrap,
        user: user,
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } catch (_) {
      await _storage.clearAll();
      _syncAccessToken(null);
      state = const SessionState(status: SessionStatus.needsBootstrap);
    }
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
        enterpriseId: bootstrap.enterpriseId,
        bootstrap: bootstrap,
      );
    } on ApiException catch (error) {
      state = state.copyWith(errorMessage: error.message);
    } catch (error) {
      state = state.copyWith(errorMessage: error.toString());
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
      state = SessionState(
        status: SessionStatus.authenticated,
        enterpriseId: enterpriseId,
        bootstrap: state.bootstrap,
        user: result.user,
        accessToken: result.tokens.accessToken,
        refreshToken: result.tokens.refreshToken,
      );
    } on ApiException catch (error) {
      state = state.copyWith(errorMessage: error.message);
    }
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
      );
      if (authenticated) {
        state = state.copyWith(
          status: SessionStatus.authenticated,
          clearError: true,
        );
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    await _storage.clearAuth();
    _syncAccessToken(null);
    state = SessionState(
      status: SessionStatus.needsLogin,
      enterpriseId: state.enterpriseId,
      bootstrap: state.bootstrap,
    );
  }

  Future<void> resetEnterprise() async {
    await _storage.clearAll();
    _syncAccessToken(null);
    state = const SessionState(status: SessionStatus.needsBootstrap);
  }
}

final sessionControllerProvider =
    NotifierProvider<SessionController, SessionState>(SessionController.new);
