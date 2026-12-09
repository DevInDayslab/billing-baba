import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the parties of a deleted group go. [groupName] is the stored group
/// name (a subgroup when one was picked); empty means "no group".
class DeletePartyGroupDestination {
  const DeletePartyGroupDestination(this.groupName);

  final String groupName;
}

/// Asks where the [partyCount] parties of [groupName] (and its subgroups)
/// should move before the group is deleted. Returns null when cancelled.
Future<DeletePartyGroupDestination?> showDeletePartyGroupDialog(
  BuildContext context, {
  required String groupName,
  required int partyCount,
}) {
  return showDialog<DeletePartyGroupDestination>(
    context: context,
    builder: (_) =>
        _DeletePartyGroupDialog(groupName: groupName, partyCount: partyCount),
  );
}

class _DeletePartyGroupDialog extends ConsumerStatefulWidget {
  const _DeletePartyGroupDialog({
    required this.groupName,
    required this.partyCount,
  });

  final String groupName;
  final int partyCount;

  @override
  ConsumerState<_DeletePartyGroupDialog> createState() =>
      _DeletePartyGroupDialogState();
}

class _DeletePartyGroupDialogState
    extends ConsumerState<_DeletePartyGroupDialog> {
  static const _noGroup = '\u0000none';

  String? _parent;
  String _subgroup = '';
  String? _error;

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(partyGroupsProvider);
    final hasSubgroups = partyGroupHasSubgroups(registry, widget.groupName);
    final removed = partyGroupMemberNames(
      registry,
      widget.groupName,
    ).map((n) => n.toLowerCase()).toSet();

    final rootNames = [
      for (final e in rootPartyGroups(registry))
        if (!removed.contains(e.name.toLowerCase())) e.name,
    ];
    final subgroupNames = _parent == null || _parent == _noGroup
        ? const <String>[]
        : [
            for (final e in subgroupsOf(registry, _parent!))
              if (!removed.contains(e.name.toLowerCase())) e.name,
          ];

    final description = widget.partyCount == 0
        ? 'Delete "${widget.groupName}"'
              '${hasSubgroups ? ' and its subgroups' : ''}? '
              'It has no parties.'
        : '"${widget.groupName}"${hasSubgroups ? ' and its subgroups have' : ' has'} '
              '${widget.partyCount} '
              '${widget.partyCount == 1 ? 'party' : 'parties'}. '
              'Choose where to move them before deleting.';

    return AlertDialog(
      title: const Text('Delete Party Group'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(description),
            if (widget.partyCount > 0) ...[
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                initialValue: _parent,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Move parties to *',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(
                    value: _noGroup,
                    child: Text('No group'),
                  ),
                  for (final name in rootNames)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (value) => setState(() {
                  _parent = value;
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
            if (widget.partyCount == 0) {
              Navigator.of(context).pop(const DeletePartyGroupDestination(''));
              return;
            }
            final parent = _parent;
            if (parent == null) {
              setState(() => _error = 'Select where to move the parties');
              return;
            }
            Navigator.of(context).pop(
              DeletePartyGroupDestination(
                parent == _noGroup
                    ? ''
                    : resolveStoredPartyGroupName(
                        parentName: parent,
                        subgroupName: _subgroup,
                        entries: registry,
                      ),
              ),
            );
          },
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          child: Text(widget.partyCount == 0 ? 'Delete' : 'Move & Delete'),
        ),
      ],
    );
  }
}
