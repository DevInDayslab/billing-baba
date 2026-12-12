import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:billing_baba/features/drive/presentation/drive_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// A centred icon and explanation, for empty and error states.
class DriveMessage extends StatelessWidget {
  const DriveMessage({
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    super.key,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: AppColors.textSecondary),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: AppSpacing.lg),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Widget driveIcon(DriveItem item, {double size = 20}) {
  if (item case DriveFolderItem(:final folder)) {
    return Icon(
      Icons.folder_rounded,
      size: size + 2,
      color: driveFolderColour(folder.color),
    );
  }
  final (icon, color) = switch (driveTypeOf((item as DriveFileItem).file)) {
    DriveType.pdf => (LucideIcons.fileText, AppColors.danger),
    DriveType.image => (LucideIcons.image, AppColors.success),
    DriveType.spreadsheet => (LucideIcons.fileSpreadsheet, AppColors.success),
    DriveType.document => (LucideIcons.fileText, AppColors.primary),
    DriveType.video => (LucideIcons.video, AppColors.warning),
    DriveType.audio => (LucideIcons.music, AppColors.warning),
    DriveType.folder ||
    DriveType.other => (LucideIcons.file, AppColors.textSecondary),
  };
  return Icon(icon, size: size, color: color);
}

/// Folders accept files and folders dragged onto them.
class DriveDropTarget extends StatelessWidget {
  const DriveDropTarget({
    required this.accepts,
    required this.onDrop,
    required this.child,
    super.key,
  });

  final bool Function(DriveItem dragged) accepts;

  /// Null turns the target off.
  final ValueChanged<DriveItem>? onDrop;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (onDrop == null) return child;
    return DragTarget<DriveItem>(
      onWillAcceptWithDetails: (d) => accepts(d.data),
      onAcceptWithDetails: (d) => onDrop!(d.data),
      builder: (_, candidates, _) => DecoratedBox(
        decoration: BoxDecoration(
          color: candidates.isEmpty ? null : AppColors.tabActiveTint,
          borderRadius: BorderRadius.circular(8),
        ),
        child: child,
      ),
    );
  }
}

/// The files and folders of one view, as a list or a grid.
class DriveItemsView extends StatelessWidget {
  const DriveItemsView({
    required this.items,
    required this.grid,
    required this.touch,
    required this.selected,
    required this.onTap,
    required this.onMenu,
    required this.sort,
    required this.ascending,
    this.onLongPress,
    this.onDrop,
    this.onSort,
    super.key,
  });

  final List<DriveItem> items;
  final bool grid;
  final bool touch;
  final Set<String> selected;
  final ValueChanged<DriveItem> onTap;
  final ValueChanged<DriveItem>? onLongPress;

  /// Right click or the three dots; [position] is where to open the menu.
  final void Function(DriveItem item, Offset? position) onMenu;

  /// Null turns dragging off.
  final void Function(DriveFolderItem target, DriveItem dragged)? onDrop;

  final DriveSort sort;
  final bool ascending;
  final ValueChanged<DriveSort>? onSort;

  Widget _interactive(DriveItem item, Widget child) {
    final body = Material(
      color: selected.contains(item.id)
          ? AppColors.tabActiveTint
          : Colors.transparent,
      child: InkWell(
        onTap: () => onTap(item),
        onLongPress: onLongPress == null ? null : () => onLongPress!(item),
        onSecondaryTapDown: (d) => onMenu(item, d.globalPosition),
        child: child,
      ),
    );
    if (onDrop == null) return body;
    final target = item is DriveFolderItem
        ? DriveDropTarget(
            accepts: (dragged) => dragged.id != item.id,
            onDrop: (dragged) => onDrop!(item, dragged),
            child: body,
          )
        : body;
    return Draggable<DriveItem>(
      data: item,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              driveIcon(item),
              const SizedBox(width: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(
                  selected.length > 1 && selected.contains(item.id)
                      ? '${selected.length} items'
                      : item.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
      child: target,
    );
  }

  Widget _menuButton(DriveItem item) => Builder(
    builder: (context) => IconButton(
      tooltip: item is DriveFolderItem ? 'Folder actions' : 'File actions',
      icon: const Icon(LucideIcons.ellipsisVertical, size: 18),
      onPressed: () {
        final box = context.findRenderObject()! as RenderBox;
        onMenu(item, box.localToGlobal(box.size.center(Offset.zero)));
      },
    ),
  );

  static String _date(DateTime d) => DateFormat('d MMM yyyy').format(d);

  @override
  Widget build(BuildContext context) {
    if (grid) return _grid();
    return Column(
      children: [
        if (!touch) _header(),
        Expanded(
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 80),
            itemCount: items.length,
            itemBuilder: (_, i) => _row(items[i]),
          ),
        ),
      ],
    );
  }

  Widget _header() {
    Widget label(String text, DriveSort value) => InkWell(
      onTap: onSort == null ? null : () => onSort!(value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            if (sort == value && onSort != null)
              Icon(
                ascending ? LucideIcons.arrowUp : LucideIcons.arrowDown,
                size: 14,
                color: AppColors.textSecondary,
              ),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: Row(
          children: [
            Expanded(child: label('Name', DriveSort.name)),
            SizedBox(width: 130, child: label('Modified', DriveSort.modified)),
            SizedBox(width: 100, child: label('Size', DriveSort.size)),
            const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }

  Widget _name(DriveItem item) => Row(
    children: [
      Flexible(
        child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      if (item.starred) ...[
        const SizedBox(width: AppSpacing.xs),
        const Icon(LucideIcons.star, size: 12, color: AppColors.warning),
      ],
    ],
  );

  Widget _row(DriveItem item) {
    const muted = TextStyle(color: AppColors.textSecondary, fontSize: 13);
    final size = item is DriveFolderItem && item.size == 0
        ? '—'
        : formatDriveBytes(item.size);
    return _interactive(
      item,
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            driveIcon(item),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: touch
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _name(item),
                        Text('$size · ${_date(item.updatedAt)}', style: muted),
                      ],
                    )
                  : _name(item),
            ),
            if (!touch) ...[
              SizedBox(
                width: 130,
                child: Text(_date(item.updatedAt), style: muted),
              ),
              SizedBox(width: 100, child: Text(size, style: muted)),
            ],
            _menuButton(item),
          ],
        ),
      ),
    );
  }

  Widget _grid() => GridView.builder(
    physics: const AlwaysScrollableScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      AppSpacing.md,
      AppSpacing.md,
      80,
    ),
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 220,
      mainAxisExtent: 132,
      crossAxisSpacing: AppSpacing.md,
      mainAxisSpacing: AppSpacing.md,
    ),
    itemCount: items.length,
    itemBuilder: (_, i) {
      final item = items[i];
      return Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: AppColors.surface,
        child: _interactive(
          item,
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Column(
              children: [
                Expanded(child: Center(child: driveIcon(item, size: 44))),
                Row(
                  children: [
                    Expanded(child: _name(item)),
                    _menuButton(item),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
