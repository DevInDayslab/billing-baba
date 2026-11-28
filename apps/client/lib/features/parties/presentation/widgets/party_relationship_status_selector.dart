import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/models/party_relationship_status.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_relationship_status_dot_row.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_status_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tappable status dot — opens a menu to pick Good / Risky / Regular.
class PartyRelationshipStatusSelector extends ConsumerWidget {
  const PartyRelationshipStatusSelector({
    required this.party,
    this.dotSize = 8,
    super.key,
  });

  final PartyModel party;
  final double dotSize;

  static const List<PartyRelationshipStatus> _editableStatuses = [
    PartyRelationshipStatus.good,
    PartyRelationshipStatus.risky,
    PartyRelationshipStatus.regular,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final displayStatus = party.displayRelationshipStatus;

    if (!party.isActive) {
      return Tooltip(
        message: displayStatus.label,
        child: PartyStatusDot(status: displayStatus, size: dotSize),
      );
    }

    return PopupMenuButton<PartyRelationshipStatus>(
      tooltip: PartyRelationshipStatusDotRow.tooltipMessage(
        party.relationshipStatus,
      ),
      padding: EdgeInsets.zero,
      offset: const Offset(-8, 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      onSelected: (status) => _apply(context, ref, status),
      itemBuilder: (context) {
        return _editableStatuses.map((status) {
          final selected = party.relationshipStatus == status;
          return PopupMenuItem<PartyRelationshipStatus>(
            value: status,
            height: 40,
            child: Row(
              children: [
                PartyStatusDot(status: status, size: 10),
                const SizedBox(width: 10),
                Text(
                  status.label,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (selected) ...[
                  const Spacer(),
                  const Icon(
                    Icons.check,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ],
              ],
            ),
          );
        }).toList();
      },
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: PartyStatusDot(
          status: party.relationshipStatus,
          size: dotSize,
        ),
      ),
    );
  }

  Future<void> _apply(
    BuildContext context,
    WidgetRef ref,
    PartyRelationshipStatus status,
  ) async {
    if (status == party.relationshipStatus) return;

    try {
      await ref
          .read(partyListProvider.notifier)
          .updateRelationshipStatus(party.id, status);
    } on PartyOfflineException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Status saved offline. It will sync when you are back online.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on Object {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update party status. Try again.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

/// Resolves [partyId] from the picker list and shows [PartyRelationshipStatusSelector].
class PartyRelationshipStatusSelectorById extends ConsumerWidget {
  const PartyRelationshipStatusSelectorById({
    required this.partyId,
    this.dotSize = 8,
    super.key,
  });

  final String partyId;
  final double dotSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final party =
        ref
            .watch(partyPickerListProvider)
            .value
            ?.where((p) => p.id == partyId)
            .firstOrNull ??
        ref
            .watch(partiesListProvider)
            .where((p) => p.id == partyId)
            .firstOrNull;
    if (party == null) {
      return const SizedBox.shrink();
    }
    return PartyRelationshipStatusSelector(party: party, dotSize: dotSize);
  }
}
