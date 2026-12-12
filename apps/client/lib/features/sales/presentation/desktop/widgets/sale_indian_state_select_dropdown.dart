import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_searchable_select_dropdown.dart';
import 'package:flutter/material.dart';

/// Indian state / UT picker with inline search (place of supply, party address, etc.).
class SaleIndianStateSelectDropdown extends StatelessWidget {
  const SaleIndianStateSelectDropdown({
    required this.value,
    required this.onSelected,
    this.triggerHeight,
    this.borderless = false,
    this.hasError = false,
    this.compact = false,
    super.key,
  });

  final String value;
  final ValueChanged<String> onSelected;
  final double? triggerHeight;
  final bool borderless;
  final bool hasError;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SaleSearchableSelectDropdown(
      value: value,
      options: SaleDropdownOptions.indianStates,
      searchHint: 'Search state',
      onSelected: onSelected,
      triggerHeight: triggerHeight,
      borderless: borderless,
      hasError: hasError,
      compact: compact,
    );
  }
}
