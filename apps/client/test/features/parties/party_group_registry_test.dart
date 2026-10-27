import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/models/party_group_summary.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const registry = [
    PartyGroupEntry(name: 'Delhi'),
    PartyGroupEntry(name: 'West Delhi', parentName: 'Delhi'),
    PartyGroupEntry(name: 'North Delhi', parentName: 'Delhi'),
    PartyGroupEntry(name: 'Retail'),
  ];

  test('parsePartyGroupRegistry supports legacy string lists', () {
    final parsed = parsePartyGroupRegistry(['Retail', 'Wholesale']);
    expect(parsed.map((e) => e.name), ['Retail', 'Wholesale']);
  });

  test('partyMatchesGroupSelection aggregates parent groups', () {
    const parties = [
      PartyModel(
        id: '1',
        name: 'A',
        phone: '9000000001',
        partyGroup: 'West Delhi',
        balance: 100,
      ),
      PartyModel(
        id: '2',
        name: 'B',
        phone: '9000000002',
        partyGroup: 'North Delhi',
        balance: -40,
      ),
      PartyModel(
        id: '3',
        name: 'C',
        phone: '9000000003',
        partyGroup: 'Retail',
      ),
    ];

    expect(
      partyMatchesGroupSelection('West Delhi', 'West Delhi', registry),
      isTrue,
    );
    expect(partyMatchesGroupSelection('West Delhi', 'Delhi', registry), isTrue);
    expect(partyMatchesGroupSelection('Retail', 'Delhi', registry), isFalse);

    final delhiSummary = PartyGroupSummary.fromGroup(
      'Delhi',
      parties,
      registry: registry,
    );
    expect(delhiSummary.partyCount, 2);
    expect(delhiSummary.netBalance, 60);
  });

  test('formatPartyGroupSelectionLabel shows parent path', () {
    expect(
      formatPartyGroupSelectionLabel(registry, 'West Delhi'),
      'Delhi / West Delhi',
    );
    expect(formatPartyGroupSelectionLabel(registry, 'Retail'), 'Retail');
  });
}
