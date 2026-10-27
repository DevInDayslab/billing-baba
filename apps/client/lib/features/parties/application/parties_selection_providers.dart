import 'package:billing_baba/features/parties/models/party_list_filter.dart';
import 'package:billing_baba/features/parties/models/party_type_filter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final selectedPartyIdProvider = NotifierProvider<SelectedPartyId, String?>(
  SelectedPartyId.new,
);

final partySearchQueryProvider = NotifierProvider<PartySearchQuery, String>(
  PartySearchQuery.new,
);

final partyListFilterProvider =
    NotifierProvider<PartyListFilterNotifier, PartyListFilter>(
      PartyListFilterNotifier.new,
    );

final partyTypeFilterProvider =
    NotifierProvider<PartyTypeFilterNotifier, PartyTypeFilter>(
      PartyTypeFilterNotifier.new,
    );

class SelectedPartyId extends Notifier<String?> {
  @override
  String? build() => null;

  String? get selected => state;
  set selected(String? id) => state = id;
}

class PartySearchQuery extends Notifier<String> {
  @override
  String build() => '';

  String get query => state;
  set query(String value) => state = value;
}

class PartyListFilterNotifier extends Notifier<PartyListFilter> {
  @override
  PartyListFilter build() => PartyListFilter.all;

  PartyListFilter get filter => state;
  set filter(PartyListFilter value) => state = value;
}

class PartyTypeFilterNotifier extends Notifier<PartyTypeFilter> {
  @override
  PartyTypeFilter build() => PartyTypeFilter.all;

  PartyTypeFilter get filter => state;
  set filter(PartyTypeFilter value) => state = value;
}

class SelectedPartyGroup extends Notifier<String?> {
  @override
  String? build() => null;

  String? get selected => state;
  set selected(String? name) => state = name;
}

class PartyGroupSearchQuery extends Notifier<String> {
  @override
  String build() => '';

  String get query => state;
  set query(String value) => state = value;
}

final selectedPartyGroupProvider =
    NotifierProvider<SelectedPartyGroup, String?>(
      SelectedPartyGroup.new,
    );

final partyGroupSearchQueryProvider =
    NotifierProvider<PartyGroupSearchQuery, String>(
      PartyGroupSearchQuery.new,
    );

/// Parent group names whose subgroups are visible in the Groups list.
final expandedPartyGroupParentsProvider =
    NotifierProvider<ExpandedPartyGroupParents, Set<String>>(
      ExpandedPartyGroupParents.new,
    );

class ExpandedPartyGroupParents extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};

  bool isExpanded(String parentName) {
    final key = parentName.trim().toLowerCase();
    return state.any((name) => name.toLowerCase() == key);
  }

  void toggle(String parentName) {
    final trimmed = parentName.trim();
    if (trimmed.isEmpty) return;
    final key = trimmed.toLowerCase();
    final next = Set<String>.from(state);
    String? existing;
    for (final name in next) {
      if (name.toLowerCase() == key) {
        existing = name;
        break;
      }
    }
    if (existing != null) {
      next.remove(existing);
    } else {
      next.add(trimmed);
    }
    state = next;
  }

  void expand(String parentName) {
    final trimmed = parentName.trim();
    if (trimmed.isEmpty || isExpanded(trimmed)) return;
    state = {...state, trimmed};
  }
}
