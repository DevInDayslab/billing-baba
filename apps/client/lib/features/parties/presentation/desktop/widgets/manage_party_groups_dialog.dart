import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/application/parties_selection_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/models/party_group_entry.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/text_input_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showManagePartyGroupsDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => const ManagePartyGroupsDialog(),
  );
}

class ManagePartyGroupsDialog extends ConsumerStatefulWidget {
  const ManagePartyGroupsDialog({super.key});

  @override
  ConsumerState<ManagePartyGroupsDialog> createState() =>
      _ManagePartyGroupsDialogState();
}

class _ManagePartyGroupsDialogState
    extends ConsumerState<ManagePartyGroupsDialog> {
  Future<void> _addRootGroup() async {
    final name = await showTextInputDialog(
      context,
      title: 'New Party Group',
      hint: 'Group name',
      confirmLabel: 'Add',
      textCapitalization: TextCapitalization.words,
      decoration: buildSaleFieldDecoration(hint: 'Group name'),
      textStyle: saleFieldTextStyle,
    );
    if (name == null || !mounted) return;

    final added = ref.read(partyGroupsProvider.notifier).addGroup(name);
    if (!added && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Group "$name" already exists')),
      );
    }
  }

  Future<void> _addSubgroup(String parentName) async {
    final name = await showTextInputDialog(
      context,
      title: 'New Subgroup',
      hint: 'Subgroup name',
      confirmLabel: 'Add',
      textCapitalization: TextCapitalization.words,
      decoration: buildSaleFieldDecoration(hint: 'Subgroup name'),
      textStyle: saleFieldTextStyle,
    );
    if (name == null || !mounted) return;

    final added = ref
        .read(partyGroupsProvider.notifier)
        .addGroup(name, parentName: parentName);
    if (!added && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add subgroup "$name"')),
      );
    }
  }

  Future<void> _renameGroup(String currentName) async {
    final newName = await showTextInputDialog(
      context,
      title: 'Rename Party Group',
      hint: 'Group name',
      initialValue: currentName,
      textCapitalization: TextCapitalization.words,
      decoration: buildSaleFieldDecoration(hint: 'Group name'),
      textStyle: saleFieldTextStyle,
    );
    if (newName == null || !mounted) return;

    final renamed = ref
        .read(partyGroupsProvider.notifier)
        .renameGroup(currentName, newName);
    if (!renamed && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not rename group')),
      );
      return;
    }

    final trimmed = newName.trim();
    if (ref.read(selectedPartyGroupProvider) == currentName) {
      ref.read(selectedPartyGroupProvider.notifier).selected = trimmed;
    }
  }

  Future<void> _deleteGroup(String name) async {
    final hasChildren = partyGroupHasSubgroups(
      ref.read(partyGroupsProvider),
      name,
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Party Group'),
        content: Text(
          hasChildren
              ? 'Delete "$name" and its subgroups? Parties in those groups will be ungrouped.'
              : 'Delete "$name"? Parties in this group will be ungrouped.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    ref.read(partyGroupsProvider.notifier).deleteGroup(name);
  }

  List<_ManageGroupRow> _buildRows(List<PartyGroupEntry> entries) {
    final rows = <_ManageGroupRow>[];
    for (final root in rootPartyGroups(entries)) {
      rows.add(_ManageGroupRow(entry: root, depth: 0));
      for (final child in subgroupsOf(entries, root.name)) {
        rows.add(_ManageGroupRow(entry: child, depth: 1));
      }
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(partyGroupsProvider);
    final rows = _buildRows(entries);

    return AlertDialog(
      title: const Text('Manage Party Groups'),
      content: SizedBox(
        width: 420,
        child: rows.isEmpty
            ? const Text(
                'No party groups yet.',
                style: TextStyle(color: AppColors.textSecondary),
              )
            : SizedBox(
                height: 320,
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    final group = row.entry;
                    final isRoot = group.parentName == null;
                    return ListTile(
                      contentPadding: EdgeInsets.only(left: row.depth * 16.0),
                      leading: Icon(
                        isRoot && partyGroupHasSubgroups(entries, group.name)
                            ? Icons.folder_outlined
                            : Icons.groups_outlined,
                        size: 20,
                        color: AppColors.textSecondary,
                      ),
                      title: Text(
                        group.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color:
                              isRoot &&
                                  partyGroupHasSubgroups(entries, group.name)
                              ? AppColors.textSecondary
                              : AppColors.textPrimary,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isRoot)
                            IconButton(
                              onPressed: () => _addSubgroup(group.name),
                              icon: const Icon(Icons.add, size: 20),
                              tooltip: 'Add subgroup',
                              color: AppColors.primary,
                            ),
                          IconButton(
                            onPressed: () => _renameGroup(group.name),
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            tooltip: 'Rename',
                            color: AppColors.primary,
                          ),
                          IconButton(
                            onPressed: () => _deleteGroup(group.name),
                            icon: const Icon(Icons.delete_outline, size: 20),
                            tooltip: 'Delete',
                            color: AppColors.error,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        FilledButton.icon(
          onPressed: _addRootGroup,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add Group'),
        ),
      ],
    );
  }
}

class _ManageGroupRow {
  const _ManageGroupRow({required this.entry, required this.depth});

  final PartyGroupEntry entry;
  final int depth;
}
