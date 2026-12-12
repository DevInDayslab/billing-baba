import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/bulk_item_row_draft.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_column_filters.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_columns.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update/bulk_update_style.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';

const _rowHeight = 48.0;
const _headerHeight = 40.0;
const _checkboxColumnWidth = 40.0;
const _indexColumnWidth = 44.0;
const _cellPadding = 6.0;

/// Below this width the name column narrows so other columns stay reachable.
const _compactWidth = 700.0;
const _compactNameWidth = 150.0;

/// Editable grid: checkbox, number and item name stay pinned on the left while
/// [columns] scroll sideways.
class BulkUpdateGrid extends StatefulWidget {
  const BulkUpdateGrid({
    required this.columns,
    required this.items,
    required this.drafts,
    required this.selectedIds,
    required this.allSelected,
    required this.rowKeyOf,
    required this.columnFilters,
    required this.onColumnFilterChanged,
    required this.onToggleAll,
    required this.onToggleItem,
    required this.onDraftChanged,
    super.key,
  });

  final List<BulkUpdateColumn> columns;
  final List<InventoryItem> items;
  final Map<String, BulkItemRowDraft> drafts;
  final Set<String> selectedIds;
  final bool allSelected;

  /// Changes when a row's fields must be rebuilt from its draft.
  final String Function(String id) rowKeyOf;
  final Map<String, BulkColumnFilter> columnFilters;
  final void Function(String key, BulkColumnFilter? filter)
  onColumnFilterChanged;
  final VoidCallback onToggleAll;
  final ValueChanged<String> onToggleItem;
  final ValueChanged<String> onDraftChanged;

  @override
  State<BulkUpdateGrid> createState() => _BulkUpdateGridState();
}

class _BulkUpdateGridState extends State<BulkUpdateGrid> {
  final _horizontal = ScrollController();

  // The pinned and scrolling rows are two lists kept at the same offset.
  final _pinnedRows = ScrollController();
  final _scrollingRows = ScrollController();

  @override
  void initState() {
    super.initState();
    _pinnedRows.addListener(() => _follow(_pinnedRows, _scrollingRows));
    _scrollingRows.addListener(() => _follow(_scrollingRows, _pinnedRows));
  }

  void _follow(ScrollController leader, ScrollController follower) {
    if (!leader.hasClients || !follower.hasClients) return;
    if (follower.offset != leader.offset) follower.jumpTo(leader.offset);
  }

  @override
  void dispose() {
    _horizontal.dispose();
    _pinnedRows.dispose();
    _scrollingRows.dispose();
    super.dispose();
  }

  Color _rowColor(int index) {
    if (widget.selectedIds.contains(widget.items[index].id)) {
      return bulkUpdateSelectedRow;
    }
    return index.isOdd ? bulkUpdateRowStripe : AppColors.surface;
  }

  Widget _checkbox(bool value, VoidCallback onChanged) => Checkbox(
    value: value,
    onChanged: (_) => onChanged(),
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    activeColor: AppColors.primary,
  );

  Widget _cell(double width, Widget child) => SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: _cellPadding),
      child: Align(alignment: Alignment.centerLeft, child: child),
    ),
  );

  Widget _headerCell(BulkUpdateColumn column, double width) => _cell(
    width,
    Row(
      children: [
        Flexible(
          child: Text(
            column.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: bulkUpdateHeaderLabelStyle,
          ),
        ),
        const SizedBox(width: 2),
        BulkColumnFilterButton(
          column: column,
          current: widget.columnFilters[column.key],
          options: column.filterOptions?.call(widget.drafts.values) ?? const [],
          onChanged: (filter) =>
              widget.onColumnFilterChanged(column.key, filter),
        ),
      ],
    ),
  );

  Widget _header(List<Widget> cells) => Container(
    height: _headerHeight + 1,
    decoration: const BoxDecoration(
      color: bulkUpdateHeaderBg,
      border: Border(bottom: BorderSide(color: bulkUpdateBorder)),
    ),
    child: Row(children: cells),
  );

  Widget _rows(
    ScrollController controller,
    List<Widget> Function(int index) cells,
  ) => ListView.builder(
    controller: controller,
    physics: const ClampingScrollPhysics(),
    itemExtent: _rowHeight + 1,
    // Room for the horizontal scrollbar below the last row.
    padding: const EdgeInsets.only(bottom: 14),
    itemCount: widget.items.length,
    itemBuilder: (context, index) => Container(
      key: ValueKey(widget.rowKeyOf(widget.items[index].id)),
      decoration: BoxDecoration(
        color: _rowColor(index),
        border: const Border(bottom: BorderSide(color: bulkUpdateBorder)),
      ),
      child: Row(children: cells(index)),
    ),
  );

  Widget _editor(BulkUpdateColumn column, double width, int index) {
    final id = widget.items[index].id;
    return _cell(
      width,
      Builder(
        builder: (context) => column.build(
          context,
          widget.drafts[id]!,
          () => widget.onDraftChanged(id),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final nameWidth = constraints.maxWidth < _compactWidth
            ? _compactNameWidth
            : bulkUpdateNameColumn.width;
        final pinnedWidth =
            _checkboxColumnWidth + _indexColumnWidth + nameWidth;
        final columnsWidth = widget.columns.fold(
          0.0,
          (sum, column) => sum + column.width,
        );

        final pinned = SizedBox(
          width: pinnedWidth,
          child: Column(
            children: [
              _header([
                _cell(
                  _checkboxColumnWidth,
                  _checkbox(widget.allSelected, widget.onToggleAll),
                ),
                _cell(
                  _indexColumnWidth,
                  Text('#', style: bulkUpdateHeaderLabelStyle),
                ),
                _headerCell(bulkUpdateNameColumn, nameWidth),
              ]),
              Expanded(
                child: _rows(_pinnedRows, (index) {
                  final id = widget.items[index].id;
                  return [
                    _cell(
                      _checkboxColumnWidth,
                      _checkbox(
                        widget.selectedIds.contains(id),
                        () => widget.onToggleItem(id),
                      ),
                    ),
                    _cell(
                      _indexColumnWidth,
                      Text(
                        '${index + 1}',
                        style: bulkUpdateFieldTextStyle.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    _editor(bulkUpdateNameColumn, nameWidth, index),
                  ];
                }),
              ),
            ],
          ),
        );

        final scrolling = Expanded(
          child: LayoutBuilder(
            builder: (context, area) {
              final width = columnsWidth < area.maxWidth
                  ? area.maxWidth
                  : columnsWidth;
              return Scrollbar(
                controller: _horizontal,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _horizontal,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: width,
                    height: area.maxHeight,
                    child: Column(
                      children: [
                        _header([
                          for (final column in widget.columns)
                            _headerCell(column, column.width),
                        ]),
                        Expanded(
                          child: _rows(
                            _scrollingRows,
                            (index) => [
                              for (final column in widget.columns)
                                _editor(column, column.width, index),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );

        return Stack(
          children: [
            // Built-in scrollbars would sit mid-grid or scroll out of view, so
            // one vertical bar is drawn at the grid's right edge instead.
            ScrollConfiguration(
              behavior: ScrollConfiguration.of(
                context,
              ).copyWith(scrollbars: false),
              child: Scrollbar(
                controller: _pinnedRows,
                notificationPredicate: (notification) =>
                    notification.metrics.axis == Axis.vertical,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    pinned,
                    const VerticalDivider(width: 1, color: bulkUpdateBorder),
                    scrolling,
                  ],
                ),
              ),
            ),
            if (widget.items.isEmpty)
              Positioned.fill(
                top: _headerHeight + 1,
                child: IgnorePointer(
                  child: Center(
                    child: Text(
                      'No matching items',
                      style: InventoryStyles.emptyStateStyle.copyWith(
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
