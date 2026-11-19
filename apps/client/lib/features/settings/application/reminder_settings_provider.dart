import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/settings/application/business_client_preferences_sync_provider.dart';
import 'package:billing_baba/features/settings/application/settings_save_feedback.dart';
import 'package:billing_baba/features/settings/repositories/party_settings_repository.dart';
import 'package:billing_baba/features/settings/application/settings_save_messages.dart';
import 'package:billing_baba/features/settings/models/reminder_settings.dart';
import 'package:billing_baba/features/settings/repositories/reminder_settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final reminderSettingsRepositoryProvider =
    FutureProvider<ReminderSettingsRepository>((ref) async {
      final storage = await ref.watch(storageServiceProvider.future);
      final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
      final cloudSync = await ref.watch(
        businessClientPreferencesSyncProvider.future,
      );
      return ReminderSettingsRepository(
        storage,
        businessId,
        cloudSync: cloudSync,
      );
    });

final reminderSettingsProvider =
    AsyncNotifierProvider<ReminderSettingsNotifier, ReminderSettings>(
      ReminderSettingsNotifier.new,
    );

final partyPaymentReminderEnabledProvider = Provider<bool>((ref) {
  return ref
          .watch(reminderSettingsProvider)
          .value
          ?.partyPaymentRemindersEnabled ??
      true;
});

final partyScheduledReminderGloballyEnabledProvider = Provider<bool>((ref) {
  return ref
          .watch(reminderSettingsProvider)
          .value
          ?.partyScheduledRemindersEnabled ??
      true;
});

final todoAutomatedReminderEnabledProvider = Provider<bool>((ref) {
  return ref.watch(reminderSettingsProvider).value?.todoPendingRemindersEnabled ??
      false;
});

class ReminderSettingsNotifier extends AsyncNotifier<ReminderSettings> {
  @override
  Future<ReminderSettings> build() async {
    ref.watch(currentBusinessProvider);
    final repo = await ref.watch(reminderSettingsRepositoryProvider.future);
    final storage = await ref.watch(storageServiceProvider.future);
    final businessId = ref.watch(currentBusinessProvider)?.id ?? '';
    final partySettings = await PartySettingsRepository(storage, businessId)
        .load();
    return repo.load(legacyPartySettings: partySettings);
  }

  Future<void> save(ReminderSettings settings) async {
    final repo = await ref.read(reminderSettingsRepositoryProvider.future);
    await repo.save(settings);
    state = AsyncData(settings);
    notifySettingsSaved(message: SettingsSaveMessages.reminders);
  }

  Future<void> patch(ReminderSettings Function(ReminderSettings) update) async {
    final current = state.requireValue;
    await save(update(current));
  }
}