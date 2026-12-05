import 'dart:math' as math;

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:flutter/material.dart';

enum SaleDropdownHighlight { neutral, red, blue }

/// Reusable select dropdown backed by [MenuAnchor] for smooth open/scroll behavior.
class SaleGenericSelectDropdown extends StatefulWidget {
  const SaleGenericSelectDropdown({
    required this.value,
    required this.options,
    required this.onSelected,
    this.hintText = 'Select',
    this.highlight = SaleDropdownHighlight.neutral,
    this.maxMenuHeight = 250,
    this.minMenuWidth,
    this.hasError = false,
    this.compact = false,
    this.borderless = false,
    this.triggerHeight,
    this.footerActionLabel,
    this.onFooterAction,
    this.useRootOverlay = true,
    this.textAlign = TextAlign.start,
    this.borderRadius,
    this.borderColor,
    this.optionIcons,
    super.key,
  });

  final String value;
  final List<String> options;
  final ValueChanged<String> onSelected;
  final String hintText;
  final SaleDropdownHighlight highlight;
  final double maxMenuHeight;
  final double? minMenuWidth;
  final bool hasError;
  final bool compact;
  final bool borderless;

  /// When set (e.g. inside [InputDecorator]), keeps the trigger aligned with
  /// floating-label text fields without overflowing the decorator.
  final double? triggerHeight;

  final String? footerActionLabel;
  final VoidCallback? onFooterAction;

  /// When false, the menu anchors to the trigger's overlay (e.g. sale screen header).
  final bool useRootOverlay;
  final TextAlign textAlign;
  final double? borderRadius;
  final Color? borderColor;

  /// Optional leading icon per option label (e.g. sale-screen order types).
  final Map<String, IconData>? optionIcons;

  @override
  State<SaleGenericSelectDropdown> createState() =>
      SaleGenericSelectDropdownState();
}

class SaleGenericSelectDropdownState extends State<SaleGenericSelectDropdown> {
  final MenuController _menuController = MenuController();

  void closeMenu() {
    if (_menuController.isOpen) {
      _menuController.close();
    }
  }

  Color get _highlightColor => switch (widget.highlight) {
    SaleDropdownHighlight.red => const Color(0xFFD32F2F),
    SaleDropdownHighlight.blue => AppColors.primary,
    SaleDropdownHighlight.neutral => const Color(0xFFEEEEEE),
  };

  Color get _highlightTextColor => switch (widget.highlight) {
    SaleDropdownHighlight.red => const Color(0xFFD32F2F),
    SaleDropdownHighlight.blue => AppColors.primary,
    SaleDropdownHighlight.neutral => AppColors.textPrimary,
  };

  bool get _showCheckmark => widget.highlight != SaleDropdownHighlight.neutral;

  bool get _usesIconMenu =>
      widget.optionIcons != null && widget.optionIcons!.isNotEmpty;

  static const _iconMenuSelectedBackground = Color(0xFFEDE9FE);

  static const _defaultMinMenuWidth = 100.0;

  @override
  Widget build(BuildContext context) {
    final displayText = widget.value.isEmpty ? widget.hintText : widget.value;
    final isPlaceholder = widget.value.isEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final triggerWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : _defaultMinMenuWidth;
        final menuWidth = _resolveMenuWidth(context, triggerWidth);
        final menuHorizontalOffset = _menuHorizontalAlignmentOffset(
          triggerWidth: triggerWidth,
          menuWidth: menuWidth,
        );

        return SizedBox(
          width: triggerWidth,
          child: MenuAnchor(
            controller: _menuController,
            useRootOverlay: widget.useRootOverlay,
            consumeOutsideTap: true,
            crossAxisUnconstrained: false,
            alignmentOffset: Offset(
              menuHorizontalOffset,
              widget.compact ? 2 : 4,
            ),
            style: MenuStyle(
              backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
              elevation: WidgetStatePropertyAll(_usesIconMenu ? 8 : 4),
              shadowColor: const WidgetStatePropertyAll(Colors.black26),
              surfaceTintColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: widget.borderRadius != null
                      ? BorderRadius.circular(widget.borderRadius!)
                      : (_usesIconMenu
                            ? BorderRadius.circular(10)
                            : AppRadius.mdBorder),
                  side: BorderSide(
                    color: widget.borderColor ?? saleFieldBorderColor,
                  ),
                ),
              ),
              padding: WidgetStatePropertyAll(
                _usesIconMenu
                    ? const EdgeInsets.symmetric(vertical: 6, horizontal: 4)
                    : EdgeInsets.zero,
              ),
              minimumSize: WidgetStatePropertyAll(Size(menuWidth, 0)),
              maximumSize: WidgetStatePropertyAll(
                Size(menuWidth, widget.maxMenuHeight),
              ),
            ),
            menuChildren: _buildMenuChildren(),
            builder: (context, controller, child) {
              final height =
                  widget.triggerHeight ??
                  (widget.compact ? saleCompactFieldHeight : saleFieldHeight);
              final tightBorderlessSuffix = widget.borderless && widget.compact;
              final labelStyle = TextStyle(
                fontSize: widget.compact ? 12 : 14,
                height: 1,
                color: isPlaceholder
                    ? Colors.grey.shade400
                    : AppColors.textPrimary,
              );
              final centerText = widget.textAlign == TextAlign.center;
              final triggerAlignment = switch (widget.textAlign) {
                TextAlign.center => Alignment.center,
                TextAlign.end => Alignment.centerRight,
                _ => Alignment.centerLeft,
              };
              return SizedBox(
                height: height,
                width: double.infinity,
                child: SaleFieldTrigger(
                  onTap: () {
                    if (controller.isOpen) {
                      controller.close();
                    } else {
                      controller.open();
                    }
                  },
                  hasError: widget.hasError,
                  compact: widget.compact,
                  borderless: widget.borderless,
                  height: height,
                  borderRadius: widget.borderRadius,
                  borderColor: widget.borderColor,
                  contentAlignment: triggerAlignment,
                  child: centerText
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            Center(
                              child: AppEllipsisText(
                                displayText,
                                style: labelStyle,
                                textAlign: TextAlign.center,
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Icon(
                                Icons.keyboard_arrow_down,
                                size: widget.compact ? 16 : 18,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.max,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (tightBorderlessSuffix) ...[
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    displayText,
                                    style: labelStyle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textHeightBehavior:
                                        const TextHeightBehavior(
                                          applyHeightToFirstAscent: false,
                                          applyHeightToLastDescent: false,
                                        ),
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down,
                                size: widget.compact ? 16 : 18,
                                color: AppColors.textSecondary,
                              ),
                            ] else ...[
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: AppEllipsisText(
                                    displayText,
                                    style: labelStyle,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down,
                                size: widget.compact ? 16 : 18,
                                color: AppColors.textSecondary,
                              ),
                            ],
                          ],
                        ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  /// When the menu is wider than the trigger, shift left so it is centered.
  double _menuHorizontalAlignmentOffset({
    required double triggerWidth,
    required double menuWidth,
  }) {
    if (!_usesIconMenu || menuWidth <= triggerWidth + 0.5) {
      return 0;
    }
    return -(menuWidth - triggerWidth) / 2;
  }

  double _resolveMenuWidth(BuildContext context, double triggerWidth) {
    if (widget.minMenuWidth != null) {
      return math.max(widget.minMenuWidth!, triggerWidth);
    }
    if (_usesIconMenu) {
      return math.max(_measureIconMenuWidth(context), triggerWidth);
    }
    return triggerWidth;
  }

  double _measureIconMenuWidth(BuildContext context) {
    const rowChrome =
        18 + // leading icon
        10 + // gap after icon
        8 +
        8 + // item horizontal padding
        8 +
        18 + // check + gap before check
        8 +
        4 +
        4; // menu surface padding
    var maxLabel = 0.0;
    const labelStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w600);
    final textDirection = Directionality.of(context);
    for (final option in widget.options) {
      final painter = TextPainter(
        text: TextSpan(text: option, style: labelStyle),
        textDirection: textDirection,
        maxLines: 1,
      )..layout();
      maxLabel = math.max(maxLabel, painter.width);
    }
    return maxLabel + rowChrome;
  }

  List<Widget> _buildMenuChildren() {
    final children = <Widget>[];

    if (widget.options.isEmpty) {
      children.add(
        MenuItemButton(
          child: Text(
            'No groups yet',
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey.shade500,
            ),
          ),
        ),
      );
    } else {
      children.addAll(
        widget.options.map(_buildMenuItem),
      );
    }

    if (widget.footerActionLabel != null && widget.onFooterAction != null) {
      children.add(const Divider(height: 1));
      children.add(
        MenuItemButton(
          onPressed: widget.onFooterAction,
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(40)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.add, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                widget.footerActionLabel!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return children;
  }

  MenuItemButton _buildMenuItem(String option) {
    final isSelected = option == widget.value;
    final icon = widget.optionIcons?[option];
    final selectedBackground = _usesIconMenu && isSelected
        ? _iconMenuSelectedBackground
        : isSelected
        ? _highlightColor.withValues(alpha: 0.08)
        : null;
    final itemHeight = _usesIconMenu ? 42.0 : 40.0;

    return MenuItemButton(
      onPressed: () => widget.onSelected(option),
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size.fromHeight(itemHeight)),
        padding: WidgetStatePropertyAll(
          _usesIconMenu
              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 2)
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_usesIconMenu ? 8 : 4),
          ),
        ),
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered) && !isSelected) {
            return const Color(0xFFF5F5F5);
          }
          return null;
        }),
        backgroundColor: WidgetStatePropertyAll(selectedBackground),
        splashFactory: NoSplash.splashFactory,
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 18,
              color: isSelected
                  ? _highlightTextColor
                  : AppColors.textSecondary.withValues(alpha: 0.9),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              option,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? _highlightTextColor : AppColors.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (isSelected && _showCheckmark) ...[
            const SizedBox(width: 8),
            Icon(Icons.check, size: 18, color: _highlightTextColor),
          ],
        ],
      ),
    );
  }
}
