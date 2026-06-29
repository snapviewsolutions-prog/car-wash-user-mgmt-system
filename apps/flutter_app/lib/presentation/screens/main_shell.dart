import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/providers.dart';
import '../../core/di/session_controller.dart';
import '../widgets/subscription_banner.dart';
import '../../domain/entities/user.dart';
import '../../domain/entities/analytics.dart';

class MainShell extends ConsumerWidget {
  const MainShell({required this.child, super.key});

  final Widget child;

  List<_NavItem> _itemsForRole(UserRole role, AnalyticsSettings? settings) {
    return [
      const _NavItem('/jobs', 'Jobs', Icons.work_outline, Icons.work),
      if (role.canViewBays)
        const _NavItem('/bays', 'Bays', Icons.garage_outlined, Icons.garage),
      if (role.canViewAnalytics(settings))
        const _NavItem(
          '/analytics',
          'Analytics',
          Icons.insights_outlined,
          Icons.insights,
        ),
      if (role.canViewCustomers)
        const _NavItem(
          '/customers',
          'Customers',
          Icons.people_outline,
          Icons.people,
        ),
      if (role.canManageUsers)
        const _NavItem(
          '/settings/users',
          'Settings',
          Icons.settings_outlined,
          Icons.settings,
        ),
    ];
  }

  int _selectedIndex(List<_NavItem> items, String location) {
    for (var i = 0; i < items.length; i++) {
      if (location.startsWith(items[i].path)) {
        return i;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final location = GoRouterState.of(context).matchedLocation;
    final role = user?.role;
    final analyticsSettings =
        ref.watch(sessionControllerProvider).bootstrap?.analyticsSettings;
    final items = role == null ? const <_NavItem>[] : _itemsForRole(role, analyticsSettings);

    final subscription = ref.watch(sessionControllerProvider).subscription;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Car Wash'),
        actions: [
          if (user != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Center(child: Text(user.role.value)),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => ref.read(sessionControllerProvider.notifier).logout(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Column(
        children: [
          if (subscription != null) SubscriptionBanner(subscription: subscription),
          Expanded(child: child),
        ],
      ),
      bottomNavigationBar: items.length < 2
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex(items, location),
              onDestinationSelected: (index) => context.go(items[index].path),
              destinations: [
                for (final item in items)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.selectedIcon),
                    label: item.label,
                  ),
              ],
            ),
      floatingActionButton: location == '/jobs'
          ? FloatingActionButton.extended(
              key: const Key('jobs_create_fab'),
              onPressed: () => context.push('/jobs/create'),
              icon: const Icon(Icons.add),
              label: const Text('New Job'),
            )
          : null,
    );
  }
}

class _NavItem {
  const _NavItem(this.path, this.label, this.icon, this.selectedIcon);

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
