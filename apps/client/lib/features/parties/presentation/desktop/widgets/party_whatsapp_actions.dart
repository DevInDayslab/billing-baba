import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_ledger_service.dart';
import 'package:billing_baba/features/parties/application/party_reminder_schedule_provider.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/settings/models/party_settings.dart';
import 'package:billing_baba/features/settings/models/reminder_settings.dart';
import 'package:billing_baba/shared/utils/whatsapp_launcher.dart';
import 'package:billing_baba/features/parties/repositories/party_reminder_schedule_repository.dart';
import 'package:billing_baba/features/purchases/application/purchase_service.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:billing_baba/features/parties/utils/party_whatsapp_details_message.dart';
import 'package:billing_baba/features/settings/application/notifications_remote_provider.dart';
import 'package:billing_baba/features/settings/application/reminder_settings_provider.dart';
import 'package:billing_baba/features/settings/application/whatsapp_settings_provider.dart';
import 'package:billing_baba/features/settings/data/notifications_remote_data_source.dart';
import 'package:billing_baba/features/settings/repositories/notifications_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Party detail WhatsApp payment reminder and schedule actions.
///
/// Party WhatsApp share (manual) and payment reminders (Twilio).
abstract final class PartyWhatsAppActions {
  /// Opens WhatsApp with a pre-filled party summary (phone, balance, credit limit).
  static Future<void> sharePartyDetailsOnWhatsApp(
    BuildContext context,
    WidgetRef ref,
    PartyModel party, {
    required double receivable,
    required double payable,
  }) async {
    final reminderSettings = await ref.read(reminderSettingsProvider.future);
    final phone = PartyModel.normalizePhone(party.phone);
    final waDigits = phone.length == 10
        ? WhatsAppLauncher.digitsForWaMe(phone)
        : null;
    final businessName = ref.read(sidebarBusinessProvider).name.trim();

    final message = PartyWhatsAppDetailsMessage.build(
      party: party,
      businessName: businessName,
      receivable: receivable,
      payable: payable,
      shareSettings: reminderSettings,
    );

    final opened = await WhatsAppLauncher.openChat(
      message: message,
      waMePhoneDigits: waDigits,
    );
    if (!context.mounted) return;
    if (!opened) {
      _snack(context, 'Could not open WhatsApp on this device');
    }
  }

  /// Sends a WhatsApp payment reminder now via `POST /parties/:id/reminders`.
  static Future<void> sendPaymentReminderNow(
    BuildContext context,
    WidgetRef ref,
    PartyModel party, {
    double? outstanding,
  }) async {
    if (!ref.read(partyPaymentReminderEnabledProvider)) return;

    final salesService = await ref.read(salesServiceProvider.future);
    await salesService.syncReceivedPaymentsForPartyLedger();
    final purchaseService = await ref.read(purchaseServiceProvider.future);
    await purchaseService.syncPaidPaymentsForPartyLedger();
    if (!context.mounted) return;

    ref.invalidate(partyLedgerProvider(party.id));
    final ledger = await ref.read(partyLedgerProvider(party.id).future);
    if (!context.mounted) return;

    final outstandingIndex = ref.read(partyOutstandingIndexProvider).value;

    final receivable = resolvePartyReceivableAmount(
      party: party,
      summary: ledger.summary,
      outstandingIndex: outstandingIndex,
    );
    final payable = resolvePartyPayableAmount(
      party: party,
      summary: ledger.summary,
      outstandingIndex: outstandingIndex,
    );

    if (receivable <= 0) {
      if (payable > 0) {
        final phone = PartyModel.normalizePhone(party.phone);
        if (phone.length != 10) {
          _snack(context, 'Party has no valid phone number');
          return;
        }
        await _openManualPayableNotice(context, ref, party, payable);
        return;
      }
      final signed = resolvePartyLedgerOutstanding(
        party: party,
        summary: ledger.summary,
        outstandingIndex: outstandingIndex,
      );
      _snack(
        context,
        signed < 0
            ? 'This party has advance/credit — nothing to collect'
            : 'No receivable balance for this party',
      );
      return;
    }

    final phone = PartyModel.normalizePhone(party.phone);
    if (phone.length != 10) {
      _snack(context, 'Party has no valid phone number');
      return;
    }

    final enabled = await _ensureWhatsAppEnabled(context, ref);
    if (!enabled || !context.mounted) return;

    final result = await _withLoading(
      context,
      () => _sendReceivableReminder(
        ref,
        partyId: party.id,
        phone: phone,
        receivable: receivable,
      ),
    );
    if (!context.mounted) return;
    if (result == null) return;

    await _showDispatchResult(
      context,
      ref,
      party: party,
      receivable: receivable,
      result: result,
      success: 'Payment reminder sent',
      deduped: 'Reminder already sent recently',
    );
  }

  static Future<NotifyDispatchResult?> _sendReceivableReminder(
    WidgetRef ref, {
    required String partyId,
    required String phone,
    required double receivable,
  }) async {
    try {
      final repo = await ref.read(notificationsRepositoryProvider.future);
      return repo.sendPartyReminder(
        partyId: partyId,
        phone: phone,
        outstandingAmount: receivable,
      );
    } on NotificationDispatchException catch (e) {
      if (e.code == 'NO_OUTSTANDING_BALANCE') {
        return NotifyDispatchResult(
          notified: false,
          errorCode: e.code,
          errorMessage: e.message,
        );
      }
      rethrow;
    }
  }

  static Future<void> showReminderDialog(
    BuildContext context,
    WidgetRef ref,
    PartyModel party, {
    required double outstanding,
  }) async {
    if (!ref.read(partyScheduledReminderGloballyEnabledProvider)) {
      _snack(context, 'Scheduled reminders are turned off in Settings → Reminders');
      return;
    }

    final defaults =
        ref.read(reminderSettingsProvider).value?.partyScheduled;
    final existing = ref.read(partyNextReminderProvider(party.id));
    var frequency =
        existing?.frequency ??
        _defaultPartyFrequency(defaults?.cadence) ??
        PartyReminderFrequency.once;
    var customDays =
        existing?.customIntervalDays ?? defaults?.customIntervalDays ?? 7;
    var date =
        existing?.nextReminderAt ?? DateTime.now().add(const Duration(days: 1));
    var sendCopy =
        existing?.sendCopyToMyself ?? defaults?.sendCopyToMyself ?? false;
    var saving = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            final dateLabel = DateFormat('dd MMM, yyyy').format(date);
            final freqLabel = switch (frequency) {
              PartyReminderFrequency.once => null,
              PartyReminderFrequency.daily => 'Daily',
              PartyReminderFrequency.weekly => 'Weekly',
              PartyReminderFrequency.monthly => 'Monthly',
              PartyReminderFrequency.custom => 'Every $customDays days',
            };
            final nextLabel = freqLabel == null
                ? 'Next Reminder at $dateLabel'
                : 'Next Reminder at $dateLabel ($freqLabel)';

            return Dialog(
              backgroundColor: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              existing == null
                                  ? 'Set Reminder'
                                  : 'Edit Reminder',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (existing != null)
                            IconButton(
                              tooltip: 'Delete reminder',
                              onPressed: saving
                                  ? null
                                  : () async {
                                      await ref
                                          .read(
                                            partyReminderScheduleMapProvider
                                                .notifier,
                                          )
                                          .clear(party.id);
                                      if (ctx.mounted) {
                                        Navigator.pop(ctx, false);
                                      }
                                    },
                              icon: const Icon(Icons.delete_outline),
                            ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: saving
                                ? null
                                : () => Navigator.pop(ctx, false),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${party.name}: ',
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 14,
                              ),
                            ),
                            TextSpan(
                              text: PartyModel.displayOutstanding(outstanding),
                              style: TextStyle(
                                color: outstanding > 0
                                    ? const Color(0xFF2E7D32)
                                    : AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Select Frequency',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      _FrequencyRadios(
                        value: frequency,
                        enabled: !saving,
                        onChanged: (v) => setLocal(() => frequency = v),
                      ),
                      if (frequency == PartyReminderFrequency.custom) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Text('Every '),
                            SizedBox(
                              width: 56,
                              child: TextFormField(
                                initialValue: '$customDays',
                                enabled: !saving,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (v) {
                                  final parsed = int.tryParse(v);
                                  if (parsed != null) {
                                    setLocal(
                                      () => customDays = parsed.clamp(1, 365),
                                    );
                                  }
                                },
                              ),
                            ),
                            const Text(' days'),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      const Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Select Date',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            TextSpan(
                              text: '*',
                              style: TextStyle(color: AppColors.error),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: saving
                            ? null
                            : () async {
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate: date.isBefore(DateTime.now())
                                      ? DateTime.now()
                                      : date,
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now().add(
                                    const Duration(days: 365 * 2),
                                  ),
                                );
                                if (picked != null) {
                                  setLocal(() => date = picked);
                                }
                              },
                        borderRadius: BorderRadius.circular(8),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            suffixIcon: Icon(
                              Icons.calendar_today_outlined,
                              color: Colors.blue.shade600,
                              size: 20,
                            ),
                          ),
                          child: Text(dateLabel),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E0),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          nextLabel,
                          style: TextStyle(
                            color: Colors.orange.shade900,
                            fontWeight: FontWeight.w500,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE3F2FD),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Send a copy to yourself',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'You will receive a notification 24 hrs before '
                            'it is sent to the party.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          value: sendCopy,
                          onChanged: saving
                              ? null
                              : (v) => setLocal(() => sendCopy = v),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: saving
                                ? null
                                : () async {
                                    Navigator.pop(ctx, false);
                                    if (!context.mounted) return;
                                    await sendPaymentReminderNow(
                                      context,
                                      ref,
                                      party,
                                      outstanding: outstanding,
                                    );
                                  },
                            child: const Text('Send now'),
                          ),
                          TextButton(
                            onPressed: saving
                                ? null
                                : () => Navigator.pop(ctx, false),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.grey.shade800,
                              backgroundColor: Colors.grey.shade200,
                            ),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: saving
                                ? null
                                : () {
                                    setLocal(() => saving = true);
                                    Navigator.pop(ctx, true);
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFE53935),
                            ),
                            child: saving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Save'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmed != true || !context.mounted) return;

    final next = DateTime(date.year, date.month, date.day);
    try {
      await ref
          .read(partyReminderScheduleMapProvider.notifier)
          .save(
            PartyReminderSchedule(
              partyId: party.id,
              frequency: frequency,
              nextReminderAt: next,
              sendCopyToMyself: sendCopy,
              customIntervalDays: frequency == PartyReminderFrequency.custom
                  ? customDays
                  : null,
            ),
          );
    } on Object catch (e) {
      if (!context.mounted) return;
      _snack(context, 'Could not save reminder schedule: $e');
      return;
    }

    if (!context.mounted) return;
    final freqSuffix = switch (frequency) {
      PartyReminderFrequency.once => '',
      PartyReminderFrequency.daily => ' (Daily)',
      PartyReminderFrequency.weekly => ' (Weekly)',
      PartyReminderFrequency.monthly => ' (Monthly)',
      PartyReminderFrequency.custom => ' (Every $customDays days)',
    };
    _snack(
      context,
      'Next Reminder at ${DateFormat('dd MMM yyyy').format(next)}$freqSuffix',
    );
  }

  static Future<bool> _ensureWhatsAppEnabled(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final settings = await ref.read(whatsAppSettingsProvider.future);
    if (settings.enabled) return true;
    if (!context.mounted) return false;
    _snack(context, 'Enable WhatsApp Messaging in Settings first');
    return false;
  }

  static Future<T?> _withLoading<T>(
    BuildContext context,
    Future<T> Function() action,
  ) async {
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const PopScope(
          canPop: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
    );

    try {
      return await action();
    } on Object catch (e) {
      if (context.mounted) {
        _snack(context, NotificationsRepository.messageFor(e));
      }
      return null;
    } finally {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  static Future<void> _showDispatchResult(
    BuildContext context,
    WidgetRef ref, {
    required PartyModel party,
    required double receivable,
    required NotifyDispatchResult result,
    required String success,
    required String deduped,
  }) async {
    if (result.notified) {
      _snack(context, result.deduped ? deduped : success);
      return;
    }

    if (result.errorCode == 'NO_OUTSTANDING_BALANCE') {
      await _openManualPaymentReminder(context, ref, party, receivable);
      return;
    }

    if (result.errorCode == 'SESSION_WINDOW') {
      if (!context.mounted) return;
      final manual = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('WhatsApp session expired'),
          content: Text(
            result.errorMessage ??
                'Ask ${party.name} to send any message to your WhatsApp '
                'Business number, then retry.\n\n'
                'You can also open WhatsApp manually with a pre-filled reminder.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Open WhatsApp'),
            ),
          ],
        ),
      );
      if (manual == true && context.mounted) {
        await _openManualPaymentReminder(context, ref, party, receivable);
      }
      return;
    }

    _snack(context, result.errorMessage ?? 'Failed to send reminder');
  }

  static Future<void> _openManualPayableNotice(
    BuildContext context,
    WidgetRef ref,
    PartyModel party,
    double payable,
  ) async {
    final phone = PartyModel.normalizePhone(party.phone);
    final waDigits = phone.length == 10
        ? WhatsAppLauncher.digitsForWaMe(phone)
        : null;
    final businessName =
        ref.read(sidebarBusinessProvider).name.trim();

    final amountText = PartyModel.displayOutstanding(payable);
    final message = [
      PartyPaymentPayableMessageTemplate.greetingLine.replaceAll(
        PartyPaymentPayableMessageTemplate.partyNameToken,
        party.name,
      ),
      PartyPaymentPayableMessageTemplate.pendingLine
          .replaceAll(
            PartyPaymentPayableMessageTemplate.amountToken,
            amountText,
          )
          .replaceAll(
            PartyPaymentPayableMessageTemplate.businessNameToken,
            businessName.isEmpty ? 'us' : businessName,
          ),
      PartyPaymentPayableMessageTemplate.closingLine,
    ].join('\n');

    final opened = await WhatsAppLauncher.openChat(
      message: message,
      waMePhoneDigits: waDigits,
    );
    if (!context.mounted) return;
    if (!opened) {
      _snack(context, 'Could not open WhatsApp on this device');
    }
  }

  static Future<void> _openManualPaymentReminder(
    BuildContext context,
    WidgetRef ref,
    PartyModel party,
    double receivable,
  ) async {
    final phone = PartyModel.normalizePhone(party.phone);
    final waDigits = phone.length == 10
        ? WhatsAppLauncher.digitsForWaMe(phone)
        : null;
  final businessName =
        ref.read(sidebarBusinessProvider).name.trim();

    final amountText = PartyModel.displayOutstanding(receivable);
    final message = [
      PartyPaymentReminderMessageTemplate.greetingLine.replaceAll(
        PartyPaymentReminderMessageTemplate.partyNameToken,
        party.name,
      ),
      PartyPaymentReminderMessageTemplate.pendingLine
          .replaceAll(
            PartyPaymentReminderMessageTemplate.amountToken,
            amountText,
          )
          .replaceAll(
            PartyPaymentReminderMessageTemplate.businessNameToken,
            businessName.isEmpty ? 'us' : businessName,
          ),
      PartyPaymentReminderMessageTemplate.closingLine,
    ].join('\n');

    final opened = await WhatsAppLauncher.openChat(
      message: message,
      waMePhoneDigits: waDigits,
    );
    if (!context.mounted) return;
    if (!opened) {
      _snack(context, 'Could not open WhatsApp on this device');
    }
  }

  static PartyReminderFrequency? _defaultPartyFrequency(ReminderCadence? cadence) {
    return switch (cadence) {
      ReminderCadence.daily => PartyReminderFrequency.daily,
      ReminderCadence.weekly => PartyReminderFrequency.weekly,
      ReminderCadence.monthly => PartyReminderFrequency.monthly,
      ReminderCadence.custom => PartyReminderFrequency.custom,
      null => null,
    };
  }

  static void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _FrequencyRadios extends StatelessWidget {
  const _FrequencyRadios({
    required this.value,
    required this.onChanged,
    required this.enabled,
  });

  final PartyReminderFrequency value;
  final ValueChanged<PartyReminderFrequency> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final option in PartyReminderFrequency.values)
          ChoiceChip(
            label: Text(option.label),
            selected: value == option,
            onSelected: enabled
                ? (_) => onChanged(option)
                : null,
          ),
      ],
    );
  }
}
