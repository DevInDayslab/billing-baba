import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/parties_selection_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/models/party_group_summary.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

List<PartyModel> _allPartiesOrEmpty(AsyncValue<List<PartyModel>> async) {
  return async.maybeWhen(
    data: (parties) => parties,
    orElse: () => const <PartyModel>[],
  );
}

/// True while party group names are syncing for the first time.
final partyGroupsPageLoadingProvider = Provider<bool>((ref) {
  return !ref.watch(partyGroupsStorageReadyProvider);
});

/// True while party members for the selected group are still loading.
final partyGroupMembersLoadingProvider = Provider<bool>((ref) {
  final partiesAsync = ref.watch(allPartiesListProvider);
  return partiesAsync.isLoading;
});

final partyGroupSummariesProvider = Provider<List<PartyGroupSummary>>((ref) {
  final registry = ref.watch(partyGroupsProvider);
  final parties = _allPartiesOrEmpty(ref.watch(allPartiesListProvider));
  final search = ref.watch(partyGroupSearchQueryProvider).trim().toLowerCase();
  final expandedParents = ref.watch(expandedPartyGroupParentsProvider);
  final expandedForList = search.isEmpty
      ? expandedParents
      : parentGroupNamesWithSubgroups(registry);

  final summaries = <PartyGroupSummary>[];
  final seen = <String>{};
  for (final row in buildPartyGroupListRows(
    registry,
    expandedParentNames: expandedForList,
  )) {
    final key = row.name.trim().toLowerCase();
    if (key.isEmpty || !seen.add(key)) continue;
    final summary = PartyGroupSummary.fromGroup(
      row.name,
      parties,
      registry: registry,
    );
    summaries.add(
      PartyGroupSummary(
        name: summary.name,
        partyCount: summary.partyCount,
        totalReceivable: summary.totalReceivable,
        totalPayable: summary.totalPayable,
        netBalance: summary.netBalance,
        listDepth: row.depth,
        isParentHeader: row.isParentHeader,
        hasSubgroups: row.hasSubgroups,
      ),
    );
  }

  if (search.isEmpty) return summaries;

  final parentNamesToShow = <String>{};
  for (final summary in summaries) {
    if (!summary.name.toLowerCase().contains(search)) continue;
    final parent = partyGroupByName(registry, summary.name)?.parentName;
    if (parent != null) parentNamesToShow.add(parent);
  }

  return summaries
      .where(
        (summary) =>
            summary.name.toLowerCase().contains(search) ||
            (summary.isParentHeader &&
                parentNamesToShow.contains(summary.name)),
      )
      .toList();
});

final partiesInSelectedGroupProvider = Provider<List<PartyModel>>((ref) {
  final selectedGroup = ref.watch(selectedPartyGroupProvider);
  if (selectedGroup == null) return const [];

  final registry = ref.watch(partyGroupsProvider);
  final parties = _allPartiesOrEmpty(ref.watch(allPartiesListProvider));
  final members =
      parties
          .where(
            (party) => partyMatchesGroupSelection(
              party.partyGroup,
              selectedGroup,
              registry,
            ),
          )
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return members;
});

final selectedPartyGroupSummaryProvider = Provider<PartyGroupSummary?>((ref) {
  final selectedGroup = ref.watch(selectedPartyGroupProvider);
  if (selectedGroup == null) return null;

  final registry = ref.watch(partyGroupsProvider);
  final parties = _allPartiesOrEmpty(ref.watch(allPartiesListProvider));
  return PartyGroupSummary.fromGroup(
    selectedGroup,
    parties,
    registry: registry,
  );
});
