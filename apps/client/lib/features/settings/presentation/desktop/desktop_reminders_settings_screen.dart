import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/application/reminder_settings_provider.dart';
import 'package:billing_baba/features/settings/models/reminder_settings.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/general_settings_form_widgets.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/party_reminder_message_dialog.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/transaction_settings_form_widgets.dart';
import 'package:billing_baba/features/settings/presentation/settings_scroll_insets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopRemindersSettingsScreen extends ConsumerStatefulWidget {
  const DesktopRemindersSettingsScreen({this.embedded = false, super.key});

  final bool embedded;

  @override
  ConsumerState<DesktopRemindersSettingsScreen> createState() =>
      _DesktopRemindersSettingsScreenState();
}

class _DesktopRemindersSettingsScreenState
    extends ConsumerState<DesktopRemindersSettingsScreen> {
  ReminderSettings? _draft;
  bool _saving = false;

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || _saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(reminderSettingsProvider.notifier).save(draft);
      if (!mounted) return;
      setState(() => _draft = draft);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(reminderSettingsProvider);

    final body = async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load reminders: $e')),
      data: (settings) {
        _draft ??= settings;
        final draft = _draft!;
        return SingleChildScrollView(
          padding: SettingsScrollInsets.scrollPadding(
            context,
            const EdgeInsets.all(AppSpacing.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GeneralSettingsSectionCard(
                title: 'Automated WhatsApp Reminders',
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enable automated reminders'),
                    subtitle: const Text(
                      'Master switch for all scheduled WhatsApp reminders',
                    ),
                    value: draft.masterAutomatedRemindersEnabled,
                    onChanged: (v) => setState(
                      () => _draft = draft.copyWith(
                        masterAutomatedRemindersEnabled: v,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _ReminderChannelCard(
                title: 'Party payment reminders',
                subtitle: 'Instant payment reminders and default message',
                config: draft.partyPayment,
                masterEnabled: draft.masterAutomatedRemindersEnabled,
                showDueDays: true,
                dueDays: draft.partyPaymentDueDays,
                onDueDaysChanged: (days) => setState(
                  () => _draft = draft.copyWith(partyPaymentDueDays: days),
                ),
                onEditMessage: () async {
                  final saved = await showPartyReminderMessageDialog(
                    context: context,
                    initialAdditionalMessage:
                        draft.partyPayment.additionalMessage,
                  );
                  if (saved == null || !mounted) return;
                  setState(
                    () => _draft = draft.copyWith(
                      partyPayment: draft.partyPayment.copyWith(
                        additionalMessage: saved,
                      ),
                    ),
                  );
                },
                onChanged: (config) => setState(
                  () => _draft = draft.copyWith(partyPayment: config),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ReminderChannelCard(
                title: 'Party scheduled reminders',
                subtitle: 'Recurring payment reminders set per party',
                config: draft.partyScheduled,
                masterEnabled: draft.masterAutomatedRemindersEnabled,
                onChanged: (config) => setState(
                  () => _draft = draft.copyWith(partyScheduled: config),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ReminderChannelCard(
                title: 'Pending to-do reminders',
                subtitle: 'WhatsApp summary of your pending tasks',
                config: draft.todoPending,
                masterEnabled: draft.masterAutomatedRemindersEnabled,
                onChanged: (config) => setState(
                  () => _draft = draft.copyWith(todoPending: config),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              _ReminderChannelCard(
                title: 'Service reminders',
                subtitle: 'Item/service due reminders (coming soon)',
                config: draft.serviceReminders,
                masterEnabled: draft.masterAutomatedRemindersEnabled,
                readOnlyCadence: true,
                onChanged: (config) => setState(
                  () => _draft = draft.copyWith(serviceReminders: config),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              GeneralSettingsSectionCard(
                title: 'Party WhatsApp share',
                children: [
                  const Text(
                    'Fields included when you tap WhatsApp on a party',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Phone & email'),
                    value: draft.partyShareIncludePhone,
                    onChanged: (v) => setState(
                      () => _draft = draft.copyWith(
                        partyShareIncludePhone: v ?? false,
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Outstanding balance'),
                    value: draft.partyShareIncludeBalance,
                    onChanged: (v) => setState(
                      () => _draft = draft.copyWith(
                        partyShareIncludeBalance: v ?? false,
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Credit limit'),
                    value: draft.partyShareIncludeCreditLimit,
                    onChanged: (v) => setState(
                      () => _draft = draft.copyWith(
                        partyShareIncludeCreditLimit: v ?? false,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    final saveBar = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Align(
        alignment: Alignment.centerRight,
        child: FilledButton(
          onPressed: _saving || _draft == null ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ),
    );

    return ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          Expanded(child: body),
          saveBar,
        ],
      ),
    );
  }
}

class _ReminderChannelCard extends StatelessWidget {
  const _ReminderChannelCard({
    required this.title,
    required this.subtitle,
    required this.config,
    required this.masterEnabled,
    required this.onChanged,
    this.showDueDays = false,
    this.dueDays,
    this.onDueDaysChanged,
    this.onEditMessage,
    this.readOnlyCadence = false,
  });

  final String title;
  final String subtitle;
  final AutomatedReminderConfig config;
  final bool masterEnabled;
  final ValueChanged<AutomatedReminderConfig> onChanged;
  final bool showDueDays;
  final int? dueDays;
  final ValueChanged<int>? onDueDaysChanged;
  final VoidCallback? onEditMessage;
  final bool readOnlyCadence;

  @override
  Widget build(BuildContext context) {
    final enabled = masterEnabled && config.enabled;
    return GeneralSettingsSectionCard(
      title: title,
      children: [
        Text(subtitle, style: const TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: AppSpacing.sm),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enabled'),
          value: config.enabled,
          onChanged: masterEnabled
              ? (v) => onChanged(config.copyWith(enabled: v))
              : null,
        ),
        if (enabled && !readOnlyCadence) ...[
          const SizedBox(height: AppSpacing.xs),
          const Text('Default frequency', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            children: [
              for (final cadence in ReminderCadence.values)
                ChoiceChip(
                  label: Text(cadence.label),
                  selected: config.cadence == cadence,
                  onSelected: (_) => onChanged(config.copyWith(cadence: cadence)),
                ),
            ],
          ),
          if (config.cadence == ReminderCadence.custom) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                const Text('Every '),
                SizedBox(
                  width: 72,
                  child: TextFormField(
                    initialValue: '${config.customIntervalDays}',
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(isDense: true),
                    onChanged: (v) {
                      final parsed = int.tryParse(v);
                      if (parsed != null) {
                        onChanged(
                          config.copyWith(
                            customIntervalDays: parsed.clamp(1, 365),
                          ),
                        );
                      }
                    },
                  ),
                ),
                const Text(' days'),
              ],
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Send a copy to myself'),
            value: config.sendCopyToMyself,
            onChanged: (v) => onChanged(config.copyWith(sendCopyToMyself: v)),
          ),
        ],
        if (showDueDays && onDueDaysChanged != null && dueDays != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Expanded(child: Text('Remind after (days overdue)')),
              SizedBox(
                width: 72,
                child: TextFormField(
                  initialValue: '$dueDays',
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(isDense: true),
                  onChanged: (v) {
                    final parsed = int.tryParse(v);
                    if (parsed != null) {
                      onDueDaysChanged!(parsed.clamp(1, 365));
                    }
                  },
                ),
              ),
            ],
          ),
        ],
        if (onEditMessage != null) ...[
          const SizedBox(height: AppSpacing.sm),
          TransactionSettingsLinkButton(
            label: 'Edit payment reminder message >',
            onTap: onEditMessage!,
          ),
        ],
      ],
    );
  }
}