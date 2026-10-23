import 'package:billing_baba/features/parties/models/party_relationship_status.dart';
import 'package:billing_baba/features/parties/presentation/widgets/party_status_chip.dart';
import 'package:flutter/material.dart';

/// Four status dots (good / risky / regular / inactive) with hover tooltips.
class PartyRelationshipStatusDotRow extends StatelessWidget {
  const PartyRelationshipStatusDotRow({
    required this.selected,
    required this.onSelected,
    this.dotSize = 10,
    this.enabled = true,
    super.key,
  });

  final PartyRelationshipStatus selected;
  final ValueChanged<PartyRelationshipStatus> onSelected;
  final double dotSize;
  final bool enabled;

  static const List<PartyRelationshipStatus> allStatuses = [
    PartyRelationshipStatus.good,
    PartyRelationshipStatus.risky,
    PartyRelationshipStatus.regular,
    PartyRelationshipStatus.inactive,
  ];

  static String tooltipMessage(PartyRelationshipStatus status) {
    return switch (status) {
      PartyRelationshipStatus.good =>
        'Good — reliable party; payments and dealings are trustworthy.',
      PartyRelationshipStatus.risky =>
        'Risky — watch credit and follow-ups; higher payment risk.',
      PartyRelationshipStatus.regular =>
        'Regular — standard party with no special flag.',
      PartyRelationshipStatus.inactive =>
        'Inactive — hidden from billing lists; transactions are kept.',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < allStatuses.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          _StatusDotButton(
            status: allStatuses[i],
            selected: selected == allStatuses[i],
            dotSize: dotSize,
            enabled: enabled,
            onTap: () => onSelected(allStatuses[i]),
          ),
        ],
      ],
    );
  }
}

class _StatusDotButton extends StatelessWidget {
  const _StatusDotButton({
    required this.status,
    required this.selected,
    required this.dotSize,
    required this.enabled,
    required this.onTap,
  });

  final PartyRelationshipStatus status;
  final bool selected;
  final double dotSize;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = partyRelationshipStatusColor(status);

    return Tooltip(
      message: PartyRelationshipStatusDotRow.tooltipMessage(status),
      waitDuration: const Duration(milliseconds: 200),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? color : Colors.transparent,
                  width: 2,
                ),
              ),
              child: PartyStatusDot(status: status, size: dotSize),
            ),
          ),
        ),
      ),
    );
  }
}
