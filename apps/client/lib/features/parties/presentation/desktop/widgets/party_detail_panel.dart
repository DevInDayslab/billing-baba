import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/collaboration/application/permission_service_provider.dart';
import 'package:billing_baba/features/collaboration/domain/models/permission_module.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_error_mapper.dart';
import 'package:billing_baba/features/parties/application/party_ledger_service.dart';
import 'package:billing_baba/features/parties/application/party_reminder_schedule_provider.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/models/party_ledger_model.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_actions.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_actions_menu_button.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_avatar.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_detail_summary.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_ledger_transactions_section.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_more_details_dialog.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_profile_image_preview_dialog.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_whatsapp_actions.dart';
import 'package:billing_baba/features/parties/utils/party_projected_balance.dart';
import 'package:billing_baba/features/parties/repositories/party_reminder_schedule_repository.dart';
import 'package:billing_baba/features/settings/application/party_settings_provider.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart';

class PartyDetailPanel extends ConsumerWidget {
  const PartyDetailPanel({
    required this.partyId,
    this.onBack,
    super.key,
  });

  final String partyId;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(partyDetailProvider(partyId));
    final usingCache = ref.watch(partiesUsingCacheProvider);

    return detailAsync.when(
      loading: () => const _PartyDetailLoading(),
      error: (error, _) => _PartyDetailError(
        message: PartyErrorMapper.messageFor(error),
        onRetry: () => ref.invalidate(partyDetailProvider(partyId)),
      ),
      data: (party) {
        // The list is patched immediately on save; prefer it so the header
        // reflects edits without waiting for a detail refetch.
        final listParty = ref
            .watch(partyListProvider)
            .asData
            ?.value
            .where((item) => item.id == party.id)
            .firstOrNull;
        final displayParty = listParty ?? party;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (usingCache)
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  0,
                ),
                child: _OfflineBanner(),
              ),
            Expanded(
              child: _PartyDetailContent(
                party: displayParty,
                onBack: onBack,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PartyDetailContent extends ConsumerWidget {
  const _PartyDetailContent({
    required this.party,
    this.onBack,
  });

  final PartyModel party;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledgerAsync = ref.watch(partyTimelineProvider(party.id));
    final businessName = ref.watch(sidebarBusinessProvider).name;
    final transactionsAsync = ledgerAsync.whenData(
      (ledger) => ledger.transactions,
    );

    return Column(
      key: ValueKey(party.id),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PartyDetailHeader(
          party: party,
          ledgerAsync: ledgerAsync,
          businessName: businessName,
          onBack: onBack,
        ),
        const Divider(height: 1, thickness: 1, color: Color(0xFFE0E0E0)),
        Expanded(
          child: ledgerAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) => _PartyDetailError(
              message: PartyErrorMapper.messageFor(error),
              onRetry: OfflineUiMessages.isOfflineError(error)
                  ? null
                  : () => ref.invalidate(partyTimelineProvider(party.id)),
            ),
            data: (_) => PartyLedgerTransactionsSection(
              transactionsAsync: transactionsAsync,
              onRefresh: () async =>
                  ref.invalidate(partyTimelineProvider(party.id)),
            ),
          ),
        ),
      ],
    );
  }
}

class _PartyDetailHeader extends ConsumerWidget {
  const _PartyDetailHeader({
    required this.party,
    required this.ledgerAsync,
    required this.businessName,
    this.onBack,
  });

  final PartyModel party;
  final AsyncValue<PartyLedgerModel> ledgerAsync;
  final String businessName;
  final VoidCallback? onBack;

  String _creditLimitLabel() {
    return ledgerAsync.maybeWhen(
      data: (ledger) {
        final limit = ledger.summary.creditLimit;
        if (limit != null && limit > 0) {
          return PartyModel.formatCurrency(limit);
        }
        return PartyModel.displayCreditLimit(
          hasCustomCreditLimit: party.hasCustomCreditLimit,
          creditLimit: party.creditLimit,
        );
      },
      orElse: () => PartyModel.displayCreditLimit(
        hasCustomCreditLimit: party.hasCustomCreditLimit,
        creditLimit: party.creditLimit,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permissions = ref.watch(permissionServiceProvider);
    final canEditParty = permissions.canEdit(PermissionModule.party);
    final canUsePaymentReminder =
        ref.watch(canUsePartyPaymentReminderProvider);
    final outstandingIndex = ref.watch(partyOutstandingIndexProvider).value;
    final ledgerSummary = ledgerAsync.value?.summary;
    final receivable = resolvePartyReceivableAmount(
      party: party,
      summary: ledgerSummary,
      outstandingIndex: outstandingIndex,
    );
    final payable = resolvePartyPayableAmount(
      party: party,
      summary: ledgerSummary,
      outstandingIndex: outstandingIndex,
    );
    final showWhatsAppReminder = canUsePaymentReminder &&
        partyHasNonZeroOutstanding(
          party: party,
          summary: ledgerSummary,
          outstandingIndex: outstandingIndex,
        );
    final nameStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: party.isActive ? AppColors.textPrimary : AppColors.textSecondary,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (onBack != null) ...[
                IconButton(
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back),
                  tooltip: 'Back to list',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
              PartyAvatar(
                key: ValueKey(
                  'party-detail-avatar-${party.id}-${party.profileMediaAssetId ?? party.profileImageUrl ?? 'none'}',
                ),
                name: party.name,
                seed: party.id,
                partyId: party.id,
                diameter: 40,
                // Reuse the thumbnail the list already cached: instant paint,
                // and no dependency on a "medium" variant existing yet.
                displayContext: ImageDisplayContext.list,
                profileImageUrl: party.profileImageUrl,
                profileMediaAssetId: party.profileMediaAssetId,
                onTap: () {
                  final url = party.profileImageUrl?.trim();
                  if (url != null && url.isNotEmpty) {
                    showPartyProfileImagePreviewDialog(
                      context: context,
                      imageUrl: url,
                      mediaAssetId: party.profileMediaAssetId,
                      onReplace: canEditParty
                          ? () => PartyActions.edit(context, ref, party)
                          : null,
                      onRemove: canEditParty
                          ? () => PartyActions.edit(context, ref, party)
                          : null,
                    );
                    return;
                  }
                  if (canEditParty) {
                    PartyActions.edit(context, ref, party);
                  }
                },
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: PartyDetailNameBlock(
                  party: party,
                  nameStyle: nameStyle,
                  showStatusDot: true,
                ),
              ),
              if (!party.isActive)
                Container(
                  margin: const EdgeInsets.only(right: AppSpacing.xs),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Inactive',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              _PartyHeaderActions(
                party: party,
                canEditParty: canEditParty,
                canUsePaymentReminder: canUsePaymentReminder,
                showWhatsAppReminder: showWhatsAppReminder,
                receivable: receivable,
                payable: payable,
                businessName: businessName,
                ledgerAsync: ledgerAsync,
              ),
            ],
          ),
          Builder(
            builder: (context) {
              if (!ref.watch(partyPaymentReminderEnabledProvider)) {
                return const SizedBox.shrink();
              }
              final next = ref.watch(partyNextReminderProvider(party.id));
              if (next == null) return const SizedBox.shrink();
              final dateLabel = DateFormat(
                'dd MMM yyyy',
              ).format(next.nextReminderAt);
              final freqSuffix = switch (next.frequency) {
                PartyReminderFrequency.once => '',
                PartyReminderFrequency.daily => ' (Daily)',
                PartyReminderFrequency.weekly => ' (Weekly)',
                PartyReminderFrequency.monthly => ' (Monthly)',
                PartyReminderFrequency.custom => ' (Custom)',
              };
              return Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  'Next Reminder at $dateLabel$freqSuffix',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.blue.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          PartyDetailPrimaryFields(
            party: party,
            creditLimitLabel: _creditLimitLabel(),
          ),
        ],
      ),
    );
  }
}

class _PartyHeaderActions extends ConsumerWidget {
  const _PartyHeaderActions({
    required this.party,
    required this.canEditParty,
    required this.canUsePaymentReminder,
    required this.showWhatsAppReminder,
    required this.receivable,
    required this.payable,
    required this.businessName,
    required this.ledgerAsync,
  });

  final PartyModel party;
  final bool canEditParty;
  final bool canUsePaymentReminder;
  final bool showWhatsAppReminder;
  final double receivable;
  final double payable;
  final String businessName;
  final AsyncValue<PartyLedgerModel> ledgerAsync;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (canEditParty)
          _PartyHeaderActionIcon(
            icon: Icons.edit_outlined,
            tooltip: 'Edit party',
            onPressed: () => PartyActions.edit(context, ref, party),
          ),
        if (canUsePaymentReminder) ...[
          if (showWhatsAppReminder)
            _PartyHeaderActionIcon(
              iconWidget: const FaIcon(
                FontAwesomeIcons.whatsapp,
                size: 20,
                color: Color(0xFF25D366),
              ),
              tooltip: 'Share party details on WhatsApp',
              onPressed: () => PartyWhatsAppActions.sharePartyDetailsOnWhatsApp(
                context,
                ref,
                party,
                receivable: receivable,
                payable: payable,
              ),
            ),
          _PartyHeaderActionIcon(
            iconWidget: const FaIcon(
              FontAwesomeIcons.clock,
              size: 18,
              color: Color(0xFF4095F0),
            ),
            tooltip: 'Set Reminder',
            onPressed: () => PartyWhatsAppActions.showReminderDialog(
              context,
              ref,
              party,
              outstanding: receivable,
            ),
          ),
        ],
        PartyActionsMenuButton(
          party: party,
          onMoreDetails: () => showPartyMoreDetailsDialog(
            context,
            ref,
            party: party,
            businessName: businessName,
            ledgerAsync: ledgerAsync,
          ),
        ),
      ],
    );
  }
}

class _PartyHeaderActionIcon extends StatelessWidget {
  const _PartyHeaderActionIcon({
    required this.tooltip,
    this.icon,
    this.iconWidget,
    this.onPressed,
  }) : assert(
         icon != null || iconWidget != null,
         'Either icon or iconWidget must be provided',
       );

  final String tooltip;
  final IconData? icon;
  final Widget? iconWidget;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: iconWidget ?? Icon(icon, size: 20),
      tooltip: tooltip,
      color: iconWidget == null ? AppColors.textSecondary : null,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(
        minWidth: kMinInteractiveDimension,
        minHeight: kMinInteractiveDimension,
      ),
    );
  }
}

class _PartyDetailLoading extends StatelessWidget {
  const _PartyDetailLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}

class _PartyDetailError extends StatelessWidget {
  const _PartyDetailError({
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 32),
            const SizedBox(height: AppSpacing.sm),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ],
        ),
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_outlined,
            color: Colors.orange.shade800,
            size: 18,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Working offline · Showing locally synchronized data.',
              style: TextStyle(
                color: Colors.orange.shade900,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
