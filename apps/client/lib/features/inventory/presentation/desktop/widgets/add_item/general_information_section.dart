import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/brand_model.dart';
import 'package:billing_baba/features/inventory/models/category_model.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/add_item_brand_picker_field.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/add_item/add_item_category_picker_field.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/widgets/app_ellipsis_text.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Basic details block — shared Product / Service grid (Vyapar-aligned).
class GeneralInformationSection extends StatelessWidget {
  const GeneralInformationSection({
    required this.itemType,
    required this.itemNameController,
    required this.shortNameController,
    required this.searchKeywordsController,
    required this.hsnController,
    required this.itemCodeController,
    required this.descriptionController,
    required this.itemNameError,
    required this.baseUnitError,
    required this.onItemNameChanged,
    required this.onShortNameChanged,
    required this.onSearchKeywordsChanged,
    required this.onHsnChanged,
    required this.onItemCodeChanged,
    required this.onDescriptionChanged,
    required this.onAssignCode,
    required this.selectedCategoryId,
    required this.selectedCategory,
    required this.categories,
    required this.onCategorySelected,
    required this.selectedBrandId,
    required this.selectedBrand,
    required this.brands,
    required this.onBrandSelected,
    required this.unitLabel,
    required this.onSelectUnit,
    this.alternativesListSection,
    this.showCategory = true,
    this.showDescription = true,
    this.showHsnSacCode = true,
    this.descriptionFieldLabel = 'Description',
    this.onScanBarcode,
    super.key,
  });

  final ItemType itemType;
  final TextEditingController itemNameController;
  final TextEditingController shortNameController;
  final TextEditingController searchKeywordsController;
  final TextEditingController hsnController;
  final TextEditingController itemCodeController;
  final TextEditingController descriptionController;
  final bool itemNameError;
  final bool baseUnitError;
  final ValueChanged<String> onItemNameChanged;
  final ValueChanged<String> onShortNameChanged;
  final ValueChanged<String> onSearchKeywordsChanged;
  final ValueChanged<String> onHsnChanged;
  final ValueChanged<String> onItemCodeChanged;
  final ValueChanged<String> onDescriptionChanged;
  final VoidCallback onAssignCode;
  final String? selectedCategoryId;
  final String? selectedCategory;
  final List<InventoryCategory> categories;
  final ValueChanged<String?> onCategorySelected;
  final String? selectedBrandId;
  final String? selectedBrand;
  final List<BrandModel> brands;
  final ValueChanged<String?> onBrandSelected;
  final String unitLabel;
  final VoidCallback onSelectUnit;
  final Widget? alternativesListSection;
  final bool showCategory;
  final bool showDescription;
  final bool showHsnSacCode;
  final String descriptionFieldLabel;
  final VoidCallback? onScanBarcode;
  bool get _isProduct => itemType == ItemType.product;

  static const _gridRowGap = 12.0;

  bool _isUnitEmpty(String display) {
    return display.isEmpty ||
        display == 'None' ||
        display == 'Select unit' ||
        display == 'Select Unit';
  }

  Widget _floatingField({
    required String label,
    required Widget child,
    bool hasError = false,
    String? errorText,
    bool fixedHeight = true,
  }) {
    return AppFormField(
      label: label,
      floatingLabel: true,
      hasError: hasError,
      errorText: errorText,
      fixedHeight: fixedHeight,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final nameLabel = _isProduct ? 'Item Name *' : 'Service Name *';
    final taxCodeLabel = _isProduct ? 'Item HSN' : 'SAC';
    final codeLabel = _isProduct ? 'Item Code' : 'Service Code';
    final unitDisplay =
        unitLabel.isEmpty || unitLabel == 'None' || unitLabel == 'Select unit'
        ? ''
        : unitLabel;
    final brandDisplay = selectedBrand ?? '';
    final categoryDisplay = selectedCategory ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormGrid(
          rowGap: _gridRowGap,
          cells: [
            FormGridCell(
              span: 3,
              child: _floatingField(
                label: nameLabel,
                hasError: itemNameError,
                errorText: 'Item name is required',
                child: TextField(
                  controller: itemNameController,
                  style: saleFieldTextStyle,
                  inputFormatters: const [UpperCaseTextFormatter()],
                  decoration: buildFormControlDecoration(
                    labelText: nameLabel,
                    hasError: itemNameError,
                  ),
                  onChanged: onItemNameChanged,
                ),
              ),
            ),
            if (showHsnSacCode)
              FormGridCell(
                span: 3,
                child: _floatingField(
                  label: taxCodeLabel,
                  child: TextField(
                    controller: hsnController,
                    style: saleFieldTextStyle,
                    decoration: buildFormControlDecoration(
                      labelText: taxCodeLabel,
                      suffixIcon: IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.search, size: 18),
                        color: AppColors.textSecondary,
                        tooltip: taxCodeLabel,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: FormSpacing.inputHeight,
                          minHeight: FormSpacing.inputHeight,
                        ),
                      ),
                    ),
                    onChanged: onHsnChanged,
                  ),
                ),
              ),
            FormGridCell(
              span: 3,
              child: _floatingField(
                label: codeLabel,
                child: TextField(
                  controller: itemCodeController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: saleFieldTextStyle,
                  decoration: buildFormControlDecoration(
                    labelText: codeLabel,
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (itemType == ItemType.product &&
                            onScanBarcode != null)
                          IconButton(
                            onPressed: onScanBarcode,
                            icon: const Icon(Icons.qr_code_scanner, size: 20),
                            color: AppColors.textSecondary,
                            tooltip: 'Scan barcode',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                          ),
                        TextButton(
                          onPressed: onAssignCode,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Assign Code',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ).copyWith(
                    // Wider than default icon slot; keep vertical centering.
                    suffixIconConstraints: const BoxConstraints(
                      minHeight: saleFieldHeight - 2,
                      maxHeight: saleFieldHeight - 2,
                    ),
                  ),
                  onChanged: onItemCodeChanged,
                ),
              ),
            ),
            FormGridCell(
              span: 3,
              child: _floatingField(
                label: 'Select Unit',
                hasError: baseUnitError,
                errorText: 'Please select a base unit.',
                child: InputDecorator(
                  isEmpty: _isUnitEmpty(unitDisplay),
                  decoration: buildFormControlDecoration(
                    labelText: 'Select Unit',
                    hasError: baseUnitError,
                  ),
                  child: InkWell(
                    onTap: onSelectUnit,
                    child: SizedBox(
                      height: saleFloatingLabelInputLineHeight,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: AppEllipsisText(
                          _isUnitEmpty(unitDisplay) ? ' ' : unitDisplay,
                          style: saleFieldTextStyle.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            FormGridCell(
              span: 3,
              child: _floatingField(
                label: 'Short Name',
                child: TextField(
                  controller: shortNameController,
                  style: saleFieldTextStyle,
                  decoration: buildFormControlDecoration(
                    labelText: 'Short Name',
                  ),
                  onChanged: onShortNameChanged,
                ),
              ),
            ),
            FormGridCell(
              span: 3,
              child: _floatingField(
                label: 'Search Keywords',
                child: TextField(
                  controller: searchKeywordsController,
                  style: saleFieldTextStyle,
                  decoration: buildFormControlDecoration(
                    labelText: 'Search Keywords',
                  ),
                  onChanged: onSearchKeywordsChanged,
                ),
              ),
            ),
            FormGridCell(
              span: 3,
              child: _floatingField(
                label: 'Brand',
                child: InputDecorator(
                  isEmpty: brandDisplay.isEmpty,
                  decoration: buildFormControlDecoration(
                    labelText: 'Brand',
                  ),
                  child: AddItemBrandPickerField(
                    borderless: true,
                    brands: brands,
                    selectedBrandId: selectedBrandId,
                    selectedBrandName: selectedBrand,
                    onBrandSelected: onBrandSelected,
                  ),
                ),
              ),
            ),
            if (showCategory)
              FormGridCell(
                span: 3,
                child: _floatingField(
                  label: 'Category',
                  child: InputDecorator(
                    isEmpty: categoryDisplay.isEmpty,
                    decoration: buildFormControlDecoration(
                      labelText: 'Category',
                    ),
                    child: AddItemCategoryPickerField(
                      borderless: true,
                      categories: categories,
                      selectedCategoryId: selectedCategoryId,
                      selectedCategoryName: selectedCategory,
                      onCategorySelected: onCategorySelected,
                    ),
                  ),
                ),
              ),
            if (showDescription)
              FormGridCell(
                span: 3,
                child: _floatingField(
                  label: descriptionFieldLabel,
                  child: TextField(
                    controller: descriptionController,
                    style: saleFieldTextStyle,
                    decoration: buildFormControlDecoration(
                      labelText: descriptionFieldLabel,
                    ),
                    onChanged: onDescriptionChanged,
                  ),
                ),
              ),
          ],
        ),
        if (alternativesListSection != null) ...[
          const SizedBox(height: FormSpacing.section),
          alternativesListSection!,
        ],
      ],
    );
  }
}
