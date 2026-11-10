import 'package:billing_baba/features/sales/application/item_picker_settings.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/item_name_autocomplete_field.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Purchase document item field; keeps purchase price visible, optional last-5 purchase prices.
class PurchaseItemNameAutocompleteField extends ConsumerWidget {
  const PurchaseItemNameAutocompleteField({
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
    final picker = ItemPickerSettings.purchase(ref);
    return ItemNameAutocompleteField(
      value: value,
      onChanged: onChanged,
      onItemSelected: onItemSelected,
      onAfterItemSelected: onAfterItemSelected,
      onSubmitted: onSubmitted,
      borderless: borderless,
      fieldHeight: fieldHeight,
      displayPurchasePrice: picker.displayPurchasePrice,
      showLast5SalePrice: false,
      showLast5PurchasePrice: picker.showLast5PurchasePrice,
    );
  }
}
