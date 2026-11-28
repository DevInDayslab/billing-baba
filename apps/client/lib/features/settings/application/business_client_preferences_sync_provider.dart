import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_sync.dart';
import 'package:billing_baba/features/settings/data/business_settings_local_source.dart';
import 'package:billing_baba/features/settings/data/business_settings_master_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final businessSettingsMasterRepositoryProvider =
    FutureProvider<BusinessSettingsMasterRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final db = ref.watch(appDatabaseProvider);
      final queue = ref.watch(syncQueueProvider);
      String? deviceId;
      try {
        final identity = await ref.watch(syncDeviceIdentityProvider.future);
        deviceId = await identity.deviceId();
      } on Object {
        deviceId = null;
      }
      return BusinessSettingsMasterRepository(
        local: BusinessSettingsLocalSource(db),
        syncQueue: queue,
        businessIdReader: () =>
            storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
        deviceIdReader: () => deviceId,
      );
    });

final businessClientPreferencesSyncProvider =
    FutureProvider<BusinessClientPreferencesSync>((ref) async {
      final master = await ref.watch(
        businessSettingsMasterRepositoryProvider.future,
      );
      final db = ref.watch(appDatabaseProvider);
      final storage = await ref.watch(storageServiceProvider.future);
      return BusinessClientPreferencesSync(
        master: master,
        local: BusinessSettingsLocalSource(db),
        businessIdReader: () =>
            storage.read(StorageKeys.lastOpenedBusinessId) ?? '',
      );
    });
