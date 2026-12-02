import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/models/party_model.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks which group (and optional subgroup) [party] should move to.
///
/// Returns the group name to store on the party (the subgroup when one is
/// picked, otherwise the parent group), or null when cancelled.
Future<String?> showChangePartyGroupDialog(
  BuildContext context, {
  required PartyModel party,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ChangePartyGroupDialog(party: party),
  );
}

class _ChangePartyGroupDialog extends ConsumerStatefulWidget {
  const _ChangePartyGroupDialog({required this.party});

  final PartyModel party;

  @override
  ConsumerState<_ChangePartyGroupDialog> createState() =>
      _ChangePartyGroupDialogState();
}

class _ChangePartyGroupDialogState
    extends ConsumerState<_ChangePartyGroupDialog> {
  String _parent = '';
  String _subgroup = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    final registry = ref.read(partyGroupsProvider);
    final current = widget.party.partyGroup.trim();
    final parent = parentPartyGroupName(registry, current);
    if (parent != null && parent.isNotEmpty) {
      _parent = parent;
      _subgroup = current;
    } else if (partyGroupByName(registry, current) != null) {
      _parent = partyGroupByName(registry, current)!.name;
    }
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(partyGroupsProvider);
    final rootNames = [for (final e in rootPartyGroups(registry)) e.name];
    final subgroupNames = _parent.isEmpty
        ? const <String>[]
        : [for (final e in subgroupsOf(registry, _parent)) e.name];

    return AlertDialog(
      title: const Text('Change Group'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Move "${widget.party.name}" to:'),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<String>(
              initialValue: rootNames.contains(_parent) ? _parent : null,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Party Group *',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final name in rootNames)
                  DropdownMenuItem(value: name, child: Text(name)),
              ],
              onChanged: (value) => setState(() {
                _parent = value ?? '';
                _subgroup = '';
                _error = null;
              }),
            ),
            if (subgroupNames.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                key: ValueKey(_parent),
                initialValue: subgroupNames.contains(_subgroup)
                    ? _subgroup
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Subgroup (optional)',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final name in subgroupNames)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (value) => setState(() => _subgroup = value ?? ''),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error!,
                  style: const TextStyle(fontSize: 12, color: AppColors.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_parent.isEmpty) {
              setState(() => _error = 'Select a party group');
              return;
            }
            Navigator.of(context).pop(
              resolveStoredPartyGroupName(
                parentName: _parent,
                subgroupName: _subgroup,
                entries: registry,
              ),
            );
          },
          child: const Text('Move'),
        ),
      ],
    );
  }
}
