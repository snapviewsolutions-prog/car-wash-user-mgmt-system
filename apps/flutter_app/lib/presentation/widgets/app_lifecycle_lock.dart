import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/session_controller.dart';

/// Locks the session after sustained backgrounding and re-prompts biometrics on resume.
class AppLifecycleLock extends ConsumerStatefulWidget {
  const AppLifecycleLock({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLifecycleLock> createState() => _AppLifecycleLockState();
}

class _AppLifecycleLockState extends ConsumerState<AppLifecycleLock>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = ref.read(sessionControllerProvider.notifier);
    switch (state) {
      case AppLifecycleState.paused:
        session.onAppBackgrounded();
      case AppLifecycleState.resumed:
        session.onAppForegrounded();
      case AppLifecycleState.hidden:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
