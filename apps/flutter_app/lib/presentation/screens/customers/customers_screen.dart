import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../core/utils/indian_phone_input.dart';
import '../../../core/utils/operational_field_input.dart';
import '../../../core/utils/plate_utils.dart';
import '../../../data/adapters/rest/dio_client.dart';
import '../../../domain/entities/patron.dart';
import '../../widgets/loyalty_tier_badge.dart';
import '../../widgets/phone_conflict_dialog.dart';

final patronListProvider = FutureProvider.autoDispose
    .family<List<PatronSummary>, String?>((ref, query) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listPatrons(query: query);
});

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

enum _SearchInputMode { general, phone, plate }

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final _searchController = TextEditingController();
  String? _searchQuery;
  _SearchInputMode _inputMode = _SearchInputMode.general;
  bool _phoneLookupLoading = false;
  bool _plateLookupLoading = false;
  String? _lookupHint;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshList() async {
    ref.invalidate(patronListProvider(_searchQuery));
    await ref.read(patronListProvider(_searchQuery).future);
  }

  void _runSearch() {
    var value = _searchController.text.trim();
    if (value.isEmpty) {
      setState(() {
        _searchQuery = null;
        _lookupHint = null;
      });
      ref.invalidate(patronListProvider(_searchQuery));
      return;
    }

    if (_inputMode == _SearchInputMode.phone ||
        (looksLikePhoneQuery(value) && !looksLikePlateQuery(value))) {
      _enterPhoneMode();
      value = normalizePhoneDigits(value);
    } else if (_inputMode == _SearchInputMode.plate || looksLikePlateQuery(value)) {
      _enterPlateMode();
      value = normalizePlate(value);
    }

    setState(() {
      _searchQuery = value;
      _lookupHint = null;
    });
    ref.invalidate(patronListProvider(_searchQuery));
  }

  Future<void> _submitSearch() async {
    if (_phoneLookupLoading || _plateLookupLoading) {
      return;
    }
    switch (_inputMode) {
      case _SearchInputMode.phone:
        await _lookupPhone();
      case _SearchInputMode.plate:
        await _lookupPlate();
      case _SearchInputMode.general:
        _runSearch();
    }
  }

  void _setInputMode(_SearchInputMode mode) {
    setState(() {
      _inputMode = mode;
      _lookupHint = null;
    });
    if (mode == _SearchInputMode.phone) {
      syncPhoneDigitsController(_searchController, _searchController.text);
    } else if (mode == _SearchInputMode.plate) {
      final formatted = formatPlateInput(_searchController.text);
      if (formatted != _searchController.text) {
        _searchController.text = formatted;
      }
    }
  }

  void _onSearchChanged(String value) {
    if (_lookupHint != null) {
      setState(() => _lookupHint = null);
    }
    if (value.isEmpty) {
      return;
    }

    if (_inputMode == _SearchInputMode.general) {
      if (looksLikePlateQuery(value)) {
        _enterPlateMode();
      } else if (looksLikePhoneQuery(value)) {
        _enterPhoneMode();
      }
    }

    if (_inputMode == _SearchInputMode.plate) {
      final formatted = formatPlateInput(value);
      if (formatted != value) {
        _searchController.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
      }
    } else if (_inputMode == _SearchInputMode.phone) {
      syncPhoneDigitsController(_searchController, value);
    }
  }

  void _enterPlateMode() {
    setState(() => _inputMode = _SearchInputMode.plate);
    final formatted = formatPlateInput(_searchController.text);
    if (formatted != _searchController.text) {
      _searchController.text = formatted;
    }
  }

  void _enterPhoneMode() {
    setState(() => _inputMode = _SearchInputMode.phone);
    syncPhoneDigitsController(_searchController, _searchController.text);
  }

  void _openPatron(String patronId) {
    context.push('/customers/${Uri.encodeComponent(patronId)}');
  }

  Future<void> _lookupPhone() async {
    final phone = normalizePhoneDigits(_searchController.text.trim());
    if (!isCompletePhone(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid 10-digit Indian mobile number.'),
        ),
      );
      return;
    }

    setState(() {
      _phoneLookupLoading = true;
      _lookupHint = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final result = await dataStore.resolvePhone(phone);

      if (!mounted) {
        return;
      }

      if (result.conflict) {
        await showPhoneConflictDialog(
          context,
          message: result.message ??
              'This number belongs to another customer account.',
          displayName: result.displayName,
          maskedPrimaryPhone: result.maskedPrimaryPhone,
        );
        final patronId = result.existingPatronId ?? result.patron?.patronId;
        if (patronId != null) {
          _openPatron(patronId);
        } else {
          setState(() {
            _lookupHint = 'Phone is registered as a secondary number.';
          });
        }
        return;
      }

      if (result.patron != null) {
        _openPatron(result.patron!.patronId);
        return;
      }

      setState(() {
        _lookupHint = 'No customer with this phone number.';
      });
    } catch (error) {
      if (mounted) {
        final message =
            error is ApiException ? error.message : 'Could not look up phone.';
        setState(() => _lookupHint = message);
      }
    } finally {
      if (mounted) {
        setState(() => _phoneLookupLoading = false);
      }
    }
  }

  Future<void> _lookupPlate() async {
    final plate = _searchController.text.trim();
    if (!isCompletePlate(plate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a complete plate number to look up.')),
      );
      return;
    }

    setState(() {
      _plateLookupLoading = true;
      _lookupHint = null;
    });

    try {
      final dataStore = ref.read(dataStoreAdapterProvider);
      final result = await dataStore.lookupPatronByPlate(normalizePlate(plate));

      if (!mounted) {
        return;
      }

      if (result.patron != null) {
        _openPatron(result.patron!.patronId);
        return;
      }

      if (result.status == 'vehicle_only') {
        setState(() {
          _lookupHint = result.message ??
              'Vehicle on file but not linked to a customer account.';
        });
        return;
      }

      setState(() {
        _lookupHint = 'No previous record for this plate.';
      });
    } catch (error) {
      if (mounted) {
        final message =
            error is ApiException ? error.message : 'Could not look up plate.';
        setState(() => _lookupHint = message);
      }
    } finally {
      if (mounted) {
        setState(() => _plateLookupLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final patronsAsync = ref.watch(patronListProvider(_searchQuery));

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<_SearchInputMode>(
                  segments: const [
                    ButtonSegment(
                      value: _SearchInputMode.general,
                      label: Text('Name'),
                      icon: Icon(Icons.person_search_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: _SearchInputMode.phone,
                      label: Text('Phone'),
                      icon: Icon(Icons.phone_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: _SearchInputMode.plate,
                      label: Text('Plate'),
                      icon: Icon(Icons.directions_car_outlined, size: 18),
                    ),
                  ],
                  selected: {_inputMode},
                  onSelectionChanged: (selected) => _setInputMode(selected.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  autofillHints: operationalAutofillHints,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: _inputMode == _SearchInputMode.phone
                      ? indianPhoneDecoration(
                          context: context,
                          labelText: 'Phone number',
                          suffixIcon: _phoneLookupLoading || _plateLookupLoading
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                                )
                              : null,
                        )
                      : InputDecoration(
                          labelText: switch (_inputMode) {
                            _SearchInputMode.plate => 'License plate',
                            _ => 'Customer name',
                          },
                          hintText: switch (_inputMode) {
                            _SearchInputMode.plate => 'KA-01-AB-1234',
                            _ => 'Search by name',
                          },
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _phoneLookupLoading || _plateLookupLoading
                              ? const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                                )
                              : null,
                        ),
                  textCapitalization: _inputMode == _SearchInputMode.plate
                      ? TextCapitalization.characters
                      : TextCapitalization.none,
                  keyboardType: _inputMode == _SearchInputMode.phone
                      ? TextInputType.phone
                      : TextInputType.text,
                  inputFormatters: _inputMode == _SearchInputMode.phone
                      ? indianPhoneInputFormatters
                      : null,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _submitSearch(),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _phoneLookupLoading || _plateLookupLoading
                      ? null
                      : _submitSearch,
                  icon: Icon(
                    switch (_inputMode) {
                      _SearchInputMode.phone => Icons.phone_outlined,
                      _SearchInputMode.plate => Icons.directions_car_outlined,
                      _ => Icons.search,
                    },
                  ),
                  label: Text(
                    switch (_inputMode) {
                      _SearchInputMode.phone => 'Look up phone',
                      _SearchInputMode.plate => 'Look up plate',
                      _ => 'Search customers',
                    },
                  ),
                ),
                if (_lookupHint != null) ...[
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).colorScheme.outline),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _lookupHint!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: patronsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _CustomersScrollableState(
                onRefresh: _refreshList,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(error.toString(), textAlign: TextAlign.center),
                  ),
                ),
              ),
              data: (patrons) {
                if (patrons.isEmpty) {
                  return _CustomersScrollableState(
                    onRefresh: _refreshList,
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'No customers found.\nPull down to refresh or use Phone / Plate lookup.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: _refreshList,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: patrons.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final patron = patrons[index];
                      return ListTile(
                        title: Text(patron.displayName ?? 'Customer'),
                        subtitle: Text(
                          user?.role.canViewPatronFinancials == true
                              ? '${formatPhoneDisplay(patron.primaryPhone).isEmpty ? '—' : formatPhoneDisplay(patron.primaryPhone)} • ${patron.vehicleCount ?? 0} vehicles'
                              : '${patron.maskedPrimaryPhone ?? '****'} • ${patron.vehicleCount ?? 0} vehicles',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (user?.role.canViewPatronFinancials == true &&
                                patron.spendInrLast365d != null)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  '₹${patron.spendInrLast365d!.toStringAsFixed(0)}',
                                  style: Theme.of(context).textTheme.labelMedium,
                                ),
                              ),
                            LoyaltyTierBadge(tier: patron.tier),
                          ],
                        ),
                        onTap: () => _openPatron(patron.patronId),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomersScrollableState extends StatelessWidget {
  const _CustomersScrollableState({
    required this.onRefresh,
    required this.child,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.5,
            child: child,
          ),
        ],
      ),
    );
  }
}
