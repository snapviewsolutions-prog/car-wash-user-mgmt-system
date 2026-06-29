import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/api_url_presets.dart';
import '../../core/config/install_mode.dart';
import '../../core/di/session_controller.dart';
import '../widgets/glass_panel.dart';

class InstallScreen extends ConsumerStatefulWidget {
  const InstallScreen({super.key});

  @override
  ConsumerState<InstallScreen> createState() => _InstallScreenState();
}

class _InstallScreenState extends ConsumerState<InstallScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _discoveryUrlController = TextEditingController();
  final _enterpriseController = TextEditingController(text: 'demo-enterprise');
  final _installCodeController = TextEditingController(text: 'DEMO-INSTALL');
  final _resolveEnterpriseController = TextEditingController();

  String _selectedPresetId = apiUrlPresets.first.id;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _discoveryUrlController.text = apiUrlPresets.first.url;
  }

  @override
  void dispose() {
    _tabs.dispose();
    _discoveryUrlController.dispose();
    _enterpriseController.dispose();
    _installCodeController.dispose();
    _resolveEnterpriseController.dispose();
    super.dispose();
  }

  void _applyPreset(ApiUrlPreset preset) {
    setState(() {
      _selectedPresetId = preset.id;
      _discoveryUrlController.text = preset.url;
    });
  }

  Future<void> _saveDiscoveryUrl() async {
    setState(() => _loading = true);
    try {
      await ref
          .read(sessionControllerProvider.notifier)
          .configureDiscoveryUrl(_discoveryUrlController.text);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _activate() async {
    setState(() => _loading = true);
    try {
      if (InstallMode.showDeveloperPresets) {
        await ref
            .read(sessionControllerProvider.notifier)
            .configureDiscoveryUrl(_discoveryUrlController.text);
      }
      await ref.read(sessionControllerProvider.notifier).completeActivation(
            enterpriseId: _enterpriseController.text,
            installCode: _installCodeController.text,
          );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _resolveEnterprise() async {
    setState(() => _loading = true);
    try {
      if (InstallMode.showDeveloperPresets) {
        await ref
            .read(sessionControllerProvider.notifier)
            .configureDiscoveryUrl(_discoveryUrlController.text);
      }
      await ref.read(sessionControllerProvider.notifier).resolveActivatedEnterprise(
            _resolveEnterpriseController.text,
          );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final error = session.errorMessage;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activate'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'First setup'),
            Tab(text: 'Connect device'),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabs,
          children: [
            _FirstSetupTab(
              showDeveloperPresets: InstallMode.showDeveloperPresets,
              discoveryUrlController: _discoveryUrlController,
              enterpriseController: _enterpriseController,
              installCodeController: _installCodeController,
              selectedPresetId: _selectedPresetId,
              loading: _loading,
              error: error,
              onApplyPreset: _applyPreset,
              onSaveDiscoveryUrl: _saveDiscoveryUrl,
              onActivate: _activate,
            ),
            _ConnectDeviceTab(
              showDeveloperPresets: InstallMode.showDeveloperPresets,
              discoveryUrlController: _discoveryUrlController,
              resolveEnterpriseController: _resolveEnterpriseController,
              selectedPresetId: _selectedPresetId,
              loading: _loading,
              error: error,
              onApplyPreset: _applyPreset,
              onSaveDiscoveryUrl: _saveDiscoveryUrl,
              onResolveEnterprise: _resolveEnterprise,
              onScanQr: () => context.push('/install/scan'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FirstSetupTab extends StatelessWidget {
  const _FirstSetupTab({
    required this.showDeveloperPresets,
    required this.discoveryUrlController,
    required this.enterpriseController,
    required this.installCodeController,
    required this.selectedPresetId,
    required this.loading,
    required this.error,
    required this.onApplyPreset,
    required this.onSaveDiscoveryUrl,
    required this.onActivate,
  });

  final bool showDeveloperPresets;
  final TextEditingController discoveryUrlController;
  final TextEditingController enterpriseController;
  final TextEditingController installCodeController;
  final String selectedPresetId;
  final bool loading;
  final String? error;
  final void Function(ApiUrlPreset preset) onApplyPreset;
  final VoidCallback onSaveDiscoveryUrl;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'FIRST-TIME ACTIVATION',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Enter the enterprise ID and one-time install code provided by SnapView.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (showDeveloperPresets) ...[
                  const SizedBox(height: 20),
                  _DeveloperDiscoverySection(
                    discoveryUrlController: discoveryUrlController,
                    selectedPresetId: selectedPresetId,
                    loading: loading,
                    onApplyPreset: onApplyPreset,
                    onSaveDiscoveryUrl: onSaveDiscoveryUrl,
                  ),
                ],
                const SizedBox(height: 20),
                TextField(
                  key: const Key('activation_enterprise_field'),
                  controller: enterpriseController,
                  decoration: const InputDecoration(
                    labelText: 'Enterprise ID',
                  ),
                  enabled: !loading,
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('activation_install_code_field'),
                  controller: installCodeController,
                  decoration: const InputDecoration(
                    labelText: 'Install code',
                  ),
                  enabled: !loading,
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('install_continue'),
                  onPressed: loading ? null : onActivate,
                  child: loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Activate & continue'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectDeviceTab extends StatelessWidget {
  const _ConnectDeviceTab({
    required this.showDeveloperPresets,
    required this.discoveryUrlController,
    required this.resolveEnterpriseController,
    required this.selectedPresetId,
    required this.loading,
    required this.error,
    required this.onApplyPreset,
    required this.onSaveDiscoveryUrl,
    required this.onResolveEnterprise,
    required this.onScanQr,
  });

  final bool showDeveloperPresets;
  final TextEditingController discoveryUrlController;
  final TextEditingController resolveEnterpriseController;
  final String selectedPresetId;
  final bool loading;
  final String? error;
  final void Function(ApiUrlPreset preset) onApplyPreset;
  final VoidCallback onSaveDiscoveryUrl;
  final VoidCallback onResolveEnterprise;
  final VoidCallback onScanQr;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'CONNECT THIS DEVICE',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.1,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Scan the QR code from the owner\'s Settings screen, or enter '
                  'your enterprise ID if already activated.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (showDeveloperPresets) ...[
                  const SizedBox(height: 20),
                  _DeveloperDiscoverySection(
                    discoveryUrlController: discoveryUrlController,
                    selectedPresetId: selectedPresetId,
                    loading: loading,
                    onApplyPreset: onApplyPreset,
                    onSaveDiscoveryUrl: onSaveDiscoveryUrl,
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('scan_device_qr'),
                  onPressed: loading ? null : onScanQr,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan owner QR code'),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: resolveEnterpriseController,
                  decoration: const InputDecoration(
                    labelText: 'Enterprise ID (already activated)',
                  ),
                  enabled: !loading,
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: loading ? null : onResolveEnterprise,
                  child: const Text('Connect with enterprise ID'),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeveloperDiscoverySection extends StatelessWidget {
  const _DeveloperDiscoverySection({
    required this.discoveryUrlController,
    required this.selectedPresetId,
    required this.loading,
    required this.onApplyPreset,
    required this.onSaveDiscoveryUrl,
  });

  final TextEditingController discoveryUrlController;
  final String selectedPresetId;
  final bool loading;
  final void Function(ApiUrlPreset preset) onApplyPreset;
  final VoidCallback onSaveDiscoveryUrl;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Developer discovery URL',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        ...apiUrlPresets.map(
          (preset) => RadioListTile<String>(
            key: Key('install_preset_${preset.id}'),
            title: Text(preset.label),
            subtitle: Text(preset.hint),
            value: preset.id,
            groupValue: selectedPresetId,
            onChanged: loading
                ? null
                : (value) {
                    if (value != null) {
                      onApplyPreset(preset);
                    }
                  },
          ),
        ),
        TextField(
          key: const Key('install_api_url_field'),
          controller: discoveryUrlController,
          decoration: const InputDecoration(
            labelText: 'Discovery base URL',
            hintText: 'http://10.0.2.2:8080',
          ),
          keyboardType: TextInputType.url,
          autocorrect: false,
          enabled: !loading,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: loading ? null : onSaveDiscoveryUrl,
            child: const Text('Test discovery connection'),
          ),
        ),
      ],
    );
  }
}
