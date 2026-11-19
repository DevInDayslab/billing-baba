import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/collaboration/application/permission_service_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/permission_module.dart';
import 'package:billing_baba/features/settings/application/settings_save_feedback.dart';
import 'package:billing_baba/features/settings/application/settings_save_messages.dart';
import 'package:billing_baba/features/settings/models/party_settings.dart';
import 'package:billing_baba/features/settings/application/business_client_preferences_sync_provider.dart';
import 'package:billing_baba/features/settings/repositories/party_settings_repository.dart';
import 'package:billing_baba/features/settings/application/reminder_settings_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'reminder_settings_provider.dart'
    show
        partyPaymentReminderEnabledProvider,
        partyScheduledReminderGloballyEnabledProvider;

final partySettingsRepositoryProvider =
    FutureProvider<PartySettingsRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
      final cloudSync = await ref.watch(businessClientPreferencesSyncProvider.future);
      return PartySettingsRepository(storage, businessId, cloudSync: cloudSync);
    });

final partySettingsProvider =
    AsyncNotifierProvider<PartySettingsNotifier, PartySettings>(
      PartySettingsNotifier.new,
    );

final partyGroupingEnabledProvider = Provider<bool>((ref) {
  return ref.watch(partySettingsProvider).value?.partyGroupingEnabled ?? true;
});

final partyShippingAddressEnabledProvider = Provider<bool>((ref) {
  return ref.watch(partySettingsProvider).value?.shippingAddressEnabled ?? true;
});

final partyPrintShippingAddressEnabledProvider = Provider<bool>((ref) {
  return ref
          .watch(partySettingsProvider)
          .value
          ?.printShippingAddressEnabled ??
      true;
});

final partyManageStatusEnabledProvider = Provider<bool>((ref) {
  return ref.watch(partySettingsProvider).value?.managePartyStatusEnabled ??
      true;
});

final partyLoyaltyPointsEnabledProvider = Provider<bool>((ref) {
  return ref.watch(partySettingsProvider).value?.loyaltyPointsEnabled ?? false;
});

final partyHiddenLedgerEnabledProvider = Provider<bool>((ref) {
  return ref.watch(partySettingsProvider).value?.hiddenLedgerEnabled ?? true;
});

/// Send / schedule payment reminders (reminder settings + share permission).
final canUsePartyPaymentReminderProvider = Provider<bool>((ref) {
  if (!ref.watch(partyPaymentReminderEnabledProvider)) return false;
  final permissions = ref.watch(permissionServiceProvider);
  return permissions.canShare(PermissionModule.party) ||
      permissions.canShare(PermissionModule.sale);
});

/// Hidden ledger UI and short-payment routing (party setting + role).
final canUseHiddenLedgerProvider = Provider<bool>((ref) {
  if (!ref.watch(partyHiddenLedgerEnabledProvider)) return false;
  return ref.watch(permissionServiceProvider).canViewHiddenLedger;
});

class PartySettingsNotifier extends AsyncNotifier<PartySettings> {
  @override
  Future<PartySettings> build() async {
    ref.watch(currentBusinessProvider);
    final repo = await ref.watch(partySettingsRepositoryProvider.future);
    return repo.load();
  }

  Future<void> patch(PartySettingsUpdater update) async {
    final current = state.requireValue;
    final next = update(current);
    final repo = await ref.read(partySettingsRepositoryProvider.future);
    await repo.save(next);
    state = AsyncData(next);
    notifySettingsSaved(message: SettingsSaveMessages.party);
  }
}
