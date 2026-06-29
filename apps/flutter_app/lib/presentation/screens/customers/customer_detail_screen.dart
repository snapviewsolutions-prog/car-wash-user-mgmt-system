import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/providers.dart';
import '../../../core/utils/indian_phone_input.dart';
import '../../../core/utils/operational_field_input.dart';
import '../../../domain/entities/patron.dart';
import '../../../domain/entities/vehicle.dart';
import '../../widgets/loyalty_tier_badge.dart';
import '../../widgets/vehicle_history_photos_sheet.dart';

final patronDetailProvider = FutureProvider.autoDispose
    .family<({PatronDetail patron, List<Vehicle> vehicles}), String>(
        (ref, patronId) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  final patron = await dataStore.getPatron(patronId);
  final vehicles = await dataStore.listPatronVehicles(patronId);
  return (patron: patron, vehicles: vehicles);
});

class CustomerDetailScreen extends ConsumerStatefulWidget {
  const CustomerDetailScreen({required this.patronId, super.key});

  final String patronId;

  @override
  ConsumerState<CustomerDetailScreen> createState() =>
      _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends ConsumerState<CustomerDetailScreen> {
  final _secondaryPhoneController = TextEditingController();
  final _primaryPhoneController = TextEditingController();
  final _mergeSourceController = TextEditingController();

  @override
  void dispose() {
    _secondaryPhoneController.dispose();
    _primaryPhoneController.dispose();
    _mergeSourceController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(patronDetailProvider(widget.patronId));
    await ref.read(patronDetailProvider(widget.patronId).future);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final detailAsync = ref.watch(patronDetailProvider(widget.patronId));

    return Scaffold(
      appBar: AppBar(title: const Text('Customer')),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text(error.toString())),
        data: (data) {
          final patron = data.patron;
          final vehicles = data.vehicles;
          final isOwner = user?.role.canViewPatronFinancials == true;
          final primaryPhoneLabel = formatPhoneDisplay(patron.primaryPhone);

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      patron.displayName ?? 'Customer',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  LoyaltyTierBadge(tier: patron.tier),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                isOwner
                    ? 'Phone: ${primaryPhoneLabel.isEmpty ? '—' : primaryPhoneLabel}'
                    : 'Phone: ${patron.maskedPrimaryPhone ?? '****'}',
              ),
              if (patron.fastTrackActive) ...[
                const SizedBox(height: 8),
                Text(
                  'Detailing fast-track active'
                  '${patron.fastTrackExpiresAt != null ? ' until ${patron.fastTrackExpiresAt}' : ''}',
                  style: TextStyle(color: Theme.of(context).colorScheme.primary),
                ),
              ],
              if (isOwner) ...[
                const SizedBox(height: 16),
                _FinancialCard(patron: patron),
                const SizedBox(height: 16),
                _SecondaryPhonesSection(
                  patronId: widget.patronId,
                  phones: patron.secondaryPhones,
                  controller: _secondaryPhoneController,
                  canRemove: isOwner,
                  onChanged: _refresh,
                ),
                const SizedBox(height: 16),
                _OwnerActionsSection(
                  patronId: widget.patronId,
                  primaryPhoneController: _primaryPhoneController,
                  mergeSourceController: _mergeSourceController,
                  onChanged: _refresh,
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'Vehicles (${vehicles.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (vehicles.isEmpty)
                const Text('No vehicles linked yet.')
              else
                ...vehicles.map(
                  (vehicle) => Card(
                    child: ListTile(
                      title: Text(vehicle.registrationNumber),
                      subtitle: Text(
                        [
                          vehicle.make,
                          vehicle.model,
                          vehicle.color,
                        ].whereType<String>().where((v) => v.isNotEmpty).join(' • '),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (user?.role.canLoadVehiclePhotos == true)
                            IconButton(
                              tooltip: 'Load previous photos',
                              icon: const Icon(Icons.photo_library_outlined),
                              onPressed: () => confirmAndShowVehicleHistoryPhotos(
                                context,
                                ref,
                                vehicleId: vehicle.vehicleId,
                                plateLabel: vehicle.registrationNumber,
                              ),
                            ),
                          if (vehicle.loyaltyTier != null)
                            LoyaltyTierBadge(
                              tier: vehicle.loyaltyTier!,
                              compact: true,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FinancialCard extends StatelessWidget {
  const _FinancialCard({required this.patron});

  final PatronDetail patron;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Loyalty breakdown', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Text('Visits (365d): ${patron.visitsLast365d ?? 0}'),
            Text('Spend (365d): ₹${patron.spendInrLast365d ?? 0}'),
            Text('Frequency score: ${patron.frequencyScore ?? '—'}'),
            Text('Monetary score: ${patron.monetaryScore ?? '—'}'),
            Text('Weighted score: ${patron.weightedScore ?? '—'}'),
          ],
        ),
      ),
    );
  }
}

class _SecondaryPhonesSection extends ConsumerWidget {
  const _SecondaryPhonesSection({
    required this.patronId,
    required this.phones,
    required this.controller,
    required this.canRemove,
    required this.onChanged,
  });

  final String patronId;
  final List<String> phones;
  final TextEditingController controller;
  final bool canRemove;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Secondary phones', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (phones.isEmpty) const Text('No secondary numbers.'),
            for (final phone in phones)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(formatPhoneDisplay(phone)),
                trailing: canRemove
                    ? IconButton(
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final dataStore = ref.read(dataStoreAdapterProvider);
                          await dataStore.removeSecondaryPhone(patronId, phone);
                          await onChanged();
                        },
                      )
                    : null,
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    autofillHints: operationalAutofillHints,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: indianPhoneDecoration(
                      context: context,
                      labelText: 'Add secondary phone',
                    ),
                    keyboardType: TextInputType.phone,
                    inputFormatters: indianPhoneInputFormatters,
                    onChanged: (value) => syncPhoneDigitsController(controller, value),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () async {
                    final phone = phoneDigitsForApi(controller.text);
                    if (phone == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Enter a valid 10-digit Indian mobile number.',
                          ),
                        ),
                      );
                      return;
                    }
                    final dataStore = ref.read(dataStoreAdapterProvider);
                    await dataStore.addSecondaryPhone(patronId, phone);
                    controller.clear();
                    await onChanged();
                  },
                  child: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnerActionsSection extends ConsumerWidget {
  const _OwnerActionsSection({
    required this.patronId,
    required this.primaryPhoneController,
    required this.mergeSourceController,
    required this.onChanged,
  });

  final String patronId;
  final TextEditingController primaryPhoneController;
  final TextEditingController mergeSourceController;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Owner actions', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextField(
              controller: primaryPhoneController,
              autofillHints: operationalAutofillHints,
              autocorrect: false,
              enableSuggestions: false,
              decoration: indianPhoneDecoration(
                context: context,
                labelText: 'Change primary phone',
              ),
              keyboardType: TextInputType.phone,
              inputFormatters: indianPhoneInputFormatters,
              onChanged: (value) =>
                  syncPhoneDigitsController(primaryPhoneController, value),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () async {
                final phone = phoneDigitsForApi(primaryPhoneController.text);
                if (phone == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Enter a valid 10-digit Indian mobile number.',
                      ),
                    ),
                  );
                  return;
                }
                final dataStore = ref.read(dataStoreAdapterProvider);
                await dataStore.changePrimaryPhone(patronId, phone);
                primaryPhoneController.clear();
                await onChanged();
              },
              child: const Text('Update primary phone'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: mergeSourceController,
              autofillHints: operationalAutofillHints,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Merge source patron ID into this account',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () async {
                final sourceId = mergeSourceController.text.trim();
                if (sourceId.isEmpty) {
                  return;
                }
                final dataStore = ref.read(dataStoreAdapterProvider);
                await dataStore.mergePatrons(
                  sourcePatronId: sourceId,
                  targetPatronId: patronId,
                );
                mergeSourceController.clear();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Accounts merged')),
                  );
                }
                await onChanged();
              },
              child: const Text('Merge accounts'),
            ),
          ],
        ),
      ),
    );
  }
}
