import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/providers.dart';
import '../../../core/di/session_controller.dart';
import '../../../domain/entities/analytics.dart';

class AnalyticsSettingsScreen extends ConsumerStatefulWidget {
  const AnalyticsSettingsScreen({super.key});

  @override
  ConsumerState<AnalyticsSettingsScreen> createState() =>
      _AnalyticsSettingsScreenState();
}

class _AnalyticsSettingsScreenState extends ConsumerState<AnalyticsSettingsScreen> {
  bool? _analyticsEnabled;
  bool? _financialEnabled;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(sessionControllerProvider).bootstrap?.analyticsSettings;
    _analyticsEnabled = settings?.supervisorAnalyticsEnabled ?? true;
    _financialEnabled = settings?.supervisorFinancialAccessEnabled ?? false;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final adapter = ref.read(analyticsAdapterProvider);
      final updated = await adapter.updateAnalyticsSettings(
        AnalyticsSettings(
          supervisorAnalyticsEnabled: _analyticsEnabled ?? true,
          supervisorFinancialAccessEnabled: _financialEnabled ?? false,
        ),
      );
      await ref.read(sessionControllerProvider.notifier).updateAnalyticsSettings(updated);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Analytics settings saved')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Analytics access')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Supervisor analytics access'),
            subtitle: const Text(
              'Allow supervisors to view operational analytics for their centre.',
            ),
            value: _analyticsEnabled ?? true,
            onChanged: _saving
                ? null
                : (value) => setState(() {
                  _analyticsEnabled = value;
                  if (!value) {
                    _financialEnabled = false;
                  }
                }),
          ),
          SwitchListTile(
            title: const Text('Supervisor financial analytics'),
            subtitle: const Text(
              'Allow supervisors to see revenue, daily summary collections, and outlet revenue tables.',
            ),
            value: _financialEnabled ?? false,
            onChanged: _saving || !(_analyticsEnabled ?? true)
                ? null
                : (value) => setState(() => _financialEnabled = value),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ),
        ],
      ),
    );
  }
}
