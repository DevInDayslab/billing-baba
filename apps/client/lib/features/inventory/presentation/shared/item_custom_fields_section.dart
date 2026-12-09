import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/models/item_vyapar_settings.dart';
import 'package:billing_baba/features/inventory/utils/item_add_item_visibility.dart';
import 'package:billing_baba/features/inventory/utils/item_vyapar_label_codec.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';

/// Enabled item custom fields from business settings (Add Item / Edit Item).
class ItemCustomFieldsSection extends StatelessWidget {
  const ItemCustomFieldsSection({
    required this.settings,
    required this.controllerFor,
    required this.onChanged,
    this.useMobileLayout = false,
    super.key,
  });

  final ItemSettings settings;
  final TextEditingController Function(int index) controllerFor;
  final void Function(int index, String value) onChanged;
  final bool useMobileLayout;

  @override
  Widget build(BuildContext context) {
    final visibility = settings.addItemVisibility;
    if (!visibility.hasEnabledCustomFields) return const SizedBox.shrink();

    final mobileFields = <Widget>[];
    final gridCells = <FormGridCell>[];
    final gridFields = <Widget>[];
    for (final index in visibility.enabledCustomFieldSlots) {
      final config = settings.vyapar.customFieldAt(index);
      final example = ItemFieldCatalog.defaultCustomFieldPlaceholder(index);
      final label = ItemVyaparLabelCodec.resolve(
        config.placeholder,
        example,
      );
      final controller = controllerFor(index);

      if (useMobileLayout) {
        mobileFields.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: label,
                hintText: label,
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onChanged: (v) => onChanged(index, v),
            ),
          ),
        );
      } else {
        final field = AppFormField(
          label: label,
          floatingLabel: true,
          child: TextField(
            controller: controller,
            style: saleFieldTextStyle,
            decoration: buildFormControlDecoration(labelText: label),
            onChanged: (v) => onChanged(index, v),
          ),
        );
        gridFields.add(field);
        gridCells.add(FormGridCell(span: 3, child: field));
      }
    }

    if (useMobileLayout) {
      if (mobileFields.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Text(
              'Custom Fields',
              style: AppTypography.inter(
                fontSize: AppTypography.bodySmallSize,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          ...mobileFields,
          const SizedBox(height: AppSpacing.sm),
        ],
      );
    }

    if (gridCells.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Custom Fields',
          style: AppTypography.inter(
            fontSize: AppTypography.bodySmallSize,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < FormSpacing.narrowBreakpoint) {
              return FormGrid(rowGap: 12, cells: gridCells);
            }
            // Equal-width columns on every row, so a short last row (e.g.
            // Size / Warranty) lines up with the boxes above it.
            const perRow = 4;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < gridFields.length; i += perRow) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var c = 0; c < perRow; c++) ...[
                        if (c > 0) const SizedBox(width: FormSpacing.gutter),
                        Expanded(
                          child: i + c < gridFields.length
                              ? gridFields[i + c]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: FormSpacing.section),
      ],
    );
  }
}
