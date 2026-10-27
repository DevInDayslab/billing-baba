import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/widgets/forms/form_spacing.dart';
import 'package:flutter/material.dart';

/// Bordered section card used by Pricing / Stock / Online / Manufacturing.
class FormSection extends StatelessWidget {
  const FormSection({
    required this.child,
    this.title,
    this.padding = const EdgeInsets.all(FormSpacing.cardPadding),
    this.hugWidth = false,
    super.key,
  });

  final Widget child;
  final String? title;
  final EdgeInsetsGeometry padding;

  /// When true, the card only spans its content (not the full dialog width).
  final bool hugWidth;

  /// Light fill behind grouped fields (Vyapar-style section cards).
  static const Color sectionFill = AppColors.background;

  static const Color borderColor = AppColors.divider;

  @override
  Widget build(BuildContext context) {
    final section = Container(
      width: hugWidth ? null : double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: sectionFill,
        border: Border.all(color: borderColor),
        borderRadius: FormSpacing.cardBorderRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: hugWidth ? MainAxisSize.min : MainAxisSize.max,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: FormSpacing.row),
          ],
          child,
        ],
      ),
    );

    if (!hugWidth) return section;
    return Align(alignment: Alignment.centerLeft, child: section);
  }
}
