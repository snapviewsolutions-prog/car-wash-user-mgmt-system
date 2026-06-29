import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/adapters/analytics_adapter.dart';
import '../../data/adapters/auth_adapter.dart';
import '../../data/adapters/blob_storage_adapter.dart';
import '../../data/adapters/data_store_adapter.dart';
import '../../data/adapters/image_processing_adapter.dart';
import '../../data/adapters/notification_adapter.dart';
import '../../data/adapters/rest/dio_client.dart';
import '../../data/adapters/rest/rest_analytics_adapter.dart';
import '../../data/adapters/rest/rest_auth_adapter.dart';
import '../../data/adapters/rest/rest_blob_storage_adapter.dart';
import '../../data/adapters/rest/rest_data_store_adapter.dart';
import '../../data/adapters/compressing_image_processing_adapter.dart';
import '../../data/adapters/rest/rest_notification_adapter.dart';
import '../../core/theme/theme_state.dart';
import '../../domain/entities/bootstrap.dart';
import '../../domain/entities/user.dart';
import '../storage/secure_storage_service.dart';
import 'session_controller.dart';

final secureStorageProvider = Provider<SecureStorageService>(
  (ref) => SecureStorageService(),
);

final dioClientProvider = Provider<DioClient>((ref) => DioClient());

final authAdapterProvider = Provider<AuthAdapter>((ref) {
  final client = ref.watch(dioClientProvider);
  return RestAuthAdapter(client);
});

final dataStoreAdapterProvider = Provider<DataStoreAdapter>((ref) {
  final client = ref.watch(dioClientProvider);
  return RestDataStoreAdapter(client);
});

final blobStorageAdapterProvider = Provider<BlobStorageAdapter>((ref) {
  final client = ref.watch(dioClientProvider);
  final storage = ref.watch(secureStorageProvider);
  return RestBlobStorageAdapter(
    client,
    imageStorageTypeResolver: () async => ImageStorageType.fromStorageKey(
      await storage.readImageStorageType(),
    ),
  );
});

final imageProcessingAdapterProvider = Provider<ImageProcessingAdapter>(
  (ref) => CompressingImageProcessingAdapter(),
);

final notificationAdapterProvider = Provider<NotificationAdapter>(
  (ref) => WhatsAppNotificationAdapter(),
);

final analyticsAdapterProvider = Provider<AnalyticsAdapter>((ref) {
  final client = ref.watch(dioClientProvider);
  return RestAnalyticsAdapter(client);
});

final bootstrapProvider = FutureProvider<Bootstrap?>((ref) async {
  final storage = ref.watch(secureStorageProvider);
  return storage.readBootstrap();
});

final currentUserProvider = Provider<User?>((ref) {
  return ref.watch(sessionControllerProvider).user;
});
