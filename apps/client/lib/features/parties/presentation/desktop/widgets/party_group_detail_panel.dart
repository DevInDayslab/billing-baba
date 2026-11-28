import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_table_row.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/parties/application/parties_selection_providers.dart';
import 'package:billing_baba/features/parties/application/party_group_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/features/parties/models/party_group_summary.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_group_dialog_actions.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_actions.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/party_avatar.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_name_stack.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PartyGroupDetailPanel extends ConsumerWidget {
  const PartyGroupDetailPanel({
    required this.groupName,
    this.onBack,
    super.key,
  });

  final String groupName;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(partyGroupsProvider);
    final summary = ref.watch(selectedPartyGroupSummaryProvider);
    final title = formatPartyGroupSelectionLabel(registry, groupName);
    final parties = ref.watch(partiesInSelectedGroupProvider);
    final isLoading = ref.watch(partyGroupMembersLoadingProvider);
    final selectedPartyId = ref.watch(selectedPartyIdProvider);

    if (summary == null) {
      return const SizedBox.shrink();
    }

    final entry = partyGroupByName(registry, groupName);
    final isRootGroup = entry?.parentName == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PartyGroupDetailHeader(
          summary: summary,
          title: title.isEmpty ? summary.name : title,
          onBack: onBack,
          onAddSubgroup: isRootGroup
              ? () => openDesktopAddSubgroupDialog(context, ref, groupName)
              : null,
        ),
        const Divider(height: 1, color: inventoryCardBorder),
        const InventoryListHeader(
          height: inventoryListHeaderCompactHeight,
          showColumnSeparators: false,
          includeTrailingSpace: false,
          columns: [
            InventoryListColumn(label: 'PARTY NAME'),
            InventoryListColumn(label: 'AMOUNT', fixedWidth: 88),
          ],
        ),
        Expanded(
          child: isLoading
              ? const Center(child: CircularProgressIndicator())
              : parties.isEmpty
              ? const Center(
                  child: Text(
                    'No parties in this group yet.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: parties.length,
                  itemBuilder: (context, index) {
                    final party = parties[index];
                    return _PartyInGroupTile(
                      party: party,
                      index: index,
                      isSelected: party.id == selectedPartyId,
                      onTap: () async {
                        ref.read(selectedPartyIdProvider.notifier).selected =
                            party.id;
                        final service = await ref.read(
                          partyServiceProvider.future,
                        );
                        await service.rememberSelectedParty(party.id);
                      },
                      onDoubleTap: () => PartyActions.edit(context, ref, party),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PartyGroupDetailHeader extends StatelessWidget {
  const _PartyGroupDetailHeader({
    required this.summary,
    required this.title,
    this.onBack,
    this.onAddSubgroup,
  });

  final PartyGroupSummary summary;
  final String title;
  final VoidCallback? onBack;
  final VoidCallback? onAddSubgroup;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onBack != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: IconButton(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (onAddSubgroup != null)
                TextButton.icon(
                  onPressed: onAddSubgroup,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add subgroup'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${summary.partyCount} ${summary.partyCount == 1 ? 'party' : 'parties'}',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.xs,
            children: [
              _SummaryChip(
                label: 'To Receive',
                value: PartyModel.displayOutstanding(summary.totalReceivable),
                color: inventoryPositiveColor,
              ),
              _SummaryChip(
                label: 'To Pay',
                value: PartyModel.displayOutstanding(-summary.totalPayable),
                color: inventoryNegativeColor,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _PartyInGroupTile extends StatelessWidget {
  const _PartyInGroupTile({
    required this.party,
    required this.index,
    required this.isSelected,
    required this.onTap,
    required this.onDoubleTap,
  });

  final PartyModel party;
  final int index;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;

  @override
  Widget build(BuildContext context) {
    final amountColor = party.hasReceivable
        ? inventoryPositiveColor
        : party.hasPayable
        ? inventoryNegativeColor
        : AppColors.textSecondary;
    final amountText = PartyModel.displayOutstanding(party.balance);

    return InventoryListTableRow(
      index: index,
      isSelected: isSelected,
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          children: [
            PartyAvatar(
              name: party.name,
              seed: party.id,
              partyId: party.id,
              diameter: 28,
              profileImageUrl: party.profileImageUrl,
              profileMediaAssetId: party.profileMediaAssetId,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: PartyNameStack(
                party: party,
                showStatusDot: true,
                nameStyle: InventoryStyles.listCellStyle.copyWith(
                  fontWeight: FontWeight.w500,
                  color: party.isActive
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            SizedBox(
              width: 88,
              child: AppEllipsisText(
                amountText,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: amountColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
