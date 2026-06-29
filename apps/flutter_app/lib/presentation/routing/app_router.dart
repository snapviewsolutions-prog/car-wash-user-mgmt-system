import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/session_controller.dart';
import '../../domain/entities/user.dart';
import '../screens/customers/customers_screen.dart';
import '../screens/customers/customer_detail_screen.dart';
import '../screens/analytics/analytics_screen.dart';
import '../screens/bays/bay_overview_screen.dart';
import '../screens/biometric_lock_screen.dart';
import '../screens/bootstrap_result_screen.dart';
import '../screens/bootstrap_screen.dart';
import '../screens/jobs/create_job_screen.dart';
import '../screens/jobs/job_detail_screen.dart';
import '../screens/jobs/job_queue_screen.dart';
import '../screens/install_screen.dart';
import '../screens/login_screen.dart';
import '../screens/main_shell.dart';
import '../screens/scan_device_qr_screen.dart';
import '../screens/settings/analytics_settings_screen.dart';
import '../screens/settings/center_service_prices_screen.dart';
import '../screens/settings/connect_device_screen.dart';
import '../screens/settings/centers_screen.dart';
import '../screens/settings/users_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _shellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');

class AppRouter {
  AppRouter(this.ref);

  final Ref ref;

  late final GoRouter router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/install',
    refreshListenable: _SessionListenable(ref),
    redirect: (context, state) {
      final session = ref.read(sessionControllerProvider);
      final location = state.matchedLocation;

      switch (session.status) {
        case SessionStatus.loading:
          return location == '/install' ? null : '/install';
        case SessionStatus.needsInstall:
          return location == '/install' || location.startsWith('/install/')
              ? null
              : '/install';
        case SessionStatus.needsBootstrap:
          return location == '/install' || location.startsWith('/install/')
              ? null
              : '/install';
        case SessionStatus.needsLogin:
          if (location == '/bootstrap' ||
              location == '/bootstrap/result' ||
              location == '/install' ||
              location.startsWith('/install/')) {
            return '/login';
          }
          return location == '/login' ? null : '/login';
        case SessionStatus.needsBiometric:
          return location == '/lock' ? null : '/lock';
        case SessionStatus.authenticated:
          if (location == '/install' ||
              location.startsWith('/install/') ||
              location == '/bootstrap' ||
              location == '/login' ||
              location == '/lock') {
            return '/jobs';
          }
          if (location == '/settings') {
            return '/settings/users';
          }
          return _guardRoleRoute(session.user, location);
      }
    },
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(title: const Text('Navigation error')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              state.error?.toString() ?? 'Unknown route: ${state.uri}',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go('/install'),
              child: const Text('Back to setup'),
            ),
          ],
        ),
      ),
    ),
    routes: [
      GoRoute(
        path: '/install',
        builder: (context, state) => const InstallScreen(),
        routes: [
          GoRoute(
            path: 'scan',
            parentNavigatorKey: _rootNavigatorKey,
            builder: (context, state) => const ScanDeviceQrScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/bootstrap',
        builder: (context, state) => const BootstrapScreen(),
        routes: [
          GoRoute(
            path: 'result',
            builder: (context, state) => const BootstrapResultScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/lock',
        builder: (context, state) => const BiometricLockScreen(),
      ),
      GoRoute(
        path: '/connect-device',
        builder: (context, state) => const ConnectDeviceScreen(),
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => MainShell(child: child),
        routes: [
          GoRoute(
            path: '/jobs',
            builder: (context, state) => const JobQueueScreen(),
            routes: [
              GoRoute(
                path: 'create',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => CreateJobScreen(
                  insertAfterJobId: state.uri.queryParameters['insertAfter'],
                ),
              ),
              GoRoute(
                path: ':jobId',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => JobDetailScreen(
                  jobId: state.pathParameters['jobId']!,
                  captureMode: state.uri.queryParameters['capture'] == '1',
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/bays',
            builder: (context, state) => const BayOverviewScreen(),
          ),
          GoRoute(
            path: '/analytics',
            builder: (context, state) => const AnalyticsScreen(),
          ),
          GoRoute(
            path: '/customers',
            builder: (context, state) => const CustomersScreen(),
            routes: [
              GoRoute(
                path: ':patronId',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (context, state) => CustomerDetailScreen(
                  patronId: state.pathParameters['patronId']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/settings/users',
            builder: (context, state) => const UsersScreen(),
          ),
          GoRoute(
            path: '/settings/centers',
            builder: (context, state) => const CentersScreen(),
            routes: [
              GoRoute(
                path: ':centerId/service-prices',
                builder: (context, state) => CenterServicePricesScreen(
                  centerId: state.pathParameters['centerId']!,
                  centerName: state.uri.queryParameters['name'] ?? 'Outlet',
                ),
              ),
            ],
          ),
          GoRoute(
            path: '/settings/analytics',
            builder: (context, state) => const AnalyticsSettingsScreen(),
          ),
        ],
      ),
    ],
  );

  String? _guardRoleRoute(User? user, String location) {
    if (user == null) {
      return '/login';
    }

    if (location == '/connect-device' && !user.role.canManageUsers) {
      return '/jobs';
    }

    if (location.startsWith('/settings') && !user.role.canManageUsers) {
      return '/jobs';
    }

    if (location == '/bays' && !user.role.canViewBays) {
      return '/jobs';
    }

    if (location == '/analytics' &&
        !user.role.canViewAnalytics(
          ref.read(sessionControllerProvider).bootstrap?.analyticsSettings,
        )) {
      return '/jobs';
    }

    if (location.startsWith('/customers') && !user.role.canViewCustomers) {
      return '/jobs';
    }

    return null;
  }
}

class _SessionListenable extends ChangeNotifier {
  _SessionListenable(this.ref) {
    ref.listen(sessionControllerProvider, (_, _) => notifyListeners());
  }

  final Ref ref;
}
