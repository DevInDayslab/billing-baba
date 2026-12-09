import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';

export 'inventory_list_row_menu.dart';

/// Header row height when column separators span the full header area.
const inventoryListHeaderHeight = 44.0;

/// Shorter header variant for compact list panels (e.g. parties).
const inventoryListHeaderCompactHeight = 30.0;

/// Optional nudge for quantity header when not using [inventoryListCompactTrailingClusterReserve].
const inventoryListQtyHeaderLabelShiftFraction = 0.5;

/// Nudge the item-list filter icon right (fraction of primary header column width).
const inventoryListItemFilterShiftFraction = 0.5;

/// Compact filter trigger size in inventory list headers.
const inventoryListItemFilterIconWidth = 22.0;

const inventoryListItemFilterIconGap = 4.0;

/// Width of the primary (first flex) column in a compact list header row.
double inventoryListPrimaryHeaderColumnWidth(
  double rowWidth,
  List<InventoryListColumn> columns, {
  required bool showColumnSeparators,
  double trailingWidth = 0,
}) {
  if (columns.isEmpty || rowWidth <= 0) return 0;

  var fixedTotal = 0.0;
  var flexTotal = 0;
  for (final column in columns) {
    final width = column.fixedWidth;
    if (width != null) {
      fixedTotal += width;
    } else {
      flexTotal += column.flex;
    }
  }

  final columnGap = showColumnSeparators ? 0.0 : AppSpacing.xs;
  final gaps = columns.length > 1 ? (columns.length - 1) * columnGap : 0.0;
  final flexSpace = rowWidth - fixedTotal - gaps - trailingWidth;
  if (flexSpace <= 0) return 0;

  final first = columns.first;
  if (first.fixedWidth != null) return first.fixedWidth!;
  if (flexTotal == 0) return flexSpace;
  return flexSpace * first.flex / flexTotal;
}

class InventoryListHeader extends StatelessWidget {
  const InventoryListHeader({
    required this.columns,
    this.includeTrailingSpace = true,
    this.showColumnSeparators = true,
    this.dividerAfterColumnIndex,
    this.height = inventoryListHeaderHeight,
    this.labelStyle,
    this.itemListFilter,
    this.shrinkWrapColumnIndices = const {},
    super.key,
  });

  final List<InventoryListColumn> columns;
  final bool includeTrailingSpace;
  final bool showColumnSeparators;

  /// When [showColumnSeparators] is false, draws a vertical divider after the
  /// column at this index (e.g. `0` between the first and second columns).
  final int? dividerAfterColumnIndex;
  final double height;
  final TextStyle? labelStyle;

  /// Filter control painted above column cells so it stays visible and clickable
  /// when nudged toward the quantity column.
  final Widget? itemListFilter;

  /// Columns that use intrinsic width (hug content) instead of flex/fixed sizing.
  final Set<int> shrinkWrapColumnIndices;

  @override
  Widget build(BuildContext context) {
    final isCompact = height < inventoryListHeaderHeight;
    final trailingWidth = includeTrailingSpace
        ? inventoryListRowMenuTrailingWidth
        : 0.0;

    return Container(
      clipBehavior: Clip.none,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? AppSpacing.sm : AppSpacing.md,
        vertical: showColumnSeparators ? 0 : (isCompact ? 6 : 10),
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF5F5F5),
        border: Border(bottom: BorderSide(color: inventoryCardBorder)),
      ),
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final primaryWidth = inventoryListPrimaryHeaderColumnWidth(
              constraints.maxWidth,
              columns,
              showColumnSeparators: showColumnSeparators,
              trailingWidth: trailingWidth,
            );
            final filterIconShift = itemListFilter == null
                ? 0.0
                : primaryWidth * inventoryListItemFilterShiftFraction;
            final filterLeft = itemListFilter == null
                ? 0.0
                : primaryWidth -
                      inventoryListItemFilterIconWidth -
                      inventoryListItemFilterIconGap +
                      filterIconShift;

            final row = InventoryListRowLayout(
              flexValues: [for (final column in columns) column.flex],
              fixedWidths: [for (final column in columns) column.fixedWidth],
              alignEnds: [for (final column in columns) column.alignEnd],
              shrinkWrapColumnIndices: shrinkWrapColumnIndices,
              showColumnSeparators: showColumnSeparators,
              dividerAfterColumnIndex: showColumnSeparators
                  ? null
                  : dividerAfterColumnIndex,
              cellVerticalPadding: showColumnSeparators
                  ? const EdgeInsets.symmetric(vertical: 12)
                  : EdgeInsets.zero,
              trailing: includeTrailingSpace
                  ? const SizedBox(width: inventoryListRowMenuTrailingWidth)
                  : const SizedBox.shrink(),
              children: [
                for (final column in columns)
                  _HeaderCell(
                    column: column,
                    labelStyle: labelStyle,
                    horizontalShift:
                        primaryWidth * column.headerLabelShiftFraction,
                  ),
              ],
            );

            if (itemListFilter == null) {
              return row;
            }

            return Stack(
              clipBehavior: Clip.none,
              children: [
                row,
                Positioned(
                  left: filterLeft,
                  top: 0,
                  bottom: 0,
                  width: inventoryListItemFilterIconWidth,
                  child: Center(child: itemListFilter),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Row layout that mirrors [InventoryListHeader] column spacing so data rows
/// align without sub-pixel overflow.
class InventoryListRowLayout extends StatelessWidget {
  const InventoryListRowLayout({
    required this.flexValues,
    required this.children,
    this.fixedWidths,
    this.alignEnds,
    this.trailing = const SizedBox(width: inventoryListRowMenuTrailingWidth),
    this.showColumnSeparators = true,
    this.dividerAfterColumnIndex,
    this.cellVerticalPadding = EdgeInsets.zero,
    this.shrinkWrapColumnIndices = const {},
    super.key,
  });

  final List<int> flexValues;
  final List<Widget> children;
  final List<double?>? fixedWidths;
  final List<bool>? alignEnds;
  final Set<int> shrinkWrapColumnIndices;
  final Widget trailing;
  final bool showColumnSeparators;
  final int? dividerAfterColumnIndex;
  final EdgeInsets cellVerticalPadding;

  Alignment _cellAlignment(int index) {
    final alignEnd =
        (alignEnds != null && index < alignEnds!.length) && alignEnds![index];
    return alignEnd ? Alignment.centerRight : Alignment.centerLeft;
  }

  bool _isShrinkWrapColumn(int index) =>
      shrinkWrapColumnIndices.contains(index);

  Widget _columnChild({
    required int index,
    required Widget child,
  }) {
    if (_isShrinkWrapColumn(index)) {
      return child;
    }

    final fixedWidth = fixedWidths != null && index < fixedWidths!.length
        ? fixedWidths![index]
        : null;

    if (fixedWidth != null) {
      return SizedBox(width: fixedWidth, child: child);
    }

    return Expanded(
      flex: flexValues[index],
      child: child,
    );
  }

  Widget _alignCellChild({
    required int index,
    required Widget child,
  }) {
    // Shrink-wrapped cells still need [Align] for vertical centering in the
    // stretched row; omit widthFactor so width stays intrinsic.
    return Align(
      alignment: _cellAlignment(index),
      child: child,
    );
  }

  Widget _wrapColumnChild({
    required int index,
    required Widget child,
  }) {
    if (dividerAfterColumnIndex == index) {
      return DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            right: BorderSide(color: inventoryCardBorder),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(right: AppSpacing.sm),
          child: child,
        ),
      );
    }

    return child;
  }

  @override
  Widget build(BuildContext context) {
    assert(
      flexValues.length == children.length,
      'flexValues and children must have the same length',
    );

    if (!showColumnSeparators) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0 &&
                !(dividerAfterColumnIndex != null &&
                    dividerAfterColumnIndex == i - 1) &&
                !(_isShrinkWrapColumn(i - 1) || _isShrinkWrapColumn(i)))
              const SizedBox(width: AppSpacing.xs),
            _columnChild(
              index: i,
              child: _wrapColumnChild(
                index: i,
                child: _alignCellChild(
                  index: i,
                  child: children[i],
                ),
              ),
            ),
          ],
          trailing,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++)
          _columnChild(
            index: i,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: i < children.length - 1
                    ? const Border(
                        right: BorderSide(color: inventoryCardBorder),
                      )
                    : null,
              ),
              child: Padding(
                padding: cellVerticalPadding.add(
                  EdgeInsets.only(
                    left: i == 0 ? 0 : AppSpacing.sm,
                    right: i < children.length - 1 ? AppSpacing.sm : 0,
                  ),
                ),
                child: _alignCellChild(
                  index: i,
                  child: children[i],
                ),
              ),
            ),
          ),
        trailing,
      ],
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({
    required this.column,
    this.labelStyle,
    this.horizontalShift = 0,
  });

  final InventoryListColumn column;
  final TextStyle? labelStyle;
  final double horizontalShift;

  Widget _withHorizontalShift(Widget child) {
    if (horizontalShift <= 0) return child;
    return Padding(
      padding: EdgeInsets.only(left: horizontalShift),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = _SortableHeaderContent(
      column: column,
      alignEnd: column.alignEnd,
      labelStyle: labelStyle,
    );

    final trailing = column.trailing;
    if (trailing != null) {
      // Left-aligned columns keep the trailing control right next to the
      // label; right-aligned (numeric) columns push label + control to the end.
      final tappableLabel = _sortableTapTarget(column: column, child: label);
      return Row(
        mainAxisAlignment: column.alignEnd
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          Flexible(child: tappableLabel),
          const SizedBox(width: 4),
          trailing,
        ],
      );
    }

    if (column.alignEnd) {
      if (column.leading != null) {
        return _withHorizontalShift(
          SizedBox(
            width: double.infinity,
            child: Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xs),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    column.leading!,
                    const SizedBox(width: 4),
                    _sortableTapTarget(column: column, child: label),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      if (!column.sortable || column.onSort == null) {
        return _withHorizontalShift(label);
      }

      return _withHorizontalShift(
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: column.onSort,
            behavior: HitTestBehavior.opaque,
            child: label,
          ),
        ),
      );
    }

    final row = Row(
      children: [
        if (column.leading != null) ...[
          column.leading!,
          const SizedBox(width: 4),
        ],
        Expanded(child: label),
        if (column.showFilter) ...[
          const SizedBox(width: 4),
          Icon(
            Icons.filter_list,
            size: 14,
            color: Colors.grey.shade500,
          ),
        ],
      ],
    );

    return _sortableTapTarget(
      column: column,
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: row,
      ),
    );
  }

  Widget _sortableTapTarget({
    required InventoryListColumn column,
    required Widget child,
  }) {
    if (!column.sortable || column.onSort == null) {
      return child;
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: column.onSort,
        behavior: HitTestBehavior.opaque,
        child: child,
      ),
    );
  }
}

class _SortableHeaderContent extends StatelessWidget {
  const _SortableHeaderContent({
    required this.column,
    this.alignEnd = false,
    this.labelStyle,
  });

  final InventoryListColumn column;
  final bool alignEnd;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      column.label,
      textAlign: alignEnd ? TextAlign.right : TextAlign.left,
      style: labelStyle ?? InventoryStyles.listHeaderStyle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    final sortIcon = column.isSorted
        ? Icon(
            column.sortAscending ? Icons.arrow_upward : Icons.arrow_downward,
            size: 14,
            color: Colors.grey.shade500,
          )
        : null;

    if (alignEnd && column.sortable) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          label,
          SizedBox(
            width: inventoryListQtySortIconWidth,
            child: Align(
              alignment: Alignment.centerLeft,
              child: sortIcon,
            ),
          ),
        ],
      );
    }

    if (alignEnd) {
      return label;
    }

    final labelRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: label),
        if (sortIcon != null) ...[
          const SizedBox(width: 4),
          sortIcon,
        ],
      ],
    );

    return Align(
      alignment: Alignment.centerLeft,
      widthFactor: 1,
      child: labelRow,
    );
  }
}

class InventoryListColumn {
  const InventoryListColumn({
    required this.label,
    this.flex = 1,
    this.fixedWidth,
    this.showFilter = false,
    this.alignEnd = false,
    this.sortable = false,
    this.isSorted = false,
    this.sortAscending = true,
    this.onSort,
    this.leading,
    this.trailing,
    this.headerLabelShiftFraction = 0,
  });

  final String label;
  final int flex;

  /// When set, this column uses a fixed width instead of [flex].
  final double? fixedWidth;
  final bool showFilter;

  /// When true, data cells in this column are right-aligned. Headers are
  /// always left-aligned.
  final bool alignEnd;
  final bool sortable;
  final bool isSorted;
  final bool sortAscending;
  final VoidCallback? onSort;
  final Widget? leading;
  final Widget? trailing;

  /// Optional horizontal nudge for right-aligned headers (inventory quantity only).
  final double headerLabelShiftFraction;
}

class InventoryListEmptyState extends StatelessWidget {
  const InventoryListEmptyState({required this.message, super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Text(message, style: InventoryStyles.emptyStateStyle),
      ),
    );
  }
}
