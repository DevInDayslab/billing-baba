/// Operator-facing party classification (good / risky / regular).
/// [inactive] is shown when the party is deactivated ([PartyModel.isActive]).
enum PartyRelationshipStatus {
  good,
  risky,
  regular,
  inactive;

  String get label => switch (this) {
    PartyRelationshipStatus.good => 'Good',
    PartyRelationshipStatus.risky => 'Risky',
    PartyRelationshipStatus.regular => 'Regular',
    PartyRelationshipStatus.inactive => 'Inactive',
  };

  String get apiValue => switch (this) {
    PartyRelationshipStatus.good => 'good',
    PartyRelationshipStatus.risky => 'risky',
    PartyRelationshipStatus.regular => 'regular',
    PartyRelationshipStatus.inactive => 'regular',
  };

  static PartyRelationshipStatus fromApi(String? value) {
    return switch (value?.trim().toLowerCase()) {
      'good' => PartyRelationshipStatus.good,
      'risky' => PartyRelationshipStatus.risky,
      'regular' => PartyRelationshipStatus.regular,
      _ => PartyRelationshipStatus.regular,
    };
  }

  static PartyRelationshipStatus forParty({
    required bool isActive,
    required PartyRelationshipStatus stored,
  }) {
    if (!isActive) return PartyRelationshipStatus.inactive;
    return stored;
  }
}
