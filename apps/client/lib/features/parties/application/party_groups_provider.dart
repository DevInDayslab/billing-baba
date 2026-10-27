import 'dart:async';

import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final partyGroupsProvider =
    NotifierProvider<PartyGroups, List<PartyGroupEntry>>(PartyGroups.new);

/// Set to `true` after party group names finish their first sync.
final partyGroupsStorageReadyProvider =
    NotifierProvider<PartyGroupsStorageReady, bool>(
      PartyGroupsStorageReady.new,
    );

class PartyGroupsStorageReady extends Notifier<bool> {
  @override
  bool build() => false;

  void markReady() => state = true;

  void reset() => state = false;
}

class PartyGroups extends Notifier<List<PartyGroupEntry>> {
  String? _activeBusinessId;
  var _synced = false;

  @override
  List<PartyGroupEntry> build() {
    ref.keepAlive();

    ref.listen(
      businessProfileProvider.select((profile) => profile.asData?.value.id),
      (previous, next) {
        if (next == null || next.isEmpty || next == previous) return;
        if (previous == null) {
          unawaited(_sync(next));
          return;
        }
        unawaited(_switchBusiness(next));
      },
    );

    ref.listen(partyListProvider, (previous, next) {
      if (_activeBusinessId == null) return;
      next.whenData((_) => unawaited(_mergeFromDiscoverySource()));
    });

    scheduleMicrotask(() {
      final businessId = ref.read(
        businessProfileProvider.select((profile) => profile.asData?.value.id),
      );
      if (businessId != null && businessId.isNotEmpty) {
        unawaited(_sync(businessId));
      }
    });

    return const [];
  }

  /// Re-runs discovery — used by the Groups page on open/refresh.
  Future<void> sync() async {
    final businessId = ref.read(
      businessProfileProvider.select((profile) => profile.asData?.value.id),
    );
    if (businessId == null || businessId.isEmpty) return;
    if (_synced && _activeBusinessId == businessId) {
      await _mergeFromDiscoverySource();
      return;
    }
    await _sync(businessId);
  }

  Future<void> _switchBusiness(String businessId) async {
    _activeBusinessId = businessId;
    _synced = false;
    state = const [];
    ref.read(partyGroupsStorageReadyProvider.notifier).reset();
    await _sync(businessId);
  }

  Future<void> _sync(String businessId) async {
    if (!ref.mounted) return;

    _activeBusinessId = businessId;

    try {
      final service = await ref.read(partyServiceProvider.future);
      if (!ref.mounted) return;

      final stored = await service.readPartyGroupRegistry();
      if (!ref.mounted) return;

      final parties = await service.loadPartiesForGroupDiscovery();
      if (!ref.mounted) return;

      _applyMergedEntries([
        ...stored,
        ...state,
        ..._entriesFromParties(parties),
      ]);
    } on Object {
      // Keep in-memory state; groups can still be added manually.
    } finally {
      _synced = true;
      if (ref.mounted) {
        ref.read(partyGroupsStorageReadyProvider.notifier).markReady();
      }
    }
  }

  Future<void> _mergeFromDiscoverySource() async {
    if (!ref.mounted || _activeBusinessId == null) return;

    try {
      final service = await ref.read(partyServiceProvider.future);
      if (!ref.mounted) return;

      final parties = await service.loadPartiesForGroupDiscovery();
      if (!ref.mounted) return;

      _applyMergedEntries([...state, ..._entriesFromParties(parties)]);
    } on Object {
      // Ignore merge errors; in-memory groups remain.
    }
  }

  Iterable<PartyGroupEntry> _entriesFromParties(List<PartyModel> parties) sync* {
    for (final party in parties) {
      final group = party.partyGroup.trim();
      if (group.isNotEmpty) yield PartyGroupEntry(name: group);
    }
  }

  void _applyMergedEntries(Iterable<PartyGroupEntry> entries) {
    final next = mergePartyGroupEntries(entries);
    if (partyGroupEntriesEqual(next, state)) return;
    state = next;
    if (_synced) {
      unawaited(_persist());
    }
  }

  bool addGroup(String name, {String? parentName}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    if (partyGroupEntryNameExists(state, trimmed)) return false;

    final parent = parentName?.trim();
    if (parent != null && parent.isNotEmpty) {
      if (partyGroupByName(state, parent) == null) return false;
    }

    state = mergePartyGroupEntries([
      ...state,
      PartyGroupEntry(
        name: trimmed,
        parentName: parent == null || parent.isEmpty ? null : parent,
      ),
    ]);
    unawaited(_persist());
    return true;
  }

  bool renameGroup(String oldName, String newName) {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || trimmed == oldName) return false;
    if (partyGroupEntryNameExists(
      [
        for (final group in state)
          if (group.name != oldName) group,
      ],
      trimmed,
    )) {
      return false;
    }

    state = [
      for (final group in state)
        if (group.name == oldName)
          group.copyWith(name: trimmed)
        else if (group.parentName == oldName)
          group.copyWith(parentName: trimmed)
        else
          group,
    ];
    ref.read(partyListProvider.notifier).renamePartyGroup(oldName, trimmed);
    unawaited(_persist());
    return true;
  }

  bool deleteGroup(String name) {
    if (partyGroupByName(state, name) == null) return false;

    final toRemove = <String>{name};
    for (final subgroup in subgroupsOf(state, name)) {
      toRemove.add(subgroup.name);
    }

    state = state
        .where((group) => !toRemove.contains(group.name))
        .toList();
    for (final removed in toRemove) {
      ref.read(partyListProvider.notifier).clearPartyGroup(removed);
    }
    unawaited(_persist());
    return true;
  }

  bool containsSelectableName(String name) {
    final entry = partyGroupByName(state, name);
    if (entry == null) return false;
    if (entry.parentName != null) return true;
    return !partyGroupHasSubgroups(state, name);
  }

  Future<void> _persist() async {
    if (!ref.mounted) return;
    try {
      final service = await ref.read(partyServiceProvider.future);
      final entries = mergePartyGroupEntries(state);
      if (!partyGroupEntriesEqual(entries, state)) {
        state = entries;
      }
      await service.savePartyGroupRegistry(entries);
    } on Object {
      // Ignore persistence errors; groups remain in memory.
    }
  }
}
