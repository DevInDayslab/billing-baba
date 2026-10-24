import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/models/party_relationship_status.dart';
import 'package:flutter/material.dart';

Color partyRelationshipStatusColor(PartyRelationshipStatus status) {
  return switch (status) {
    PartyRelationshipStatus.good => const Color(0xFF2E7D32),
    PartyRelationshipStatus.risky => const Color(0xFFC62828),
    PartyRelationshipStatus.regular => const Color(0xFF1565C0),
    PartyRelationshipStatus.inactive => const Color(0xFF757575),
  };
}

/// Small colored dot for party relationship status.
class PartyStatusDot extends StatelessWidget {
  const PartyStatusDot({
    required this.status,
    this.size = 8,
    super.key,
  });

  factory PartyStatusDot.forParty(PartyModel party, {double size = 8}) {
    return PartyStatusDot(
      status: party.displayRelationshipStatus,
      size: size,
    );
  }

  final PartyRelationshipStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: partyRelationshipStatusColor(status),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Colored tag for party relationship status (good / risky / regular / inactive).
class PartyStatusChip extends StatelessWidget {
  const PartyStatusChip({
    required this.status,
    this.compact = false,
    super.key,
  });

  factory PartyStatusChip.forParty(PartyModel party, {bool compact = false}) {
    return PartyStatusChip(
      status: party.displayRelationshipStatus,
      compact: compact,
    );
  }

  final PartyRelationshipStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final foreground = partyRelationshipStatusColor(status);
    final background = switch (status) {
      PartyRelationshipStatus.good => const Color(0xFFE8F5E9),
      PartyRelationshipStatus.risky => const Color(0xFFFFEBEE),
      PartyRelationshipStatus.regular => const Color(0xFFE3F2FD),
      PartyRelationshipStatus.inactive => const Color(0xFFF5F5F5),
    };

    final fontSize = compact ? 10.0 : 12.0;
    final horizontal = compact ? 6.0 : 8.0;
    final vertical = compact ? 2.0 : 3.0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: horizontal, vertical: vertical),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: foreground,
          height: 1.1,
        ),
      ),
    );
  }
}
