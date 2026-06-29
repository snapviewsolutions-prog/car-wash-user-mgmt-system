import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app_router.dart';

final goRouterProvider = Provider<GoRouter>((ref) {
  final appRouter = AppRouter(ref);
  ref.onDispose(appRouter.router.dispose);
  return appRouter.router;
});
