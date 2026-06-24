import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/theme_state.dart';
import 'presentation/routing/router_provider.dart';

/// Boots the app. Integration tests call this directly after clearing storage.
Future<void> bootstrapApp() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(AppTheme.systemUiOverlayStyle);
  if (const bool.fromEnvironment('INTEGRATION_TEST')) {
    await const FlutterSecureStorage().deleteAll();
  }
  runApp(const ProviderScope(child: CarWashApp()));
}

void main() {
  bootstrapApp();
}

class CarWashApp extends ConsumerWidget {
  const CarWashApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    final theme = ref.watch(appThemeProvider);
    final shellBackground = ref.watch(shellBackgroundProvider);
    final overlayStyle = ref.watch(systemUiOverlayStyleProvider);

    return MaterialApp.router(
      title: 'Car Wash',
      debugShowCheckedModeBanner: false,
      theme: theme,
      themeMode: ThemeMode.dark,
      builder: (context, child) {
        SystemChrome.setSystemUIOverlayStyle(overlayStyle);
        return DecoratedBox(
          decoration: shellBackground,
          child: child ?? const SizedBox.shrink(),
        );
      },
      routerConfig: router,
    );
  }
}
