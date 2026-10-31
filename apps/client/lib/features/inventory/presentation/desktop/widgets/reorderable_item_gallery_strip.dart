import 'package:billing_baba/core/platform/app_platform.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Horizontal wrap of thumbnails that can be reordered via drag-and-drop.
class ReorderableItemGalleryStrip extends StatelessWidget {
  const ReorderableItemGalleryStrip({
    required this.itemCount,
    required this.itemBuilder,
    required this.onReorder,
    this.trailing,
    super.key,
  });

  final int itemCount;
  final Widget Function(
    BuildContext context,
    int index, {
    required bool showPrimaryBadge,
  })
  itemBuilder;
  final void Function(int oldIndex, int newIndex) onReorder;
  final Widget? trailing;

  static void reorderList<T>(List<T> list, int oldIndex, int newIndex) {
    if (oldIndex == newIndex) return;
    if (oldIndex < 0 ||
        newIndex < 0 ||
        oldIndex >= list.length ||
        newIndex >= list.length) {
      return;
    }
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var index = 0; index < itemCount; index++)
          _ReorderableGallerySlot(
            index: index,
            onReorder: onReorder,
            child: itemBuilder(
              context,
              index,
              showPrimaryBadge: index == 0,
            ),
          ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _ReorderableGallerySlot extends StatelessWidget {
  const _ReorderableGallerySlot({
    required this.index,
    required this.onReorder,
    required this.child,
  });

  final int index;
  final void Function(int oldIndex, int newIndex) onReorder;
  final Widget child;

  static bool get _useLongPressDrag => AppPlatform.current.isMobile;

  @override
  Widget build(BuildContext context) {
    final feedback = Material(
      color: Colors.transparent,
      elevation: 6,
      borderRadius: AppRadius.smBorder,
      clipBehavior: Clip.antiAlias,
      child: Opacity(opacity: 0.92, child: child),
    );
    final childWhenDragging = Opacity(opacity: 0.35, child: child);

    final draggableChild = _useLongPressDrag
        ? LongPressDraggable<int>(
            data: index,
            feedback: feedback,
            childWhenDragging: childWhenDragging,
            child: child,
          )
        : Draggable<int>(
            data: index,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: feedback,
            childWhenDragging: childWhenDragging,
            child: MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: child,
            ),
          );

    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != index,
      onAcceptWithDetails: (details) =>
          onReorder(details.data, index),
      builder: (context, candidateData, rejectedData) {
        final highlighted = candidateData.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: highlighted
              ? BoxDecoration(
                  borderRadius: AppRadius.smBorder,
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.85),
                    width: 2,
                  ),
                )
              : null,
          child: draggableChild,
        );
      },
    );
  }
}
