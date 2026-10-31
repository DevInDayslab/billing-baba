import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/rui/rui_metrics.dart';
import 'package:flutter/material.dart';

/// Label above a control — POS header field column.
class RuiLabeledField extends StatelessWidget {
  const RuiLabeledField({
    required this.label,
    required this.child,
    this.width,
    this.slotHeight,
    super.key,
  });

  final String label;
  final Widget child;
  final double? width;
  final double? slotHeight;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: RuiMetrics.labelHeight,
          child: label.isEmpty
              ? const SizedBox.shrink()
              : Align(
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 1.2,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: RuiMetrics.labelGap),
        if (slotHeight != null)
          SizedBox(height: slotHeight, width: double.infinity, child: child)
        else
          child,
      ],
    );

    if (width == null) return column;
    return SizedBox(width: width, child: column);
  }
}
