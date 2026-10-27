import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/core/theme/list_panel_theme.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/inventory_styles.dart';
import 'package:flutter/material.dart';

/// Zebra background for odd rows — matches inventory transactions table.
const Color inventoryListZebraRowColor = listPanelZebraRowColor;

/// Row hover background used across inventory list tables.
const Color inventoryListRowHoverColor = listPanelRowHoverColor;

/// Row keyboard-focus background used across inventory list tables.
const Color inventoryListRowFocusColor = listPanelRowFocusColor;

const inventoryItemListRowHeight = 44.0;

/// Shared row shell for left-panel lists and right-side detail tables.
///
/// Background colors are owned here via [MouseRegion] on the row shell.
/// [GestureDetector] handles tap/double-tap; press state drives row highlight.
class InventoryListTableRow extends StatefulWidget {
  const InventoryListTableRow({
    required this.index,
    required this.child,
    this.isSelected = false,
    this.isFocused = false,
    this.suppressFocusHighlight = false,
    this.onTap,
    this.onDoubleTap,
    this.onDoubleTapDown,
    super.key,
  });

  final int index;
  final Widget child;
  final bool isSelected;
  final bool isFocused;

  /// Hides keyboard-focus background while the pointer is over the list so only
  /// the hovered row highlights.
  final bool suppressFocusHighlight;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final GestureTapDownCallback? onDoubleTapDown;

  @override
  State<InventoryListTableRow> createState() => _InventoryListTableRowState();
}

class _InventoryListTableRowState extends State<InventoryListTableRow> {
  var _isHovered = false;
  var _isPressed = false;

  @override
  void didUpdateWidget(InventoryListTableRow oldWidget) {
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
    return widget.index.isOdd ? listPanelZebraRowColor : AppColors.surface;
  }

  void _setHovered(bool hovered) {
    if (_isHovered == hovered) return;
    setState(() => _isHovered = hovered);
  }

  void _setPressed(bool pressed) {
    if (_isPressed == pressed) return;
    setState(() => _isPressed = pressed);
  }

  bool get _hasTapHandlers =>
      widget.onTap != null ||
      widget.onDoubleTap != null ||
      widget.onDoubleTapDown != null;

  Widget _buildTapTarget(Widget child) {
    if (!_hasTapHandlers) {
      return child;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onDoubleTap: widget.onDoubleTap,
      onDoubleTapDown: widget.onDoubleTapDown,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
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
          child: _buildTapTarget(widget.child),
        ),
      ),
    );
  }
}
