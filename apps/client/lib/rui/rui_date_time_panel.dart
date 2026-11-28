import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/rui/rui_metrics.dart';
import 'package:billing_baba/rui/rui_outlined_surface.dart';
import 'package:flutter/material.dart';

/// Stacked date + divider + time inside one bordered panel (POS header).
class RuiDateTimePanel extends StatelessWidget {
  const RuiDateTimePanel({
    required this.date,
    required this.time,
    this.height,
    this.width = RuiMetrics.dateTimePanelWidth,
    super.key,
  });

  final Widget date;
  final Widget time;

  /// When null, the panel height follows date + divider + time (no extra gap).
  final double? height;
  final double width;

  @override
  Widget build(BuildContext context) {
    return RuiOutlinedSurface(
      width: width,
      height: height,
      padding: RuiMetrics.dateTimePanelPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          date,
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 1),
            child: Divider(
              height: 1,
              thickness: 1,
              color: RuiMetrics.borderColor,
            ),
          ),
          time,
        ],
      ),
    );
  }
}

/// Date/time line with optional tap affordance (chevron + ink hover).
class RuiDateTimeRow extends StatelessWidget {
  const RuiDateTimeRow({
    required this.icon,
    required this.child,
    this.onTap,
    this.interactive = false,
    super.key,
  });

  final IconData icon;
  final Widget child;
  final VoidCallback? onTap;
  final bool interactive;

  static const _textHeightBehavior = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
  );

  Widget _centeredValue(Widget value) {
    return Align(
      alignment: Alignment.centerLeft,
      child: DefaultTextHeightBehavior(
        textHeightBehavior: _textHeightBehavior,
        child: saleFieldNudgeCentered(child: value),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final row = SizedBox(
      height: RuiMetrics.dateTimeRowMinHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: RuiMetrics.dateTimeRowIconSize,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 5),
          Expanded(child: _centeredValue(child)),
          if (interactive && onTap != null)
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: AppColors.textSecondary.withValues(alpha: 0.85),
            ),
        ],
      ),
    );

    if (!interactive || onTap == null) {
      return Padding(
        padding: RuiMetrics.dateTimeRowPadding,
        child: row,
      );
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        hoverColor: AppColors.primary.withValues(alpha: 0.07),
        splashColor: AppColors.primary.withValues(alpha: 0.12),
        child: Padding(
          padding: RuiMetrics.dateTimeRowPadding,
          child: row,
        ),
      ),
    );
  }
}
