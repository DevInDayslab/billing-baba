import 'package:billing_baba/features/sales/application/item_picker_settings.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/item_name_autocomplete_field.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sale document item field with Transaction → Items Table picker flags applied.
class SaleItemNameAutocompleteField extends ConsumerWidget {
  const SaleItemNameAutocompleteField({
    required this.value,
    required this.onChanged,
    required this.onItemSelected,
    this.onAfterItemSelected,
    this.onSubmitted,
    this.borderless = false,
    this.fieldHeight,
    super.key,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final ValueChanged<SaleItemOption> onItemSelected;
  final VoidCallback? onAfterItemSelected;
  final ValueChanged<String>? onSubmitted;
  final bool borderless;
  final double? fieldHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picker = ItemPickerSettings.sale(ref);
    return ItemNameAutocompleteField(
      value: value,
      onChanged: onChanged,
      onItemSelected: onItemSelected,
      onAfterItemSelected: onAfterItemSelected,
      onSubmitted: onSubmitted,
      borderless: borderless,
      fieldHeight: fieldHeight,
      displayPurchasePrice: picker.displayPurchasePrice,
      showLast5SalePrice: picker.showLast5SalePrice,
      showLast5PurchasePrice: false,
    );
  }
}
