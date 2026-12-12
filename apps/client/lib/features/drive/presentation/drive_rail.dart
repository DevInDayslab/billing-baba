import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/drive/domain/drive_library.dart';
import 'package:billing_baba/features/drive/domain/drive_models.dart';
import 'package:billing_baba/features/drive/presentation/drive_items_view.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const driveViews = [
  (view: DriveView.myDrive, label: 'My Drive', icon: LucideIcons.hardDrive),
  (view: DriveView.recent, label: 'Recent', icon: LucideIcons.clock),
  (view: DriveView.starred, label: 'Starred', icon: LucideIcons.star),
  (view: DriveView.trash, label: 'Trash', icon: LucideIcons.trash2),
];

/// The desktop column on the left: New, the views and the storage bar.
class DriveRail extends StatelessWidget {
  const DriveRail({
    required this.view,
    required this.onView,
    required this.newButton,
    required this.usage,
    required this.collapsed,
    required this.onToggle,
    this.onDropToRoot,
    super.key,
  });

  final DriveView view;

  /// Narrowed to icons to give the files more room.
  final bool collapsed;
  final VoidCallback onToggle;
  final ValueChanged<DriveView> onView;
  final Widget? newButton;
  final DriveUsage? usage;
  final ValueChanged<DriveItem>? onDropToRoot;

  Widget _toggle() => IconButton(
    tooltip: collapsed ? 'Show sidebar' : 'Hide sidebar',
    icon: Icon(
      collapsed ? LucideIcons.chevronRight : LucideIcons.chevronLeft,
      size: 18,
    ),
    onPressed: onToggle,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: collapsed ? 64 : 220,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.divider)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.all(
                collapsed ? AppSpacing.sm : AppSpacing.md,
              ),
              child: collapsed
                  ? Column(
                      children: [
                        _toggle(),
                        const SizedBox(height: AppSpacing.sm),
                        ?newButton,
                      ],
                    )
                  : Row(
                      children: [
                        newButton ?? const SizedBox.shrink(),
                        const Spacer(),
                        _toggle(),
                      ],
                    ),
            ),
            for (final entry in driveViews)
              DriveDropTarget(
                accepts: (_) => true,
                onDrop: entry.view == DriveView.myDrive ? onDropToRoot : null,
                child: collapsed
                    ? IconButton(
                        key: ValueKey('drive-view-${entry.view.name}'),
                        tooltip: entry.label,
                        isSelected: view == entry.view,
                        color: view == entry.view ? AppColors.primary : null,
                        icon: Icon(entry.icon, size: 18),
                        onPressed: () => onView(entry.view),
                      )
                    : ListTile(
                        key: ValueKey('drive-view-${entry.view.name}'),
                        dense: true,
                        selected: view == entry.view,
                        selectedTileColor: AppColors.tabActiveTint,
                        leading: Icon(entry.icon, size: 18),
                        title: Text(entry.label),
                        onTap: () => onView(entry.view),
                      ),
              ),
            const Spacer(),
            if (usage != null && !collapsed)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: DriveUsageBar(usage: usage!),
              ),
          ],
        ),
      ),
    );
  }
}

class DriveUsageBar extends StatelessWidget {
  const DriveUsageBar({required this.usage, super.key});

  final DriveUsage usage;

  @override
  Widget build(BuildContext context) {
    final color = usage.nearLimit ? AppColors.warning : AppColors.primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: usage.fraction,
            minHeight: 6,
            color: color,
            backgroundColor: AppColors.divider,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(usage.label, style: const TextStyle(fontSize: 12)),
        if (usage.nearLimit)
          const Padding(
            padding: EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'Almost full. Delete files and empty Trash.',
              style: TextStyle(color: AppColors.warning, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
