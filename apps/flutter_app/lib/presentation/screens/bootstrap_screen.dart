import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/di/session_controller.dart';
import '../../core/config/install_mode.dart';
import '../../core/theme/theme_state.dart';
import '../../core/utils/storage_enforcer.dart';
import '../widgets/glass_panel.dart';

class BootstrapScreen extends ConsumerStatefulWidget {
  const BootstrapScreen({super.key});

  @override
  ConsumerState<BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends ConsumerState<BootstrapScreen> {
  final _enterpriseController = TextEditingController(text: 'demo-enterprise');
  final _emblemUrlController = TextEditingController();

  ThemePreset _selectedPreset = ThemePreset.goldenPremium;
  ImageStorageType _imageStorage = ImageStorageType.cloud;
  bool _loading = false;
  bool _checkingStorage = false;
  StorageCheckResult? _localStorageCheck;

  bool get _requiresLocalStorageCheck =>
      _imageStorage == ImageStorageType.local;

  bool get _canSubmit {
    if (_loading) {
      return false;
    }
    if (!_requiresLocalStorageCheck) {
      return true;
    }
    if (_checkingStorage) {
      return false;
    }
    return _localStorageCheck?.passed ?? false;
  }

  @override
  void initState() {
    super.initState();
    _loadSavedAppearance();
  }

  Future<void> _loadSavedAppearance() async {
    final themeState = await ref.read(themeStateProvider.future);
    if (!mounted) {
      return;
    }
    setState(() {
      _selectedPreset = themeState.preset;
      _imageStorage = themeState.imageStorage;
      _emblemUrlController.text = themeState.emblemUrl ?? '';
    });
    if (_imageStorage == ImageStorageType.local) {
      await _runLocalStorageCheck();
    }
  }

  Future<void> _onImageStorageChanged(ImageStorageType type) async {
    setState(() {
      _imageStorage = type;
      if (type == ImageStorageType.cloud) {
        _localStorageCheck = null;
        _checkingStorage = false;
      }
    });
    if (type == ImageStorageType.local) {
      await _runLocalStorageCheck();
    }
  }

  Future<void> _runLocalStorageCheck() async {
    setState(() => _checkingStorage = true);
    final result = await StorageEnforcer.checkFreeSpace();
    if (mounted) {
      setState(() {
        _localStorageCheck = result;
        _checkingStorage = false;
      });
    }
  }

  @override
  void dispose() {
    _enterpriseController.dispose();
    _emblemUrlController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_canSubmit) {
      return;
    }

    setState(() => _loading = true);

    String? reservationStatus;
    if (_imageStorage == ImageStorageType.local) {
      final check = await StorageEnforcer.checkFreeSpace();
      if (!check.passed) {
        if (mounted) {
          setState(() {
            _loading = false;
            _localStorageCheck = check;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                check.message ??
                    'At least ${StorageEnforcer.minFreeSpaceGb} GB free is required for local image storage.',
              ),
            ),
          );
        }
        return;
      }

      final reservation = await StorageEnforcer.reserveSpace();
      if (!reservation.success) {
        if (mounted) {
          setState(() => _loading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(reservation.message ?? 'Storage reservation failed.')),
          );
        }
        return;
      }
      reservationStatus = 'reserved';
    }

    final emblemUrl = _emblemUrlController.text.trim();
    await ref.read(themeStateProvider.notifier).saveAppearance(
          preset: _selectedPreset,
          emblemUrl: emblemUrl.isEmpty ? null : emblemUrl,
          imageStorage: _imageStorage,
          reservationStatus: reservationStatus,
        );

    await ref
        .read(sessionControllerProvider.notifier)
        .bootstrapEnterprise(_enterpriseController.text);

    if (!mounted) {
      return;
    }
    setState(() => _loading = false);
    final session = ref.read(sessionControllerProvider);
    if (session.errorMessage == null && session.bootstrap != null) {
      context.go('/bootstrap/result');
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = ref.watch(sessionControllerProvider).errorMessage;
    final palette = ref.watch(themeStateProvider).value?.palette ??
        ThemePalette.forPreset(_selectedPreset);

    return Scaffold(
      appBar: AppBar(title: const Text('Enterprise Setup')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: GlassPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'ENTERPRISE SETUP',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Configure branding, image storage, and connect your enterprise.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Theme',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    ...ThemePreset.values.map((preset) {
                      final preview = ThemePalette.forPreset(preset);
                      final selected = _selectedPreset == preset;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          onTap: () => setState(() => _selectedPreset = preset),
                          borderRadius: BorderRadius.circular(16),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: selected ? preview.primary : preview.border,
                                width: selected ? 2 : 1,
                              ),
                              gradient: LinearGradient(
                                colors: [
                                  preview.surfaceCard,
                                  preview.surfaceElevated,
                                ],
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: preview.background,
                                    border: Border.all(color: preview.primary, width: 2),
                                  ),
                                  child: Icon(
                                    Icons.local_car_wash_rounded,
                                    color: preview.primary,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        preset.label,
                                        style: TextStyle(
                                          color: preview.textPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        preset.subtitle,
                                        style: TextStyle(
                                          color: preview.textMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  Icon(Icons.check_circle, color: preview.primary),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Text(
                      'Brand emblem',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _emblemUrlController,
                      decoration: const InputDecoration(
                        labelText: 'Emblem image URL (optional)',
                        hintText: 'https://example.com/logo.png',
                      ),
                      keyboardType: TextInputType.url,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Image storage',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<ImageStorageType>(
                      segments: ImageStorageType.values
                          .where(
                            (type) =>
                                InstallMode.allowLocalImageStorage ||
                                type == ImageStorageType.cloud,
                          )
                          .map(
                            (type) => ButtonSegment(
                              value: type,
                              label: Text(type.label),
                              icon: Icon(
                                type == ImageStorageType.local
                                    ? Icons.sd_storage_rounded
                                    : Icons.cloud_upload_rounded,
                              ),
                            ),
                          )
                          .toList(),
                      selected: {_imageStorage},
                      onSelectionChanged: (selection) {
                        _onImageStorageChanged(selection.first);
                      },
                    ),
                    if (_requiresLocalStorageCheck) ...[
                      const SizedBox(height: 12),
                      _LocalStorageCheckPanel(
                        checking: _checkingStorage,
                        result: _localStorageCheck,
                        palette: palette,
                        onRetry: _runLocalStorageCheck,
                      ),
                    ],
                    const SizedBox(height: 20),
                    TextField(
                      controller: _enterpriseController,
                      decoration: const InputDecoration(
                        labelText: 'Enterprise ID',
                      ),
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _canSubmit ? _submit() : null,
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        error,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('bootstrap_continue'),
                      onPressed: _canSubmit ? _submit : null,
                      child: _loading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('CONTINUE'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LocalStorageCheckPanel extends StatelessWidget {
  const _LocalStorageCheckPanel({
    required this.checking,
    required this.result,
    required this.palette,
    required this.onRetry,
  });

  final bool checking;
  final StorageCheckResult? result;
  final ThemePalette palette;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (checking) {
      return Row(
        children: [
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Checking device storage for local images…',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      );
    }

    final check = result;
    if (check == null) {
      return const SizedBox.shrink();
    }

    if (!check.passed) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.danger),
          color: palette.danger.withValues(alpha: 0.08),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: palette.danger, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Insufficient storage for local images',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: palette.danger,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              check.message ??
                  'At least ${StorageEnforcer.minFreeSpaceGb} GB free is required.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onRetry,
                child: const Text('RETRY CHECK'),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.success.withValues(alpha: 0.5)),
        color: palette.success.withValues(alpha: 0.08),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.check_circle_outline, color: palette.success, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Storage ready for local images',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: palette.success,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${(check.freeMb! / 1024).toStringAsFixed(1)} GB free · '
            '${StorageEnforcer.minFreeSpaceGb} GB required · '
            '${StorageEnforcer.reserveSpaceGb} GB will be reserved on continue',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
