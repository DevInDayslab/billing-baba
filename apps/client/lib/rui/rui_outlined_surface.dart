import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/rui/rui_metrics.dart';
import 'package:flutter/material.dart';

/// Bordered surface used for POS header inputs and date/time panel.
class RuiOutlinedSurface extends StatelessWidget {
  const RuiOutlinedSurface({
    required this.child,
    this.height,
    this.width,
    this.padding = const EdgeInsets.symmetric(horizontal: 8),
    this.alignment,
    this.onTap,
    super.key,
  });

  final Widget child;
  final double? height;
  final double? width;
  final EdgeInsetsGeometry padding;
  final AlignmentGeometry? alignment;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final decoration = BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(RuiMetrics.fieldRadius),
      border: Border.all(color: RuiMetrics.borderColor),
    );

    Widget content = child;
    if (alignment != null) {
      content = Align(
        alignment: alignment!,
        child: child,
      );
    }

    final box = Container(
      width: width,
      height: height,
      padding: padding,
      decoration: decoration,
      child: content,
    );

    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(RuiMetrics.fieldRadius),
        child: box,
      ),
    );
  }
}
