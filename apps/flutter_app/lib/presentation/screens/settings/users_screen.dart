import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/providers.dart';
import '../../../domain/entities/bootstrap.dart' as entities;
import '../../../domain/entities/user.dart';
import 'centers_screen.dart';

final usersProvider = FutureProvider.autoDispose((ref) async {
  final dataStore = ref.watch(dataStoreAdapterProvider);
  return dataStore.listUsers();
});

class UsersScreen extends ConsumerWidget {
  const UsersScreen({super.key});

  String _centerLabel(entities.WashCenter? center) {
    if (center == null) {
      return 'All outlets';
    }
    return center.name;
  }

  entities.WashCenter? _centerById(List<entities.WashCenter> centers, String? centerId) {
    if (centerId == null) {
      return null;
    }
    for (final center in centers) {
      if (center.centerId == centerId) {
        return center;
      }
    }
    return null;
  }

  Future<void> _addUser(BuildContext context, WidgetRef ref) async {
    final centers = await ref.read(centersProvider.future);
    if (!context.mounted) {
      return;
    }
    final saved = await showDialog<_UserFormResult>(
      context: context,
      builder: (context) => _UserFormDialog(
        title: 'Add user',
        centers: centers,
        requirePassword: true,
      ),
    );
    if (saved == null) {
      return;
    }

    try {
      await ref.read(dataStoreAdapterProvider).createUser(
            email: saved.email,
            displayName: saved.displayName,
            password: saved.password!,
            role: saved.role,
            centerId: saved.center?.centerId,
            isActive: saved.isActive,
          );
      ref.invalidate(usersProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add user: $error')),
        );
      }
    }
  }

  Future<void> _removeUser(
    BuildContext context,
    WidgetRef ref,
    User user,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove user'),
        content: Text(
          'Deactivate ${user.displayName}? They will no longer be able to sign in.',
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
      await ref.read(dataStoreAdapterProvider).deleteUser(user.userId);
      ref.invalidate(usersProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove user: $error')),
        );
      }
    }
  }

  Future<void> _editUser(
    BuildContext context,
    WidgetRef ref,
    User user,
    List<entities.WashCenter> centers,
  ) async {
    final saved = await showDialog<_UserFormResult>(
      context: context,
      builder: (context) => _UserFormDialog(
        title: 'Edit user',
        centers: centers,
        initialDisplayName: user.displayName,
        initialEmail: user.email,
        initialRole: user.role,
        initialCenter: _centerById(centers, user.centerId),
        initialIsActive: user.isActive,
        canRemove: user.isActive && user.userId != ref.read(currentUserProvider)?.userId,
        onRemove: () {
          Navigator.pop(context);
          _removeUser(context, ref, user);
        },
      ),
    );
    if (saved == null) {
      return;
    }

    try {
      await ref.read(dataStoreAdapterProvider).updateUser(
            user.userId,
            email: saved.email,
            displayName: saved.displayName,
            password: saved.password,
            role: saved.role,
            centerId: saved.center?.centerId,
            clearCenterId: saved.center == null,
            isActive: saved.isActive,
          );
      ref.invalidate(usersProvider);
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update user: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(usersProvider);
    final centersAsync = ref.watch(centersProvider);
    final currentUser = ref.watch(currentUserProvider);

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
              TextButton(
                onPressed: () => context.go('/settings/analytics'),
                child: const Text('Analytics'),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => _addUser(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add user'),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: usersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => Center(child: Text('Failed to load users: $error')),
            data: (users) => centersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(child: Text('Failed to load outlets: $error')),
              data: (centers) => RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(usersProvider);
                  ref.invalidate(centersProvider);
                },
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: users.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) {
                    final user = users[index];
                    final center = _centerById(centers, user.centerId);
                    final canRemove =
                        user.isActive && user.userId != currentUser?.userId;
                    return ListTile(
                      title: Text(user.displayName),
                      subtitle: Text(
                        [
                          user.email,
                          _centerLabel(center),
                          if (!user.isActive) 'Inactive',
                        ].join(' · '),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Chip(label: Text(user.role.value)),
                          if (canRemove)
                            IconButton(
                              icon: const Icon(Icons.person_remove_outlined),
                              tooltip: 'Remove user',
                              onPressed: () => _removeUser(context, ref, user),
                            ),
                        ],
                      ),
                      onTap: () => _editUser(context, ref, user, centers),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _UserFormResult {
  const _UserFormResult({
    required this.displayName,
    required this.email,
    required this.role,
    required this.isActive,
    this.password,
    this.center,
  });

  final String displayName;
  final String email;
  final UserRole role;
  final bool isActive;
  final String? password;
  final entities.WashCenter? center;
}

class _UserFormDialog extends StatefulWidget {
  const _UserFormDialog({
    required this.title,
    required this.centers,
    this.initialDisplayName,
    this.initialEmail,
    this.initialRole,
    this.initialCenter,
    this.initialIsActive = true,
    this.requirePassword = false,
    this.canRemove = false,
    this.onRemove,
  });

  final String title;
  final List<entities.WashCenter> centers;
  final String? initialDisplayName;
  final String? initialEmail;
  final UserRole? initialRole;
  final entities.WashCenter? initialCenter;
  final bool initialIsActive;
  final bool requirePassword;
  final bool canRemove;
  final VoidCallback? onRemove;

  @override
  State<_UserFormDialog> createState() => _UserFormDialogState();
}

class _UserFormDialogState extends State<_UserFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late UserRole _role;
  entities.WashCenter? _center;
  late bool _isActive;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialDisplayName ?? '');
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
    _passwordController = TextEditingController();
    _role = widget.initialRole ?? UserRole.technician;
    _center = widget.initialCenter;
    _isActive = widget.initialIsActive;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    final displayName = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (displayName.isEmpty || email.isEmpty) {
      setState(() => _error = 'Name and email are required.');
      return;
    }
    if (widget.requirePassword && password.isEmpty) {
      setState(() => _error = 'Password is required.');
      return;
    }
    if (_role != UserRole.owner && _center == null) {
      setState(() => _error = 'Supervisors and technicians must be assigned to an outlet.');
      return;
    }

    Navigator.pop(
      context,
      _UserFormResult(
        displayName: displayName,
        email: email,
        role: _role,
        isActive: _isActive,
        password: password.isEmpty ? null : password,
        center: _center,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Display name'),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emailController,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passwordController,
              decoration: InputDecoration(
                labelText: widget.requirePassword ? 'Password' : 'New password (optional)',
              ),
              obscureText: true,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<UserRole>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: UserRole.values
                  .map(
                    (role) => DropdownMenuItem(
                      value: role,
                      child: Text(role.value),
                    ),
                  )
                  .toList(),
              onChanged: (role) {
                if (role == null) {
                  return;
                }
                setState(() {
                  _role = role;
                  if (role == UserRole.owner) {
                    _center = null;
                  }
                });
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<entities.WashCenter?>(
              initialValue: _center,
              decoration: const InputDecoration(labelText: 'Outlet'),
              items: [
                if (_role == UserRole.owner)
                  const DropdownMenuItem<entities.WashCenter?>(
                    value: null,
                    child: Text('All outlets'),
                  ),
                ...widget.centers.map(
                  (center) => DropdownMenuItem(
                    value: center,
                    child: Text(center.name),
                  ),
                ),
              ],
              onChanged: _role == UserRole.owner
                  ? (center) => setState(() => _center = center)
                  : (center) => setState(() => _center = center),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              value: _isActive,
              onChanged: (value) => setState(() => _isActive = value),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (widget.canRemove && widget.onRemove != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                  side: BorderSide(color: Theme.of(context).colorScheme.error),
                ),
                onPressed: widget.onRemove,
                icon: const Icon(Icons.person_remove_outlined),
                label: const Text('Remove user'),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
