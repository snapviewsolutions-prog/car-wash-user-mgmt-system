import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/install_mode.dart';
import '../../core/di/session_controller.dart';
import '../../core/theme/theme_state.dart';
import '../widgets/glass_panel.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    if (InstallMode.showDeveloperPresets) {
      _emailController.text = 'tech@demo.local';
      _passwordController.text = 'Demo123!';
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    await ref.read(sessionControllerProvider.notifier).login(
      email: _emailController.text,
      password: _passwordController.text,
    );
    if (!mounted) {
      return;
    }
    if (ref.read(sessionControllerProvider).status == SessionStatus.authenticated) {
      TextInput.finishAutofillContext(shouldSave: true);
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final error = session.errorMessage;
    final themeState = ref.watch(themeStateProvider).value;
    final emblemUrl = themeState?.emblemUrl;

    return Scaffold(
      appBar: AppBar(title: const Text('Sign In')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: GlassPanel(
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _BrandEmblem(url: emblemUrl),
                      Text(
                        'CAR WASH ACCESS',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (session.bootstrap != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          session.bootstrap!.name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 20),
                      TextField(
                        controller: _emailController,
                        decoration: const InputDecoration(labelText: 'Email'),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.username],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordController,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          suffixIcon: IconButton(
                            icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _loading ? null : _submit(),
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
                        key: const Key('login_submit'),
                        onPressed: _loading ? null : _submit,
                        child: _loading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('LOGIN'),
                      ),
                      TextButton(
                        onPressed: () => ref.read(sessionControllerProvider.notifier).resetEnterprise(),
                        child: const Text('Change enterprise'),
                      ),
                      TextButton(
                        onPressed: () => ref.read(sessionControllerProvider.notifier).resetServer(),
                        child: const Text('Change server URL'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrandEmblem extends StatelessWidget {
  const _BrandEmblem({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;

    if (url == null || url!.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Icon(
          Icons.local_car_wash_rounded,
          size: 56,
          color: palette.primary,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.network(
          url!,
          height: 72,
          width: 72,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => Icon(
            Icons.local_car_wash_rounded,
            size: 56,
            color: palette.primary,
          ),
          loadingBuilder: (context, child, progress) {
            if (progress == null) {
              return child;
            }
            return SizedBox(
              height: 72,
              width: 72,
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: palette.primary,
                  value: progress.expectedTotalBytes != null
                      ? progress.cumulativeBytesLoaded / progress.expectedTotalBytes!
                      : null,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
