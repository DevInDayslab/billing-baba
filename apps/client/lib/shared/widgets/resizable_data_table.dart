import 'dart:math' as math;

import 'package:billing_baba/core/theme/app_scroll_behavior.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

const _defaultMaxColumnWidth = 420.0;
const _gridBorderColor = Color(0xFFE0E0E0);
const _resizeGripWidth = 14.0;
const _headerHeight = 36.0;
const _rowHeight = 44.0;

/// Columns wider than the viewport by more than this scroll horizontally.
const _scrollThreshold = 0.5;

class ResizableDataColumn {
  const ResizableDataColumn({
    required this.header,
    required this.initialWidth,
    this.minWidth = 48,
    this.maxWidth = _defaultMaxColumnWidth,
    this.resizable = true,
    this.shrinkPriority = 5,
    this.persistenceKey,
  });

  final Widget header;
  final double initialWidth;
  final double minWidth;
  final double maxWidth;
  final bool resizable;

  /// Lower values shrink first when the table is squeezed to fit the viewport.
  final int shrinkPriority;

  /// Stable id for saving user-resized width across sessions.
  final String? persistenceKey;
}

class ResizableDataRow {
  const ResizableDataRow({
    required this.cells,
    this.backgroundColor,
    this.isSelected = false,
    this.onTap,
  });

  final List<Widget> cells;
  final Color? backgroundColor;
  final bool isSelected;
  final VoidCallback? onTap;
}

/// Excel-style table: drag a column's right border to resize only that column
/// (min/max clamped). Other columns keep their width; horizontal scroll when needed.
class ResizableDataTable extends StatefulWidget {
  const ResizableDataTable({
    required this.columns,
    required this.rows,
    this.headerBackgroundColor = const Color(0xFFF5F7FA),
    this.rowBorderColor = _gridBorderColor,
    this.shrinkToFit = false,
    this.expandToFill = true,
    this.columnWidthsByKey,
    this.onColumnWidthsChanged,
    super.key,
  });

  final List<ResizableDataColumn> columns;
  final List<ResizableDataRow> rows;
  final Color headerBackgroundColor;
  final Color rowBorderColor;

  /// User-saved widths keyed by [ResizableDataColumn.persistenceKey].
  final Map<String, double>? columnWidthsByKey;

  /// Called after the user finishes resizing a column (or double-tap max).
  final ValueChanged<Map<String, double>>? onColumnWidthsChanged;

  /// When true, proportionally narrows columns to fit the viewport instead of
  /// showing a horizontal scrollbar (until the user manually resizes a column).
  final bool shrinkToFit;

  /// When true, grows columns to use extra viewport width. When false, columns
  /// stay at their natural width (still shrink-to-fit when [shrinkToFit]).
  final bool expandToFill;

  @override
  State<ResizableDataTable> createState() => _ResizableDataTableState();
}

class _ResizableDataTableState extends State<ResizableDataTable> {
  late final ScrollController _horizontalScrollController;
  late List<double> _columnWidths;
  int? _activeResizeColumnIndex;
  bool _userManualLayout = false;
  bool _isResizing = false;

  @override
  void initState() {
    super.initState();
    _horizontalScrollController = ScrollController();
    _columnWidths = _resolveColumnWidths(widget);
    _userManualLayout = _hasPersistedWidths(widget);
  }

  @override
  void didUpdateWidget(covariant ResizableDataTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    final columnsChanged = !_columnsLayoutEquals(
      oldWidget.columns,
      widget.columns,
    );
    final widthsLoaded =
        oldWidget.columnWidthsByKey != widget.columnWidthsByKey &&
        (widget.columnWidthsByKey?.isNotEmpty ?? false);

    if (columnsChanged || widthsLoaded) {
      _columnWidths = _resolveColumnWidths(widget);
      _userManualLayout = _hasPersistedWidths(widget) || _userManualLayout;
    }
  }

  bool _columnsLayoutEquals(
    List<ResizableDataColumn> a,
    List<ResizableDataColumn> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].persistenceKey != b[i].persistenceKey) return false;
    }
    return true;
  }

  bool _hasPersistedWidths(ResizableDataTable table) {
    final saved = table.columnWidthsByKey;
    if (saved == null || saved.isEmpty) return false;
    for (final column in table.columns) {
      final key = column.persistenceKey;
      if (key != null && saved.containsKey(key)) return true;
    }
    return false;
  }

  List<double> _resolveColumnWidths(ResizableDataTable table) {
    final saved = table.columnWidthsByKey;
    return [
      for (final column in table.columns) _widthForColumn(column, saved),
    ];
  }

  double _widthForColumn(
    ResizableDataColumn column,
    Map<String, double>? saved,
  ) {
    final key = column.persistenceKey;
    if (key != null && saved != null && saved.containsKey(key)) {
      return saved[key]!.clamp(column.minWidth, column.maxWidth);
    }
    return column.initialWidth;
  }

  void _persistColumnWidths() {
    final onChanged = widget.onColumnWidthsChanged;
    if (onChanged == null) return;

    final partial = <String, double>{};
    for (var i = 0; i < widget.columns.length; i++) {
      final key = widget.columns[i].persistenceKey;
      if (key == null) continue;
      partial[key] = _columnWidths[i];
    }
    if (partial.isNotEmpty) {
      onChanged(partial);
    }
  }

  @override
  void dispose() {
    _horizontalScrollController.dispose();
    super.dispose();
  }

  List<double> _shrinkColumnWidthsToFit(
    List<double> widths,
    double availableWidth,
  ) {
    var total = widths.fold<double>(0, (sum, w) => sum + w);
    if (total <= availableWidth) {
      return widths;
    }

    final fitted = List<double>.from(widths);
    final scale = availableWidth / total;
    for (var i = 0; i < fitted.length; i++) {
      final column = widget.columns[i];
      fitted[i] = (fitted[i] * scale).clamp(column.minWidth, column.maxWidth);
    }

    total = fitted.fold<double>(0, (sum, w) => sum + w);
    var deficit = total - availableWidth;
    var guard = 0;
    while (deficit > 0.5 && guard < 48) {
      guard++;
      final shrinkable = <int>[];
      for (var i = 0; i < fitted.length; i++) {
        if (fitted[i] > widget.columns[i].minWidth) {
          shrinkable.add(i);
        }
      }
      if (shrinkable.isEmpty) {
        break;
      }
      shrinkable.sort((a, b) {
        final priorityCompare = widget.columns[a].shrinkPriority.compareTo(
          widget.columns[b].shrinkPriority,
        );
        if (priorityCompare != 0) return priorityCompare;
        final slackA = fitted[a] - widget.columns[a].minWidth;
        final slackB = fitted[b] - widget.columns[b].minWidth;
        return slackB.compareTo(slackA);
      });
      final lowestPriority = widget.columns[shrinkable.first].shrinkPriority;
      final batch = shrinkable
          .where((i) => widget.columns[i].shrinkPriority == lowestPriority)
          .toList();
      final slice = deficit / batch.length;
      var reduced = 0.0;
      for (final index in batch) {
        final column = widget.columns[index];
        final maxReduce = fitted[index] - column.minWidth;
        final reduce = math.min(slice, maxReduce);
        fitted[index] -= reduce;
        reduced += reduce;
      }
      deficit -= reduced;
      if (reduced < 0.5) {
        break;
      }
    }

    return _normalizeWidthsToTarget(fitted, availableWidth);
  }

  List<double> _normalizeWidthsToTarget(
    List<double> widths,
    double targetWidth,
  ) {
    if (!targetWidth.isFinite || targetWidth <= 0 || widths.isEmpty) {
      return widths;
    }

    var total = widths.fold<double>(0, (sum, w) => sum + w);
    var delta = targetWidth - total;
    if (delta.abs() < 0.5) {
      return widths;
    }

    final normalized = List<double>.from(widths);
    if (delta > 0) {
      for (var i = normalized.length - 1; i >= 0; i--) {
        if (!widget.columns[i].resizable) continue;
        final column = widget.columns[i];
        final room = column.maxWidth - normalized[i];
        if (room <= 0) continue;
        final add = math.min(delta, room);
        normalized[i] += add;
        delta -= add;
        if (delta < 0.5) break;
      }
      if (delta > 0.5) {
        var bestIndex = normalized.length - 1;
        var bestPriority = -1;
        for (var i = 0; i < normalized.length; i++) {
          if (!widget.columns[i].resizable) continue;
          final priority = widget.columns[i].shrinkPriority;
          if (priority > bestPriority) {
            bestPriority = priority;
            bestIndex = i;
          }
        }
        normalized[bestIndex] += delta;
      }
      return normalized;
    }

    delta = -delta;
    var guard = 0;
    while (delta > 0.5 && guard < 32) {
      guard++;
      final shrinkable = <int>[];
      for (var i = 0; i < normalized.length; i++) {
        if (normalized[i] > widget.columns[i].minWidth) {
          shrinkable.add(i);
        }
      }
      if (shrinkable.isEmpty) break;

      final slice = delta / shrinkable.length;
      var reduced = 0.0;
      for (final index in shrinkable) {
        final column = widget.columns[index];
        final maxReduce = normalized[index] - column.minWidth;
        final reduce = math.min(slice, maxReduce);
        normalized[index] -= reduce;
        reduced += reduce;
      }
      delta -= reduced;
      if (reduced < 0.5) break;
    }

    return normalized;
  }

  /// Fits [_columnWidths] to the viewport (shrink low-priority columns first,
  /// then distribute slack so the grid spans the full width).
  List<double> _displayColumnWidths(double availableWidth) {
    if (!availableWidth.isFinite || availableWidth <= 0) {
      return List<double>.from(_columnWidths);
    }

    var widths = List<double>.from(_columnWidths);
    final naturalWidth = widths.fold<double>(0, (sum, w) => sum + w);
    if (naturalWidth <= 0) {
      return widths;
    }

    if (_userManualLayout) {
      return [
        for (var i = 0; i < widths.length; i++)
          widths[i].clamp(
            widget.columns[i].minWidth,
            widget.columns[i].maxWidth,
          ),
      ];
    }

    if (widget.shrinkToFit && naturalWidth > availableWidth) {
      widths = _shrinkColumnWidthsToFit(widths, availableWidth);
    } else if (widget.expandToFill && naturalWidth < availableWidth) {
      widths = _distributeSlackToViewport(widths, availableWidth);
      widths = _normalizeWidthsToTarget(widths, availableWidth);
    }

    return widths;
  }

  /// Grows resizable columns so [widths] sum exactly to [targetWidth].
  List<double> _distributeSlackToViewport(
    List<double> widths,
    double targetWidth,
  ) {
    final result = List<double>.from(widths);
    var total = result.fold<double>(0, (sum, w) => sum + w);
    var slack = targetWidth - total;
    if (slack <= 0.5) {
      return result;
    }

    final growable = <int>[
      for (var i = 0; i < result.length; i++)
        if (widget.columns[i].resizable) i,
    ];
    if (growable.isEmpty) {
      result[result.length - 1] += slack;
      return result;
    }

    growable.sort(
      (a, b) => widget.columns[b].shrinkPriority.compareTo(
        widget.columns[a].shrinkPriority,
      ),
    );

    final growableTotal = growable.fold<double>(
      0,
      (sum, index) => sum + result[index],
    );
    if (growableTotal <= 0) {
      final share = slack / growable.length;
      for (final index in growable) {
        result[index] += share;
      }
    } else {
      for (final index in growable) {
        result[index] += slack * (result[index] / growableTotal);
      }
    }

    total = result.fold<double>(0, (sum, w) => sum + w);
    final remainder = targetWidth - total;
    if (remainder.abs() > 0.01) {
      result[growable.first] += remainder;
    }

    return result;
  }

  double _columnOffset(int columnIndex, List<double> widths) {
    var offset = 0.0;
    for (var i = 0; i < columnIndex; i++) {
      offset += widths[i];
    }
    return offset;
  }

  void _beginResizeSession(double viewportWidth) {
    if (_userManualLayout) return;
    _columnWidths = _displayColumnWidths(viewportWidth);
    _userManualLayout = true;
  }

  void _resizeColumn(int columnIndex, double delta, double viewportWidth) {
    if (delta == 0) return;

    _beginResizeSession(viewportWidth);
    final column = widget.columns[columnIndex];
    final current = _columnWidths[columnIndex];
    final next = (current + delta).clamp(column.minWidth, column.maxWidth);
    if (next == current) return;

    setState(() {
      _columnWidths[columnIndex] = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    assert(
      widget.rows.every((row) => row.cells.length == widget.columns.length),
      'Each row must have the same number of cells as columns',
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        var displayWidths = _displayColumnWidths(availableWidth);
        if (widget.expandToFill &&
            !_userManualLayout &&
            availableWidth.isFinite &&
            availableWidth > 0 &&
            displayWidths.isNotEmpty) {
          displayWidths = _normalizeWidthsToTarget(
            displayWidths,
            availableWidth,
          );
        }
        var displayTableWidth = displayWidths.fold<double>(
          0,
          (sum, width) => sum + width,
        );
        // An excess too small to scroll for would still overflow every row, so
        // take it out of the last column.
        final excess = displayTableWidth - availableWidth;
        if (excess > 0 && excess <= _scrollThreshold) {
          displayWidths.last -= excess;
          displayTableWidth = availableWidth;
        }
        final layoutWidth = _userManualLayout || !widget.expandToFill
            ? displayTableWidth
            : math.max(displayTableWidth, availableWidth);
        final needsHorizontalScroll =
            availableWidth.isFinite && displayTableWidth > availableWidth;

        final table = SizedBox(
          width: layoutWidth,
          child: _buildTableBody(
            displayWidths: displayWidths,
            constraints: constraints,
            layoutWidth: layoutWidth,
            viewportWidth: availableWidth,
          ),
        );

        if (!needsHorizontalScroll) {
          return table;
        }

        return AppScrollbar(
          controller: _horizontalScrollController,
          notificationPredicate: (notification) => notification.depth == 0,
          child: SingleChildScrollView(
            controller: _horizontalScrollController,
            scrollDirection: Axis.horizontal,
            dragStartBehavior: DragStartBehavior.down,
            physics: _isResizing
                ? const NeverScrollableScrollPhysics()
                : const ClampingScrollPhysics(),
            child: table,
          ),
        );
      },
    );
  }

  Widget _buildTableBody({
    required List<double> displayWidths,
    required BoxConstraints constraints,
    required double layoutWidth,
    required double viewportWidth,
  }) {
    final dataRows = [
      for (final row in widget.rows) _buildDataRow(row, displayWidths),
    ];
    final resizeOverlay = _activeResizeColumnIndex == null
        ? null
        : Positioned(
            left:
                _columnOffset(_activeResizeColumnIndex!, displayWidths) +
                displayWidths[_activeResizeColumnIndex!] -
                1,
            top: 0,
            height: _headerHeight,
            child: IgnorePointer(
              child: Container(
                width: 2,
                color: AppColors.primary,
              ),
            ),
          );

    final canPinHeader =
        constraints.maxHeight.isFinite &&
        widget.rows.isNotEmpty &&
        constraints.maxHeight > _headerHeight;
    final bodyMaxHeight = canPinHeader
        ? constraints.maxHeight - _headerHeight
        : null;

    final rowsColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: dataRows,
    );

    final body = bodyMaxHeight == null
        ? rowsColumn
        : SizedBox(
            height: bodyMaxHeight,
            child: AppScrollbar(
              child: SingleChildScrollView(
                child: rowsColumn,
              ),
            ),
          );

    return SizedBox(
      width: layoutWidth,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeaderRow(
                displayWidths: displayWidths,
                layoutWidth: layoutWidth,
                viewportWidth: viewportWidth,
              ),
              if (widget.rows.isNotEmpty) body,
            ],
          ),
          ?resizeOverlay,
        ],
      ),
    );
  }

  Widget _buildHeaderRow({
    required List<double> displayWidths,
    required double layoutWidth,
    required double viewportWidth,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: widget.headerBackgroundColor,
        border: Border(
          bottom: BorderSide(color: widget.rowBorderColor),
        ),
      ),
      child: SizedBox(
        width: layoutWidth,
        height: _headerHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < widget.columns.length; i++)
                  _buildCell(
                    columnWidth: displayWidths[i],
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: widget.columns[i].resizable
                            ? _resizeGripWidth / 2
                            : 0,
                      ),
                      child: widget.columns[i].header,
                    ),
                  ),
              ],
            ),
            for (var i = 0; i < widget.columns.length; i++)
              if (widget.columns[i].resizable)
                Positioned(
                  left:
                      _columnOffset(i, displayWidths) +
                      displayWidths[i] -
                      _resizeGripWidth / 2,
                  top: 0,
                  bottom: 0,
                  width: _resizeGripWidth,
                  child: _ColumnResizeGrip(
                    isActive: _activeResizeColumnIndex == i,
                    onResizeStart: () {
                      setState(() {
                        _isResizing = true;
                        _activeResizeColumnIndex = i;
                        _beginResizeSession(viewportWidth);
                      });
                    },
                    onResizeUpdate: (delta) =>
                        _resizeColumn(i, delta, viewportWidth),
                    onResizeEnd: () {
                      setState(() {
                        _isResizing = false;
                        _activeResizeColumnIndex = null;
                      });
                      _persistColumnWidths();
                    },
                    onResizeToMax: () {
                      _beginResizeSession(viewportWidth);
                      setState(() {
                        _userManualLayout = true;
                        _columnWidths[i] = widget.columns[i].maxWidth;
                      });
                      _persistColumnWidths();
                    },
                  ),
                ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataRow(ResizableDataRow row, List<double> displayWidths) {
    final backgroundColor = row.isSelected
        ? listPanelSelectedRowColor
        : row.backgroundColor;

    final rowContent = DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(
          bottom: BorderSide(color: widget.rowBorderColor),
        ),
      ),
      child: SizedBox(
        height: _rowHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < widget.columns.length; i++)
              _buildCell(
                columnWidth: displayWidths[i],
                child: row.cells[i],
              ),
          ],
        ),
      ),
    );

    if (row.onTap == null) {
      return rowContent;
    }

    return Material(
      color: backgroundColor ?? Colors.transparent,
      child: InkWell(
        onTap: row.onTap,
        hoverColor: listPanelRowHoverColor,
        highlightColor: listPanelRowPressedColor.withValues(alpha: 0.35),
        splashColor: Colors.transparent,
        child: rowContent,
      ),
    );
  }

  Widget _buildCell({
    required double columnWidth,
    required Widget child,
  }) {
    return SizedBox(
      width: columnWidth,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            right: BorderSide(color: _gridBorderColor),
          ),
        ),
        child: ClipRect(child: child),
      ),
    );
  }
}

class _ColumnResizeGrip extends StatefulWidget {
  const _ColumnResizeGrip({
    required this.isActive,
    required this.onResizeStart,
    required this.onResizeUpdate,
    required this.onResizeEnd,
    required this.onResizeToMax,
  });

  final bool isActive;
  final VoidCallback onResizeStart;
  final ValueChanged<double> onResizeUpdate;
  final VoidCallback onResizeEnd;
  final VoidCallback onResizeToMax;

  @override
  State<_ColumnResizeGrip> createState() => _ColumnResizeGripState();
}

class _ColumnResizeGripState extends State<_ColumnResizeGrip> {
  int? _activePointer;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (event.buttons != kPrimaryMouseButton) return;
          _activePointer = event.pointer;
          widget.onResizeStart();
        },
        onPointerMove: (event) {
          if (_activePointer != event.pointer) return;
          if (event.delta.dx == 0) return;
          widget.onResizeUpdate(event.delta.dx);
        },
        onPointerUp: (event) {
          if (_activePointer != event.pointer) return;
          _activePointer = null;
          widget.onResizeEnd();
        },
        onPointerCancel: (event) {
          if (_activePointer != event.pointer) return;
          _activePointer = null;
          widget.onResizeEnd();
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onDoubleTap: widget.onResizeToMax,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            alignment: Alignment.center,
            color: Colors.transparent,
            child: Container(
              width: widget.isActive ? 2 : 1,
              height: double.infinity,
              color: widget.isActive ? AppColors.primary : _gridBorderColor,
            ),
          ),
        ),
      ),
    );
  }
}
