import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/session_controller.dart';

class BootstrapResultScreen extends ConsumerWidget {
  const BootstrapResultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(sessionControllerProvider).bootstrap;

    if (bootstrap == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: Text(bootstrap.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Enterprise: ${bootstrap.enterpriseId}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          for (final center in bootstrap.centers) ...[
            Text(center.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final bay in center.bays)
              ListTile(
                leading: const Icon(Icons.local_car_wash),
                title: Text(bay.label),
                subtitle: Text(bay.isActive ? 'Active' : 'Inactive'),
              ),
            const Divider(height: 32),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: () => context.go('/login'),
            child: const Text('Continue to Login'),
          ),
        ),
      ),
    );
  }
}
