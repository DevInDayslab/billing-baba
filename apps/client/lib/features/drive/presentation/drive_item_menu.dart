import 'package:billing_baba/features/drive/application/drive_actions.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

({IconData icon, String label}) driveActionInfo(
  DriveAction action, {
  required bool starred,
}) => switch (action) {
  DriveAction.open => (icon: LucideIcons.externalLink, label: 'Open'),
  DriveAction.preview => (icon: LucideIcons.eye, label: 'Preview'),
  DriveAction.rename => (icon: LucideIcons.pencil, label: 'Rename'),
  DriveAction.move => (icon: LucideIcons.folderInput, label: 'Move to…'),
  DriveAction.copy => (icon: LucideIcons.copy, label: 'Make a copy'),
  DriveAction.star => (
    icon: starred ? LucideIcons.starOff : LucideIcons.star,
    label: starred ? 'Remove from Starred' : 'Add to Starred',
  ),
  DriveAction.colour => (icon: LucideIcons.palette, label: 'Change colour'),
  DriveAction.download => (icon: LucideIcons.download, label: 'Download'),
  DriveAction.share => (icon: LucideIcons.share2, label: 'Share'),
  DriveAction.details => (icon: LucideIcons.info, label: 'Details'),
  DriveAction.trash => (icon: LucideIcons.trash2, label: 'Move to Trash'),
  DriveAction.restore => (icon: LucideIcons.rotateCcw, label: 'Restore'),
  DriveAction.deleteForever => (
    icon: LucideIcons.trash,
    label: 'Delete forever',
  ),
};

/// Whether the whole selection is already starred (so the action removes it).
bool allStarred(List<DriveItem> selection) =>
    selection.isNotEmpty && selection.every((i) => i.starred);

/// A right-click menu at [position], or a bottom sheet on touch screens.
Future<DriveAction?> showDriveMenu(
  BuildContext context, {
  required List<DriveAction> actions,
  required bool starred,
  required bool touch,
  Offset? position,
}) {
  if (actions.isEmpty) return Future.value();
  Widget row(DriveAction action) {
    final info = driveActionInfo(action, starred: starred);
    return Row(
      children: [
        Icon(info.icon, size: 18),
        const SizedBox(width: 12),
        Text(info.label),
      ],
    );
  }

  if (touch || position == null) {
    return showModalBottomSheet<DriveAction>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final action in actions)
              ListTile(
                title: row(action),
                onTap: () => Navigator.pop(ctx, action),
              ),
          ],
        ),
      ),
    );
  }
  // [position] is measured from the screen, but the menu is placed inside the
  // navigator, which sits below the app's header and beside its sidebar.
  final overlay =
      Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  return showMenu<DriveAction>(
    context: context,
    position: RelativeRect.fromRect(
      overlay.globalToLocal(position) & Size.zero,
      Offset.zero & overlay.size,
    ),
    items: [
      for (final action in actions)
        PopupMenuItem(value: action, child: row(action)),
    ],
  );
}
