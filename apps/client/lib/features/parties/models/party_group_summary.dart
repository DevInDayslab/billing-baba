import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';

class PartyGroupSummary {
  const PartyGroupSummary({
    required this.name,
    required this.partyCount,
    required this.totalReceivable,
    required this.totalPayable,
    required this.netBalance,
    this.listDepth = 0,
    this.isParentHeader = false,
    this.hasSubgroups = false,
  });

  factory PartyGroupSummary.fromGroup(
    String groupName,
    List<PartyModel> parties, {
    List<PartyGroupEntry> registry = const [],
  }) {
    final members = parties.where((party) {
      if (registry.isEmpty) {
        return party.partyGroup.trim() == groupName;
      }
      return partyMatchesGroupSelection(
        party.partyGroup,
        groupName,
        registry,
      );
    }).toList();

    var totalReceivable = 0.0;
    var totalPayable = 0.0;
    for (final party in members) {
      if (party.hasReceivable) {
        totalReceivable += party.balance;
      } else if (party.hasPayable) {
        totalPayable += party.balance.abs();
      }
    }

    return PartyGroupSummary(
      name: groupName,
      partyCount: members.length,
      totalReceivable: totalReceivable,
      totalPayable: totalPayable,
      netBalance: totalReceivable - totalPayable,
      listDepth: 0,
      isParentHeader: false,
    );
  }

  final String name;
  final int listDepth;
  final bool isParentHeader;
  final bool hasSubgroups;
  final int partyCount;
  final double totalReceivable;
  final double totalPayable;
  final double netBalance;
}
