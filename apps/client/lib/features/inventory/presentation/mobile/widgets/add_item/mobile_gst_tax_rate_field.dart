import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/presentation/mobile/widgets/add_item/mobile_add_item_theme.dart';
import 'package:billing_baba/features/inventory/utils/gst_tax_rate_catalog.dart';
import 'package:billing_baba/features/inventory/utils/gst_tax_rate_search.dart';
import 'package:billing_baba/shared/widgets/gst_tax_rate_badge.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mobile Add Item tax rate — single bordered field; list opens in a bottom sheet.
class MobileGstTaxRateField extends StatelessWidget {
  const MobileGstTaxRateField({
    required this.value,
    required this.onSelected,
    super.key,
  });

  final String value;
  final ValueChanged<String> onSelected;

  GstTaxRateOption? get _selectedOption {
    return GstTaxRateCatalog.allOptions()
            .where((option) => option.value == value)
            .firstOrNull ??
        GstTaxRateCatalog.findByValue(value);
  }

  Future<void> _openSheet(BuildContext context) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) => _MobileGstTaxRateSheet(
        selectedValue: value,
      ),
    );
    if (picked != null) {
      onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedOption;
    final displayTitle = selected?.title ?? value;

    return GestureDetector(
      onTap: () => _openSheet(context),
      behavior: HitTestBehavior.opaque,
      child: InputDecorator(
        decoration: MobileAddItemTheme.fieldDecoration(label: 'Tax Rate'),
        child: Row(
          children: [
            if (selected != null && selected.percent != null) ...[
              GstTaxRateBadge(option: selected, size: 24),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                value.isEmpty ? 'Select tax rate' : displayTitle,
                style: TextStyle(
                  fontSize: 14,
                  color: value.isEmpty
                      ? AppColors.textSecondary.withValues(alpha: 0.7)
                      : AppColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              LucideIcons.chevronDown,
              size: 18,
              color: AppColors.textSecondary.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileGstTaxRateSheet extends StatefulWidget {
  const _MobileGstTaxRateSheet({required this.selectedValue});

  final String selectedValue;

  @override
  State<_MobileGstTaxRateSheet> createState() => _MobileGstTaxRateSheetState();
}

class _MobileGstTaxRateSheetState extends State<_MobileGstTaxRateSheet> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<GstTaxRateOption> get _filteredOptions {
    return GstTaxRateSearch.filterAndRank(
      GstTaxRateCatalog.allOptions(),
      _searchController.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final sheetHeight = MediaQuery.sizeOf(context).height * 0.65;
    final filtered = _filteredOptions;
    final showResultsHeader = _searchController.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: sheetHeight,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Tax Rate',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(LucideIcons.x),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchController,
                  autofocus: false,
                  decoration: InputDecoration(
                    hintText: 'Search GST rate...',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  showResultsHeader ? 'Results' : 'All Tax Rates',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'No matches',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 16),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final option = filtered[index];
                          final isSelected =
                              option.value == widget.selectedValue;
                          return Material(
                            color: isSelected
                                ? AppColors.primary.withValues(alpha: 0.06)
                                : null,
                            child: ListTile(
                              leading: option.percent != null
                                  ? GstTaxRateBadge(option: option, size: 26)
                                  : const SizedBox(width: 36),
                              title: Text(
                                option.title,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                              trailing: isSelected
                                  ? const Icon(
                                      LucideIcons.check,
                                      color: AppColors.primary,
                                    )
                                  : null,
                              onTap: () =>
                                  Navigator.of(context).pop(option.value),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
