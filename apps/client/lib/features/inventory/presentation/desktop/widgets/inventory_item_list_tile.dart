import 'dart:async';
import 'dart:math' as math;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_highlighted_text.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_item_list_thumbnail.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_list_header.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';

const inventoryItemListRowHeight = 48.0;

/// Left sidebar list row used by Products and Services.
/// Width of the right-aligned quantity cell in list rows (name uses the rest).
const double _kQtyCellWidth = 48.0;

class InventoryItemListTile extends StatefulWidget {
  const InventoryItemListTile({
    required this.title,
    required this.trailingValue,
    required this.isSelected,
    required this.isFocused,
    required this.searchQuery,
    required this.onTap,
    required this.onMenuSelected,
    this.onDoubleTap,
    this.item,
    this.trailingColor,
    this.leadingIcon = Icons.inventory_2_outlined,
    this.suppressFocusHighlight = false,
    super.key,
  });

  final String title;
  final String trailingValue;
  final Color? trailingColor;
  final bool isSelected;
  final bool isFocused;
  final bool suppressFocusHighlight;
  final String searchQuery;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;
  final ValueChanged<String> onMenuSelected;
  final InventoryItem? item;
  final IconData leadingIcon;

  @override
  State<InventoryItemListTile> createState() => _InventoryItemListTileState();
}

class _InventoryItemListTileState extends State<InventoryItemListTile> {
  var _isHovered = false;
  var _isPressed = false;

  @override
  void didUpdateWidget(InventoryItemListTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected != oldWidget.isSelected && widget.isSelected) {
      _isHovered = false;
      _isPressed = false;
    }
  }

  Color get _backgroundColor {
    if (widget.isSelected) {
      return _isPressed
          ? listPanelSelectedRowPressedColor
          : listPanelSelectedRowColor;
    }
    if (_isPressed) return listPanelRowPressedColor;
    if (_isHovered) return listPanelRowHoverColor;
    if (widget.isFocused && !widget.suppressFocusHighlight) {
      return listPanelRowFocusColor;
    }
    return Colors.transparent;
  }

  void _setHovered(bool hovered) {
    if (_isHovered == hovered) return;
    setState(() => _isHovered = hovered);
  }

  void _setPressed(bool pressed) {
    if (_isPressed == pressed) return;
    setState(() => _isPressed = pressed);
  }

  double _resolveThumbSize(double rowContentWidth) {
    if (rowContentWidth < 48) return 0;
    if (rowContentWidth < 72) return 24;
    if (rowContentWidth < 96) return 28;
    return math
        .min(
          inventoryItemListThumbSize,
          rowContentWidth * 0.22,
        )
        .toDouble();
  }

  Widget _buildLeading(double thumbSize) {
    if (thumbSize <= 0) {
      return const SizedBox.shrink();
    }
    final item = widget.item;
    if (item != null) {
      return InventoryItemListThumbnail(item: item, size: thumbSize);
    }
    return Icon(
      widget.leadingIcon,
      size: thumbSize * 0.45,
      color: Colors.grey.shade500,
    );
  }

  TextStyle get _nameStyle =>
      InventoryStyles.listPanelCompactCellStyle.copyWith(
        fontWeight: widget.isSelected ? FontWeight.w600 : FontWeight.w500,
      );

  TextStyle get _qtyStyle => InventoryStyles.listPanelCompactCellStyle.copyWith(
    fontSize: InventoryStyles.listPanelCompactQtyFontSize,
    fontWeight: FontWeight.w600,
    color: widget.trailingColor ?? AppColors.textPrimary,
  );

  /// Right-click: select the row (so the detail panel follows), then show the
  /// same actions as the ⋮ menu at the pointer.
  Future<void> _showContextMenu(Offset globalPosition) async {
    widget.onTap();

    // The desktop shell scales the UI (FittedBox), so convert the screen-space
    // pointer position into the navigator overlay's own coordinate space.
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final localPosition = overlay.globalToLocal(globalPosition);
    final action = await showMenu<String>(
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
          value: 'Edit',
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 10),
              Text('View/Edit'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'Clone',
          child: Row(
            children: [
              Icon(Icons.copy_outlined, size: 18),
              SizedBox(width: 10),
              Text('Clone'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'Delete',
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
    if (action == null || !mounted) return;
    widget.onMenuSelected(action);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTapDown: (details) =>
          unawaited(_showContextMenu(details.globalPosition)),
      child: _buildRow(context),
    );
  }

  Widget _buildRow(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) {
        _setHovered(false);
        _setPressed(false);
      },
      child: Container(
        height: inventoryItemListRowHeight,
        decoration: BoxDecoration(
          color: _backgroundColor,
          border: const Border(bottom: BorderSide(color: inventoryCardBorder)),
        ),
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final rowWidth = constraints.maxWidth;
                final nameColumnWidth = math
                    .max(
                      0,
                      rowWidth -
                          inventoryListCompactTrailingClusterReserve -
                          inventoryListRowMenuTrailingWidth,
                    )
                    .toDouble();
                final thumbSize = _resolveThumbSize(nameColumnWidth);
                final thumbGap = thumbSize > 0 ? AppSpacing.xs.toDouble() : 0.0;

                Widget rowTapTarget(Widget child) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onTap,
                    onDoubleTap: widget.onDoubleTap,
                    onTapDown: (_) => _setPressed(true),
                    onTapUp: (_) => _setPressed(false),
                    onTapCancel: () => _setPressed(false),
                    child: child,
                  );
                }

                return InventoryListRowLayout(
                  flexValues: const [
                    inventoryListPrimaryColumnFlex,
                    inventoryListTrailingColumnFlex,
                  ],
                  // Quantity is right-aligned, so a narrower cell keeps its
                  // position while the name extends up to the header filter icon.
                  fixedWidths: [null, _kQtyCellWidth],
                  alignEnds: const [false, true],
                  showColumnSeparators: false,
                  children: [
                    rowTapTarget(
                      SizedBox(
                        width: double.infinity,
                        child: Row(
                          children: [
                            if (thumbSize > 0) ...[
                              _buildLeading(thumbSize),
                              SizedBox(width: thumbGap),
                            ],
                            Expanded(
                              child: InventoryHighlightedText(
                                text: widget.title,
                                query: widget.searchQuery,
                                style: _nameStyle,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    rowTapTarget(
                      SizedBox(
                        width: double.infinity,
                        child: Text(
                          widget.trailingValue,
                          maxLines: 1,
                          textAlign: TextAlign.right,
                          style: _qtyStyle,
                        ),
                      ),
                    ),
                  ],
                  trailing: SizedBox(
                    width: inventoryListRowMenuTrailingWidth,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: InventoryListRowMenu(
                        items: const ['Edit', 'Clone', 'Delete'],
                        onSelected: widget.onMenuSelected,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
