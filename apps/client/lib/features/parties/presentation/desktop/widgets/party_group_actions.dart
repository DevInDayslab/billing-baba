import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:billing_baba/features/parties/application/parties_providers.dart';
import 'package:billing_baba/features/parties/application/party_groups_provider.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/parties/presentation/desktop/widgets/delete_party_group_dialog.dart';
import 'package:billing_baba/features/parties/utils/party_group_registry.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/text_input_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _GroupContextAction { edit, delete }

/// Right-click actions (rename / delete) for a group in the Groups list.
abstract final class PartyGroupActions {
  static Future<void> showContextMenu(
    BuildContext context,
    WidgetRef ref, {
    required String groupName,
    required Offset globalPosition,
  }) async {
    ref.read(selectedPartyGroupProvider.notifier).selected = groupName;

    // The desktop shell scales the UI (FittedBox), so convert the screen-space
    // pointer position into the navigator overlay's own coordinate space.
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final localPosition = overlay.globalToLocal(globalPosition);
    final action = await showMenu<_GroupContextAction>(
      context: context,
      position: RelativeRect.fromRect(
        localPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      color: AppColors.surface,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: const BorderSide(color: inventoryCardBorder),
      ),
      items: const [
        PopupMenuItem(
          value: _GroupContextAction.edit,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 10),
              Text('Edit'),
            ],
          ),
        ),
        PopupMenuItem(
          value: _GroupContextAction.delete,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 18, color: AppColors.error),
              SizedBox(width: 10),
              Text('Delete', style: TextStyle(color: AppColors.error)),
            ],
          ),
        ),
      ],
    );
    if (action == null || !context.mounted) return;

    switch (action) {
      case _GroupContextAction.edit:
        await rename(context, ref, groupName);
      case _GroupContextAction.delete:
        await delete(context, ref, groupName);
    }
  }

  /// Ids of parties stored under [groupName] or any of its subgroups.
  static Future<List<String>> _partyIdsIn(
    WidgetRef ref,
    String groupName, {
    required bool includeSubgroups,
  }) async {
    final registry = ref.read(partyGroupsProvider);
    final names = includeSubgroups
        ? partyGroupMemberNames(registry, groupName)
        : {groupName};
    final parties = await ref.read(allPartiesListProvider.future);
    return [
      for (final party in parties)
        if (names.contains(party.partyGroup.trim())) party.id,
    ];
  }

  /// Saves [groupName] on each party. Returns how many could not be saved.
  static Future<int> _persist(
    WidgetRef ref,
    List<String> partyIds,
    String groupName,
  ) async {
    var failed = 0;
    for (final id in partyIds) {
      try {
        await ref
            .read(partyListProvider.notifier)
            .updatePartyGroup(id, groupName);
      } on PartyOfflineException {
        // Queued locally; it will sync when back online.
      } on Object {
        failed++;
      }
    }
    return failed;
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  static Future<void> rename(
    BuildContext context,
    WidgetRef ref,
    String currentName,
  ) async {
    final newName = await showTextInputDialog(
      context,
      title: 'Rename Party Group',
      hint: 'Group name',
      initialValue: currentName,
      textCapitalization: TextCapitalization.words,
      decoration: buildSaleFieldDecoration(hint: 'Group name'),
      textStyle: saleFieldTextStyle,
    );
    if (newName == null || !context.mounted) return;
    final trimmed = newName.trim();
    if (trimmed == currentName) return;

    // Collect before renaming: the registry rename also patches parties.
    final ids = await _partyIdsIn(ref, currentName, includeSubgroups: false);
    final renamed = ref
        .read(partyGroupsProvider.notifier)
        .renameGroup(currentName, trimmed);
    if (!renamed) {
      if (context.mounted) {
        _toast(context, 'Could not rename. "$trimmed" may already exist.');
      }
      return;
    }
    if (ref.read(selectedPartyGroupProvider) == currentName) {
      ref.read(selectedPartyGroupProvider.notifier).selected = trimmed;
    }

    final failed = await _persist(ref, ids, trimmed);
    if (context.mounted && failed > 0) {
      _toast(
        context,
        'Renamed, but $failed ${failed == 1 ? 'party' : 'parties'} could not be saved.',
      );
    }
  }

  static Future<void> delete(
    BuildContext context,
    WidgetRef ref,
    String groupName,
  ) async {
    final ids = await _partyIdsIn(ref, groupName, includeSubgroups: true);
    if (!context.mounted) return;

    final destination = await showDeletePartyGroupDialog(
      context,
      groupName: groupName,
      partyCount: ids.length,
    );
    if (destination == null || !context.mounted) return;

    final registry = ref.read(partyGroupsProvider);
    final removedNames = partyGroupMemberNames(registry, groupName);
    final selected = ref.read(selectedPartyGroupProvider);

    // Move parties first so group discovery can't re-create the deleted group
    // from parties that still point at it.
    final failed = await _persist(ref, ids, destination.groupName);
    ref.read(partyGroupsProvider.notifier).deleteGroup(groupName);
    if (selected != null && removedNames.contains(selected)) {
      ref.read(selectedPartyGroupProvider.notifier).selected =
          destination.groupName.isEmpty ? null : destination.groupName;
    }
    if (!context.mounted) return;
    if (failed > 0) {
      _toast(
        context,
        'Deleted, but $failed ${failed == 1 ? 'party' : 'parties'} could not be moved.',
      );
    } else if (ids.isNotEmpty) {
      final target = destination.groupName.isEmpty
          ? 'no group'
          : '"${destination.groupName}"';
      _toast(
        context,
        'Deleted "$groupName". Moved ${ids.length} ${ids.length == 1 ? 'party' : 'parties'} to $target.',
      );
    }
  }
}
