import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/utils/party_group_names.dart';

List<PartyGroupEntry> parsePartyGroupRegistry(dynamic decoded) {
  if (decoded is! List) return [];
  final entries = <PartyGroupEntry>[];
  for (final item in decoded) {
    if (item is String) {
      final trimmed = item.trim();
      if (trimmed.isNotEmpty) {
        entries.add(PartyGroupEntry(name: trimmed));
      }
      continue;
    }
    if (item is Map) {
      final entry = PartyGroupEntry.fromJson(Map<String, dynamic>.from(item));
      if (entry.name.isNotEmpty) entries.add(entry);
    }
  }
  return mergePartyGroupEntries(entries);
}

List<PartyGroupEntry> mergePartyGroupEntries(
  Iterable<PartyGroupEntry> entries,
) {
  final byKey = <String, PartyGroupEntry>{};
  for (final entry in entries) {
    final trimmed = entry.name.trim();
    if (trimmed.isEmpty) continue;
    final key = trimmed.toLowerCase();
    final parent = entry.parentName?.trim();
    byKey.putIfAbsent(
      key,
      () => PartyGroupEntry(
        name: trimmed,
        parentName: parent == null || parent.isEmpty ? null : parent,
      ),
    );
  }

  final merged = byKey.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  return _normalizeParents(merged);
}

List<PartyGroupEntry> _normalizeParents(List<PartyGroupEntry> entries) {
  final names = {for (final e in entries) e.name.toLowerCase(): e.name};
  return [
    for (final entry in entries)
      if (entry.parentName == null)
        entry
      else if (names.containsKey(entry.parentName!.toLowerCase()))
        PartyGroupEntry(
          name: entry.name,
          parentName: names[entry.parentName!.toLowerCase()],
        )
      else
        PartyGroupEntry(name: entry.name),
  ];
}

bool partyGroupEntriesEqual(List<PartyGroupEntry> a, List<PartyGroupEntry> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].name != b[i].name || a[i].parentName != b[i].parentName) {
      return false;
    }
  }
  return true;
}

bool partyGroupEntryNameExists(List<PartyGroupEntry> entries, String name) {
  return partyGroupNameExists(
    entries.map((entry) => entry.name).toList(),
    name,
  );
}

List<PartyGroupEntry> rootPartyGroups(List<PartyGroupEntry> entries) {
  return entries.where((entry) => entry.parentName == null).toList();
}

List<PartyGroupEntry> subgroupsOf(
  List<PartyGroupEntry> entries,
  String parentName,
) {
  final key = parentName.trim().toLowerCase();
  return entries
      .where(
        (entry) => entry.parentName?.trim().toLowerCase() == key,
      )
      .toList();
}

bool partyGroupHasSubgroups(List<PartyGroupEntry> entries, String name) {
  return subgroupsOf(entries, name).isNotEmpty;
}

PartyGroupEntry? partyGroupByName(List<PartyGroupEntry> entries, String name) {
  final key = name.trim().toLowerCase();
  for (final entry in entries) {
    if (entry.name.toLowerCase() == key) return entry;
  }
  return null;
}

String? parentPartyGroupName(List<PartyGroupEntry> entries, String groupName) {
  return partyGroupByName(entries, groupName)?.parentName;
}

/// Names stored on parties for a given list selection (parent aggregates subgroups).
Set<String> partyGroupMemberNames(
  List<PartyGroupEntry> entries,
  String selectedName,
) {
  final trimmed = selectedName.trim();
  if (trimmed.isEmpty) return {};
  // A group includes its own parties plus those of every descendant subgroup.
  final names = <String>{trimmed};
  final queue = <String>[trimmed];
  final visited = <String>{trimmed.toLowerCase()};
  while (queue.isNotEmpty) {
    final current = queue.removeLast();
    for (final child in subgroupsOf(entries, current)) {
      if (!visited.add(child.name.toLowerCase())) continue;
      names.add(child.name);
      queue.add(child.name);
    }
  }
  return names;
}

bool partyMatchesGroupSelection(
  String partyGroup,
  String selectedGroup,
  List<PartyGroupEntry> entries,
) {
  final normalized = partyGroup.trim();
  if (normalized.isEmpty) return false;
  final members = partyGroupMemberNames(entries, selectedGroup);
  return members.contains(normalized);
}

String formatPartyGroupSelectionLabel(
  List<PartyGroupEntry> entries,
  String storedGroupName,
) {
  final trimmed = storedGroupName.trim();
  if (trimmed.isEmpty) return '';
  final parent = parentPartyGroupName(entries, trimmed);
  if (parent == null || parent.isEmpty) return trimmed;
  return '$parent / $trimmed';
}

/// Leaf group name to persist on a party from a parent + optional subgroup pick.
String resolveStoredPartyGroupName({
  required String parentName,
  String? subgroupName,
  required List<PartyGroupEntry> entries,
}) {
  final parent = parentName.trim();
  if (parent.isEmpty) return '';
  if (subgroupName != null && subgroupName.trim().isNotEmpty) {
    return subgroupName.trim();
  }
  return parent;
}

List<PartyGroupEntry> entriesFromPartyGroupNames(Iterable<String> names) {
  return mergePartyGroupEntries([
    for (final name in names) PartyGroupEntry(name: name.trim()),
  ]);
}

List<PartyGroupListRow> buildPartyGroupListRows(
  List<PartyGroupEntry> entries, {
  Set<String> expandedParentNames = const {},
}) {
  final rows = <PartyGroupListRow>[];
  final roots = rootPartyGroups(entries);
  for (final root in roots) {
    final children = subgroupsOf(entries, root.name);
    if (children.isEmpty) {
      rows.add(PartyGroupListRow(name: root.name, depth: 0));
      continue;
    }
    rows.add(
      PartyGroupListRow(
        name: root.name,
        depth: 0,
        isParentHeader: true,
        hasSubgroups: true,
      ),
    );
    final expanded = expandedParentNames.any(
      (parent) => parent.toLowerCase() == root.name.toLowerCase(),
    );
    if (!expanded) continue;
    for (final child in children) {
      rows.add(
        PartyGroupListRow(
          name: child.name,
          depth: 1,
          parentName: root.name,
        ),
      );
    }
  }
  return rows;
}

Set<String> parentGroupNamesWithSubgroups(List<PartyGroupEntry> entries) {
  return rootPartyGroups(entries)
      .where((root) => subgroupsOf(entries, root.name).isNotEmpty)
      .map((root) => root.name)
      .toSet();
}

class PartyGroupListRow {
  const PartyGroupListRow({
    required this.name,
    required this.depth,
    this.isParentHeader = false,
    this.hasSubgroups = false,
    this.parentName,
  });

  final String name;
  final int depth;
  final bool isParentHeader;
  final bool hasSubgroups;
  final String? parentName;
}
