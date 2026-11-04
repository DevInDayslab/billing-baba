import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';

export 'inventory_list_row_menu.dart';

/// Header row height when column separators span the full header area.
const inventoryListHeaderHeight = 44.0;

/// Shorter header variant for compact list panels (e.g. parties).
const inventoryListHeaderCompactHeight = 30.0;

/// Nudge right-aligned quantity header text right (fraction of label area width).
const inventoryListQtyHeaderLabelShiftFraction = 0.2;

/// Nudge the item-list filter icon right (fraction of primary header column width).
const inventoryListItemFilterShiftFraction = 0.2;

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
                  _HeaderCell(column: column, labelStyle: labelStyle),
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
    super.key,
  });

  final List<int> flexValues;
  final List<Widget> children;
  final List<double?>? fixedWidths;
  final List<bool>? alignEnds;
  final Widget trailing;
  final bool showColumnSeparators;
  final int? dividerAfterColumnIndex;
  final EdgeInsets cellVerticalPadding;

  Alignment _cellAlignment(int index) {
    final alignEnd =
        (alignEnds != null && index < alignEnds!.length) && alignEnds![index];
    return alignEnd ? Alignment.centerRight : Alignment.centerLeft;
  }

  Widget _columnChild({
    required int index,
    required Widget child,
  }) {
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
                    dividerAfterColumnIndex == i - 1))
              const SizedBox(width: AppSpacing.xs),
            _columnChild(
              index: i,
              child: _wrapColumnChild(
                index: i,
                child: Align(
                  alignment: _cellAlignment(i),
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
                child: Align(
                  alignment: _cellAlignment(i),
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
  });

  final InventoryListColumn column;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final label = _SortableHeaderContent(
      column: column,
      alignEnd: column.alignEnd,
      labelStyle: labelStyle,
    );

    final trailing = column.trailing;
    if (trailing != null) {
      return Row(
        children: [
          Expanded(child: _sortableTapTarget(column: column, child: label)),
          const SizedBox(width: 4),
          trailing,
        ],
      );
    }

    if (column.alignEnd) {
      if (column.leading != null) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            column.leading!,
            const SizedBox(width: 4),
            Flexible(
              child: _sortableTapTarget(column: column, child: label),
            ),
          ],
        );
      }

      if (!column.sortable || column.onSort == null) {
        return label;
      }

      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: column.onSort,
          behavior: HitTestBehavior.opaque,
          child: label,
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
      return LayoutBuilder(
        builder: (context, constraints) {
          final sortWidth = inventoryListQtySortIconWidth;
          final labelShift =
              constraints.maxWidth * column.headerLabelShiftFraction;

          final titleAndSort = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              label,
              SizedBox(
                width: sortWidth,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: sortIcon,
                ),
              ),
            ],
          );

          if (labelShift <= 0) {
            return Align(
              alignment: Alignment.centerRight,
              widthFactor: 1,
              child: titleAndSort,
            );
          }

          return Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: Transform.translate(
              offset: Offset(labelShift, 0),
              child: titleAndSort,
            ),
          );
        },
      );
    }

    if (alignEnd) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final labelShift =
              constraints.maxWidth * column.headerLabelShiftFraction;
          final aligned = Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            child: label,
          );
          if (labelShift <= 0) return aligned;
          return Transform.translate(
            offset: Offset(labelShift, 0),
            child: aligned,
          );
        },
      );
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
