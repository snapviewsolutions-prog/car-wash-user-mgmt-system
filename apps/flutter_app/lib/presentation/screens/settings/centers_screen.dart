import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../core/di/session_controller.dart';
import '../../../domain/entities/bootstrap.dart' as entities;

final centersProvider = FutureProvider.autoDispose<List<entities.WashCenter>>((ref) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listCenters();
});

class CentersScreen extends ConsumerWidget {
  const CentersScreen({super.key});

  Future<void> _addCenter(BuildContext context, WidgetRef ref) async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add outlet'),
        content: TextField(
          controller: nameController,
          decoration: const InputDecoration(labelText: 'Outlet name'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, nameController.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) {
      return;
    }

    try {
      await ref.read(dataStoreAdapterProvider).createCenter(name: name);
      ref.invalidate(centersProvider);
      await ref.read(sessionControllerProvider.notifier).refreshBootstrap();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add outlet: $error')),
        );
      }
    }
  }

  Future<void> _addBay(
    BuildContext context,
    WidgetRef ref,
    entities.WashCenter center,
  ) async {
    final labelController = TextEditingController();
    final label = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Add bay — ${center.name}'),
        content: TextField(
          controller: labelController,
          decoration: const InputDecoration(labelText: 'Bay label'),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, labelController.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (label == null || label.isEmpty) {
      return;
    }

    try {
      await ref.read(dataStoreAdapterProvider).createBay(
            centerId: center.centerId,
            label: label,
          );
      ref.invalidate(centersProvider);
      await ref.read(sessionControllerProvider.notifier).refreshBootstrap();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add bay: $error')),
        );
      }
    }
  }

  Future<void> _removeCenter(
    BuildContext context,
    WidgetRef ref,
    entities.WashCenter center,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove outlet'),
        content: Text(
          'Delete "${center.name}" and all its bays? '
          'This cannot be undone. Outlets with assigned users or jobs cannot be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    try {
      await ref.read(dataStoreAdapterProvider).deleteCenter(center.centerId);
      ref.invalidate(centersProvider);
      await ref.read(sessionControllerProvider.notifier).refreshBootstrap();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove outlet: $error')),
        );
      }
    }
  }

  Future<void> _removeBay(
    BuildContext context,
    WidgetRef ref,
    entities.WashCenter center,
    entities.Bay bay,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove bay'),
        content: Text(
          'Delete "${bay.label}" from ${center.name}? '
          'Bays referenced by jobs cannot be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    try {
      await ref.read(dataStoreAdapterProvider).deleteBay(
            centerId: center.centerId,
            bayId: bay.bayId,
          );
      ref.invalidate(centersProvider);
      await ref.read(sessionControllerProvider.notifier).refreshBootstrap();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove bay: $error')),
        );
      }
    }
  }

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
                onPressed: () => context.push('/connect-device'),
                child: const Text('Connect device'),
              ),
              TextButton(
                onPressed: () => context.go('/settings/users'),
                child: const Text('Users'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => _addCenter(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add outlet'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: centersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Failed to load centers: $error')),
            data: (centers) => RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(centersProvider);
                await ref.read(sessionControllerProvider.notifier).refreshBootstrap();
              },
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: centers.length,
                itemBuilder: (context, index) {
                  final center = centers[index];
                  return Card(
                    child: ExpansionTile(
                      title: Row(
                        children: [
                          Expanded(child: Text(center.name)),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: 'Remove outlet',
                            onPressed: () => _removeCenter(context, ref, center),
                          ),
                        ],
                      ),
                      subtitle: Text('${center.bays.length} bays'),
                      children: [
                        for (final bay in center.bays)
                          ListTile(
                            dense: true,
                            title: Text(bay.label),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(bay.isActive ? 'Active' : 'Inactive'),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: 'Remove bay',
                                  onPressed: () => _removeBay(context, ref, center, bay),
                                ),
                              ],
                            ),
                          ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => context.push(
                              '/settings/centers/${center.centerId}/service-prices'
                              '?name=${Uri.encodeComponent(center.name)}',
                            ),
                            icon: const Icon(Icons.payments_outlined),
                            label: const Text('Service prices'),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => _addBay(context, ref, center),
                            icon: const Icon(Icons.add),
                            label: const Text('Add bay'),
                          ),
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
