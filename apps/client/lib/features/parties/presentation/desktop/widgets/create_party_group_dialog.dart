import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/application/parties_selection_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CreatePartyGroupResult {
  const CreatePartyGroupResult({
    required this.name,
    this.parentName,
  });

  final String name;
  final String? parentName;
}

/// Create a top-level party group or a subgroup under an existing root.
Future<CreatePartyGroupResult?> showCreatePartyGroupDialog(
  BuildContext context,
  WidgetRef ref, {
  String? initialParentName,
  bool initialAsSubgroup = false,
}) {
  return showDialog<CreatePartyGroupResult>(
    context: context,
    builder: (context) => _CreatePartyGroupDialog(
      initialParentName: initialParentName,
      initialAsSubgroup: initialAsSubgroup,
    ),
  );
}

class _CreatePartyGroupDialog extends ConsumerStatefulWidget {
  const _CreatePartyGroupDialog({
    this.initialParentName,
    this.initialAsSubgroup = false,
  });

  final String? initialParentName;
  final bool initialAsSubgroup;

  @override
  ConsumerState<_CreatePartyGroupDialog> createState() =>
      _CreatePartyGroupDialogState();
}

class _CreatePartyGroupDialogState
    extends ConsumerState<_CreatePartyGroupDialog> {
  late final TextEditingController _nameController;
  var _asSubgroup = false;
  String _parentName = '';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _asSubgroup = widget.initialAsSubgroup;
    final parent = widget.initialParentName?.trim() ?? '';
    _parentName = parent;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    final parent = _asSubgroup ? _parentName.trim() : '';
    if (_asSubgroup && parent.isEmpty) return;

    Navigator.of(context).pop(
      CreatePartyGroupResult(
        name: name,
        parentName: parent.isEmpty ? null : parent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(partyGroupsProvider);
    final roots = rootPartyGroups(entries);
    final rootNames = roots.map((entry) => entry.name).toList();

    if (_asSubgroup && _parentName.isEmpty && rootNames.isNotEmpty) {
      _parentName = rootNames.first;
    }

    return AlertDialog(
      title: const Text('New Party Group'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Top-level group')),
                ButtonSegment(value: true, label: Text('Subgroup')),
              ],
              selected: {_asSubgroup},
              onSelectionChanged: (selection) {
                setState(() => _asSubgroup = selection.first);
              },
            ),
            const SizedBox(height: AppSpacing.md),
            if (_asSubgroup) ...[
              Text(
                'Parent group',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              if (rootNames.isEmpty)
                const Text(
                  'Create a top-level group first, then add subgroups under it.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                )
              else
                SaleGenericSelectDropdown(
                  value: _parentName.isEmpty ? rootNames.first : _parentName,
                  options: rootNames,
                  hintText: 'Select parent',
                  onSelected: (value) => setState(() => _parentName = value),
                ),
              const SizedBox(height: AppSpacing.md),
            ],
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: buildSaleFieldDecoration(
                hint: _asSubgroup ? 'Subgroup name' : 'Group name',
              ),
              style: saleFieldTextStyle,
              autofocus: true,
              onSubmitted: (_) => _submit(),
            ),
            if (_asSubgroup)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  'Example: parent Delhi → subgroups West Delhi, North Delhi.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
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
          onPressed: _submit,
          child: const Text('Add'),
        ),
      ],
    );
  }
}

/// Returns the created group name when successful.
Future<String?> createPartyGroupFromDialog(
  BuildContext context,
  WidgetRef ref, {
  String? initialParentName,
  bool initialAsSubgroup = false,
}) async {
  final result = await showCreatePartyGroupDialog(
    context,
    ref,
    initialParentName: initialParentName,
    initialAsSubgroup: initialAsSubgroup,
  );
  if (result == null || !context.mounted) return null;

  final added = ref
      .read(partyGroupsProvider.notifier)
      .addGroup(
        result.name,
        parentName: result.parentName,
      );
  if (added && result.parentName != null) {
    ref
        .read(expandedPartyGroupParentsProvider.notifier)
        .expand(result.parentName!);
  }

  if (!added && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.parentName == null
              ? 'Group "${result.name}" already exists'
              : 'Could not add subgroup "${result.name}"',
        ),
      ),
    );
    return null;
  }
  return result.name;
}
