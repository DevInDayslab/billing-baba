import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/sync/engine/sync_metadata_store.dart';
import 'package:billing_baba/core/sync/providers/sync_providers.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_settings.dart';
import 'package:billing_baba/features/sales/repositories/sale_invoice_settings_repository.dart';
import 'package:billing_baba/features/settings/application/settings_save_feedback.dart';
import 'package:billing_baba/features/settings/application/settings_save_messages.dart';
import 'package:billing_baba/features/settings/data/business_client_preferences_sync.dart';
import 'package:billing_baba/features/settings/data/business_settings_local_source.dart';
import 'package:billing_baba/features/settings/data/business_settings_master_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Repository for a firm that is not open. Its changes are queued under that
/// firm and upload when it is next opened.
final _firmRepositoryProvider =
    FutureProvider.family<SaleInvoiceSettingsRepository, String>((
      ref,
      firmId,
    ) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final local = BusinessSettingsLocalSource(ref.watch(appDatabaseProvider));
      String? deviceId;
      try {
        final identity = await ref.watch(syncDeviceIdentityProvider.future);
        deviceId = await identity.deviceId();
      } on Object {
        deviceId = null;
      }
      return SaleInvoiceSettingsRepository(
        storage,
        firmId,
        cloudSync: BusinessClientPreferencesSync(
          master: BusinessSettingsMasterRepository(
            local: local,
            syncQueue: ref.watch(syncQueueProvider),
            businessIdReader: () => firmId,
            deviceIdReader: () => deviceId,
          ),
          local: local,
          businessIdReader: () => firmId,
        ),
      );
    });

/// Transaction settings of a firm that is not open. Null when this device has
/// never downloaded them: saving then would overwrite the real ones with
/// defaults.
final firmPrefixSettingsProvider = FutureProvider.autoDispose
    .family<SaleInvoiceSettings?, String>((ref, firmId) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final isDownloaded =
          SyncMetadataStore(storage).bootstrappedAtFor(firmId) != null ||
          storage.read(SaleInvoiceSettingsRepository.storageKey(firmId)) !=
              null;
      if (!isDownloaded) return null;
      final repository = await ref.watch(
        _firmRepositoryProvider(firmId).future,
      );
      return repository.load(firmId: firmId);
    });

Future<void> updateFirmPrefixSettings(
  ProviderContainer container,
  String firmId,
  SaleInvoiceSettingsUpdater updater,
) async {
  final current = await container.read(
    firmPrefixSettingsProvider(firmId).future,
  );
  if (current == null) return;
  final next = updater(current);
  // Text fields commit on any outside tap, mostly without a change.
  if (mapEquals(current.transactionPrefixes, next.transactionPrefixes) &&
      listEquals(
        current.formExtras.customPrefixes,
        next.formExtras.customPrefixes,
      )) {
    return;
  }
  final repository = await container.read(
    _firmRepositoryProvider(firmId).future,
  );
  await repository.save(next);
  container.invalidate(firmPrefixSettingsProvider(firmId));
  notifySettingsSaved(message: SettingsSaveMessages.transaction);
}

/// The firm whose prefixes a settings screen is showing.
class FirmPrefixSelection {
  const FirmPrefixSelection({
    required this.firmId,
    required this.settings,
    required this.isLoading,
    required this.select,
    required this.update,
  });

  final String firmId;

  /// Null while loading, or when the firm was never downloaded.
  final SaleInvoiceSettings? settings;
  final bool isLoading;
  final ValueChanged<String> select;
  final Future<void> Function(SaleInvoiceSettingsUpdater updater) update;
}

/// Holds the firm picked for prefix editing. The pick is deliberately not
/// saved, so a locked firm asks for its passcode again next time.
class FirmPrefixScope extends ConsumerStatefulWidget {
  const FirmPrefixScope({
    required this.currentFirmId,
    required this.currentSettings,
    required this.onUpdateCurrent,
    required this.builder,
    super.key,
  });

  final String currentFirmId;
  final SaleInvoiceSettings currentSettings;
  final Future<void> Function(SaleInvoiceSettingsUpdater updater)
  onUpdateCurrent;
  final Widget Function(BuildContext context, FirmPrefixSelection selection)
  builder;

  @override
  ConsumerState<FirmPrefixScope> createState() => _FirmPrefixScopeState();
}

class _FirmPrefixScopeState extends ConsumerState<FirmPrefixScope> {
  String? _pickedId;

  @override
  void didUpdateWidget(FirmPrefixScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentFirmId != widget.currentFirmId) _pickedId = null;
  }

  @override
  Widget build(BuildContext context) {
    final picked = _pickedId;
    final isCurrent = picked == null || picked == widget.currentFirmId;
    final other = isCurrent
        ? null
        : ref.watch(firmPrefixSettingsProvider(picked));
    final container = ProviderScope.containerOf(context, listen: false);
    return widget.builder(
      context,
      FirmPrefixSelection(
        firmId: isCurrent ? widget.currentFirmId : picked,
        settings: other == null ? widget.currentSettings : other.value,
        isLoading: other?.isLoading ?? false,
        select: (id) => setState(() => _pickedId = id),
        update: isCurrent
            ? widget.onUpdateCurrent
            : (updater) => updateFirmPrefixSettings(container, picked, updater),
      ),
    );
  }
}
