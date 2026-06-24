import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';

final usersProvider = FutureProvider.autoDispose((ref) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listUsers();
});

class UsersScreen extends ConsumerWidget {
  const UsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(usersProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Text('Users', style: Theme.of(context).textTheme.titleLarge),
              ),
              TextButton(
                onPressed: () => context.go('/settings/centers'),
                child: const Text('Centers'),
              ),
            ],
          ),
        ),
        Expanded(
          child: usersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Failed to load users: $error')),
            data: (users) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(usersProvider),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: users.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) {
                  final user = users[index];
                  return ListTile(
                    title: Text(user.displayName),
                    subtitle: Text(user.email),
                    trailing: Chip(label: Text(user.role.value)),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}
