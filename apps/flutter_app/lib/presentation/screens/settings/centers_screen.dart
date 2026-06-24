import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/bootstrap.dart' as entities;

final centersProvider = FutureProvider.autoDispose<List<entities.WashCenter>>((ref) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listCenters();
});

class CentersScreen extends ConsumerWidget {
  const CentersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final centersAsync = ref.watch(centersProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Text('Centers & Bays',
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              TextButton(
                onPressed: () => context.go('/settings/users'),
                child: const Text('Users'),
              ),
            ],
          ),
        ),
        Expanded(
          child: centersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Failed to load centers: $error')),
            data: (centers) => RefreshIndicator(
              onRefresh: () async => ref.invalidate(centersProvider),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: centers.length,
                itemBuilder: (context, index) {
                  final center = centers[index];
                  return Card(
                    child: ExpansionTile(
                      title: Text(center.name),
                      subtitle: Text('${center.bays.length} bays'),
                      children: [
                        for (final bay in center.bays)
                          ListTile(
                            dense: true,
                            title: Text(bay.label),
                            trailing: Text(bay.isActive ? 'Active' : 'Inactive'),
                          ),
                      ],
                    ),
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
