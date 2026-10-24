import 'package:billing_baba/features/inventory/models/item_location_history_model.dart';
import 'package:billing_baba/features/inventory/models/unit_model.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/rack_shelf_section.dart';
import 'package:billing_baba/features/inventory/presentation/widgets/item_qty_unit_suffix.dart';
import 'package:billing_baba/features/inventory/utils/item_quantity_input.dart';
import 'package:billing_baba/features/inventory/utils/item_unit_qty_conversion.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_single_date_picker.dart';
import 'package:billing_baba/shared/constants/item_quantity_limits.dart';
import 'package:billing_baba/shared/utils/text_input_formatters.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Stock tab — Vyapar-aligned flat grid (Opening Stock through Rack Image).
class StockSection extends StatelessWidget {
  const StockSection({
    required this.openingQtyController,
    required this.openingPriceController,
    required this.minStockController,
    required this.locationController,
    required this.rackCapacityController,
    required this.onRackCapacityChanged,
    required this.employeeController,
    required this.asOfDate,
    required this.onOpeningQtyChanged,
    required this.onOpeningPriceChanged,
    required this.onMinStockChanged,
    required this.onLocationChanged,
    required this.onAsOfDateSelected,
    required this.asOfDatePickerKey,
    required this.stockQtyUnitOptions,
    required this.baseUnitId,
    required this.secondaryUnitId,
    required this.baseToSecondaryRate,
    required this.openingQtyUnitId,
    required this.minStockUnitId,
    required this.onOpeningQtyUnitChanged,
    required this.onMinStockUnitChanged,
    this.rackLocationId,
    this.rackPhotoUrl,
    this.rackPhotoTakenAt,
    this.rackLastUpdatedAt,
    this.rackHistory = const [],
    this.onRackPhotoChanged,
    this.onRackHistoryRefresh,
    this.pendingRackPhotoBytes,
    this.onPendingRackPhotoChanged,
    this.pendingRackPhotoRawBytes,
    this.onPendingRackPhotoRawChanged,
    this.initialRackLocation = '',
    this.rackEmployeeError,
    this.onRackEmployeeChanged,
    this.onRackPhotoUploaded,
    this.onRackLocationSynced,
    this.decimalInputFormatter,
    required this.quantityDecimalPlaces,
    this.showOpeningBatchButton = false,
    this.onOpeningBatchTap,
    super.key,
  });

  final TextEditingController openingQtyController;
  final TextEditingController openingPriceController;
  final TextEditingController minStockController;
  final TextEditingController locationController;
  final TextEditingController rackCapacityController;
  final ValueChanged<int> onRackCapacityChanged;
  final TextEditingController employeeController;
  final DateTime? asOfDate;
  final ValueChanged<double> onOpeningQtyChanged;
  final ValueChanged<double> onOpeningPriceChanged;
  final ValueChanged<double> onMinStockChanged;
  final ValueChanged<String> onLocationChanged;
  final ValueChanged<DateTime> onAsOfDateSelected;
  final GlobalKey<SaleSingleDatePickerAnchorState> asOfDatePickerKey;
  final List<InventoryUnit> stockQtyUnitOptions;
  final String? baseUnitId;
  final String? secondaryUnitId;
  final double? baseToSecondaryRate;
  final String? openingQtyUnitId;
  final String? minStockUnitId;
  final ValueChanged<String> onOpeningQtyUnitChanged;
  final ValueChanged<String> onMinStockUnitChanged;
  final String? rackLocationId;
  final String? rackPhotoUrl;
  final DateTime? rackPhotoTakenAt;
  final DateTime? rackLastUpdatedAt;
  final List<ItemLocationHistoryModel> rackHistory;
  final void Function(String? url, DateTime? takenAt)? onRackPhotoChanged;
  final Future<void> Function()? onRackHistoryRefresh;
  final Uint8List? pendingRackPhotoBytes;
  final ValueChanged<Uint8List?>? onPendingRackPhotoChanged;
  final Uint8List? pendingRackPhotoRawBytes;
  final ValueChanged<Uint8List?>? onPendingRackPhotoRawChanged;
  final String initialRackLocation;
  final String? rackEmployeeError;
  final VoidCallback? onRackEmployeeChanged;
  final VoidCallback? onRackPhotoUploaded;
  final ValueChanged<String>? onRackLocationSynced;
  final TextInputFormatter? decimalInputFormatter;
  final int quantityDecimalPlaces;
  final bool showOpeningBatchButton;
  final VoidCallback? onOpeningBatchTap;

  static const int _fieldColumns = 3;
  static const double _fieldWidthFactor = 0.648;

  static const List<TextInputFormatter> _priceFormatters = [
    indianItemPriceInputFormatter,
  ];

  static final List<TextInputFormatter> _rackCapacityFormatters = [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(ItemQuantityLimits.maxWholeDigits),
  ];

  List<TextInputFormatter> get _minStockFormatters => [
    decimalInputFormatter ??
        ItemQuantityInput.formatter(
          quantityDecimalPlaces,
          maxWholeDigits: ItemQuantityLimits.maxWholeDigits,
        ),
  ];

  TextInputFormatter get _openingQtyFormatter => IndianDecimalInputFormatter(
    maxDecimalDigits: quantityDecimalPlaces,
    maxWholeDigitCount: ItemQuantityLimits.maxWholeDigits,
    maxAmount: ItemQuantityLimits.maxQuantity,
  );

  Widget _stockFormField({
    required double width,
    required String label,
    required Widget child,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints.tightFor(width: width),
      child: AppFormField(
        label: label,
        floatingLabel: true,
        child: SizedBox(width: width, child: child),
      ),
    );
  }

  double _stockFieldWidth(double maxWidth, {required bool narrow}) {
    if (narrow) return maxWidth;
    return maxWidth * (_fieldColumns / FormSpacing.columns) * _fieldWidthFactor;
  }

  String _formatOpeningQtyDisplay(double value) {
    if (value == 0) return '';
    final rounded = ItemQuantityInput.roundToPlaces(
      value,
      quantityDecimalPlaces,
    );
    return IndianDecimalInputFormatter.formatCleanedDecimal(
      ItemQuantityInput.formatStored(rounded, quantityDecimalPlaces),
    );
  }

  String _effectiveUnitId(String? selectedUnitId) {
    return selectedUnitId ?? baseUnitId ?? '';
  }

  void _onQtyUnitChanged({
    required TextEditingController controller,
    required String? currentUnitId,
    required String newUnitId,
    required ValueChanged<String> onUnitChanged,
    required ValueChanged<double> onBaseQtyChanged,
    required double Function(String text) parseDisplay,
    required String Function(double displayQty) formatDisplay,
  }) {
    if (baseUnitId == null) return;
    final fromUnitId = _effectiveUnitId(currentUnitId);
    final displayQty = parseDisplay(controller.text.trim());
    final baseQty = qtyInBaseUnit(
      qty: displayQty,
      qtyUnitId: fromUnitId,
      baseUnitId: baseUnitId!,
      secondaryUnitId: secondaryUnitId,
      baseToSecondaryRate: baseToSecondaryRate,
    );
    onUnitChanged(newUnitId);
    final newDisplay = qtyFromBaseUnit(
      baseQty: baseQty,
      displayUnitId: newUnitId,
      baseUnitId: baseUnitId!,
      secondaryUnitId: secondaryUnitId,
      baseToSecondaryRate: baseToSecondaryRate,
    );
    controller.text = formatDisplay(newDisplay);
    onBaseQtyChanged(baseQty);
  }

  void _onDisplayQtyChanged({
    required String text,
    required String? displayUnitId,
    required ValueChanged<double> onBaseQtyChanged,
    required double Function(String text) parseDisplay,
  }) {
    final parsed = parseDisplay(text);
    final displayQty = ItemQuantityInput.roundToPlaces(
      parsed,
      quantityDecimalPlaces,
    );
    if (baseUnitId == null) {
      onBaseQtyChanged(displayQty);
      return;
    }
    onBaseQtyChanged(
      qtyInBaseUnit(
        qty: displayQty,
        qtyUnitId: _effectiveUnitId(displayUnitId),
        baseUnitId: baseUnitId!,
        secondaryUnitId: secondaryUnitId,
        baseToSecondaryRate: baseToSecondaryRate,
      ),
    );
  }

  Widget _fieldSlot({
    required double width,
    required Widget child,
  }) {
    return ConstrainedBox(
      constraints: BoxConstraints.tightFor(width: width),
      child: child,
    );
  }

  Map<int, TableColumnWidth> _stockTableColumnWidths(double fieldWidth) {
    return {
      0: FixedColumnWidth(fieldWidth),
      1: FixedColumnWidth(FormSpacing.gutter),
      2: FixedColumnWidth(fieldWidth),
      3: FixedColumnWidth(FormSpacing.gutter),
      4: FixedColumnWidth(fieldWidth),
      5: FixedColumnWidth(FormSpacing.gutter),
      6: FixedColumnWidth(fieldWidth),
    };
  }

  Widget _buildOpeningStockField(double width) {
    return _stockFormField(
      width: width,
      label: 'Opening Stock',
      child: TextField(
        controller: openingQtyController,
        style: saleFieldTextStyle,
        decoration: buildFormControlDecoration(
          labelText: 'Opening Stock',
          suffix: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showOpeningBatchButton && onOpeningBatchTap != null)
                TextButton(
                  onPressed: onOpeningBatchTap,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Batch',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ItemQtyUnitSuffix(
                unitOptions: stockQtyUnitOptions,
                selectedUnitId: openingQtyUnitId,
                fallbackBaseUnitId: baseUnitId,
                onUnitSelected: (unitId) => _onQtyUnitChanged(
                  controller: openingQtyController,
                  currentUnitId: openingQtyUnitId,
                  newUnitId: unitId,
                  onUnitChanged: onOpeningQtyUnitChanged,
                  onBaseQtyChanged: onOpeningQtyChanged,
                  parseDisplay: parseIndianDecimalInput,
                  formatDisplay: _formatOpeningQtyDisplay,
                ),
              ),
            ],
          ),
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [_openingQtyFormatter],
        onChanged: (v) => _onDisplayQtyChanged(
          text: v,
          displayUnitId: openingQtyUnitId,
          onBaseQtyChanged: onOpeningQtyChanged,
          parseDisplay: parseIndianDecimalInput,
        ),
      ),
    );
  }

  Widget _buildAtPriceField(double width) {
    return _stockFormField(
      width: width,
      label: 'At Purchase Price',
      child: TextField(
        controller: openingPriceController,
        style: saleFieldTextStyle,
        decoration: buildFormControlDecoration(labelText: 'At Purchase Price'),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: _priceFormatters,
        onChanged: (v) {
          final parsed = parseIndianItemPriceInput(v);
          onOpeningPriceChanged(parsed);
          if (parsed == 0 && openingPriceController.text.isNotEmpty) {
            openingPriceController.text = '';
          }
        },
      ),
    );
  }

  Widget _buildAsOfDateField(double width) {
    return _stockFormField(
      width: width,
      label: 'As of Date',
      child: SaleEditableSingleDateField(
        datePickerKey: asOfDatePickerKey,
        selectedDate: asOfDate,
        onDateSelected: onAsOfDateSelected,
        decoration: buildFormControlDecoration(labelText: 'As of Date'),
      ),
    );
  }

  Widget _buildRackCapacityField(double width) {
    return _stockFormField(
      width: width,
      label: 'Rack Capacity',
      child: TextField(
        controller: rackCapacityController,
        style: saleFieldTextStyle,
        decoration: buildFormControlDecoration(labelText: 'Rack Capacity'),
        keyboardType: TextInputType.number,
        inputFormatters: _rackCapacityFormatters,
        onChanged: (v) =>
            onRackCapacityChanged(int.tryParse(v.trim()) ?? 0),
      ),
    );
  }

  Widget _buildMinStockField(double width) {
    return _stockFormField(
      width: width,
      label: 'Minimum Stock',
      child: TextField(
        controller: minStockController,
        style: saleFieldTextStyle,
        decoration: buildFormControlDecoration(
          labelText: 'Minimum Stock',
          suffix: ItemQtyUnitSuffix(
            unitOptions: stockQtyUnitOptions,
            selectedUnitId: minStockUnitId,
            fallbackBaseUnitId: baseUnitId,
            onUnitSelected: (unitId) => _onQtyUnitChanged(
              controller: minStockController,
              currentUnitId: minStockUnitId,
              newUnitId: unitId,
              onUnitChanged: onMinStockUnitChanged,
              onBaseQtyChanged: onMinStockChanged,
              parseDisplay: (t) => double.tryParse(t.trim()) ?? 0,
              formatDisplay: (v) => formatItemQtyFieldValue(
                v,
                decimalPlaces: quantityDecimalPlaces,
              ),
            ),
          ),
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: _minStockFormatters,
        onChanged: (v) => _onDisplayQtyChanged(
          text: v,
          displayUnitId: minStockUnitId,
          onBaseQtyChanged: onMinStockChanged,
          parseDisplay: (t) => double.tryParse(t.trim()) ?? 0,
        ),
      ),
    );
  }

  Widget _buildStockQtyRow(double maxWidth) {
    final narrow = maxWidth < FormSpacing.narrowBreakpoint;
    final fieldWidth = _stockFieldWidth(maxWidth, narrow: narrow);

    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildOpeningStockField(fieldWidth),
          const SizedBox(height: FormSpacing.row),
          _buildAtPriceField(fieldWidth),
          const SizedBox(height: FormSpacing.row),
          _buildAsOfDateField(fieldWidth),
          const SizedBox(height: FormSpacing.row),
          _buildMinStockField(fieldWidth),
        ],
      );
    }

    return Table(
      columnWidths: _stockTableColumnWidths(fieldWidth),
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      children: [
        TableRow(
          children: [
            _buildOpeningStockField(fieldWidth),
            const SizedBox.shrink(),
            _buildAtPriceField(fieldWidth),
            const SizedBox.shrink(),
            _buildAsOfDateField(fieldWidth),
            const SizedBox.shrink(),
            _buildMinStockField(fieldWidth),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final narrow = maxWidth < FormSpacing.narrowBreakpoint;
        final fieldWidth = _stockFieldWidth(maxWidth, narrow: narrow);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildStockQtyRow(maxWidth),
            const SizedBox(height: FormSpacing.section),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _fieldSlot(
                  width: fieldWidth,
                  child: RackShelfSection(
                    locationController: locationController,
                    employeeController: employeeController,
                    onLocationChanged: onLocationChanged,
                    locationId: rackLocationId,
                    photoUrl: rackPhotoUrl,
                    photoTakenAt: rackPhotoTakenAt,
                    lastUpdatedAt: rackLastUpdatedAt,
                    history: rackHistory,
                    onPhotoChanged: onRackPhotoChanged,
                    onHistoryRefresh: onRackHistoryRefresh,
                    pendingPhotoBytes: pendingRackPhotoBytes,
                    onPendingPhotoChanged: onPendingRackPhotoChanged,
                    pendingRawPhotoBytes: pendingRackPhotoRawBytes,
                    onPendingRawPhotoChanged: onPendingRackPhotoRawChanged,
                    initialRackLocation: initialRackLocation,
                    employeeError: rackEmployeeError,
                    onEmployeeChanged: onRackEmployeeChanged,
                    onRackPhotoUploaded: onRackPhotoUploaded,
                    onRackLocationSynced: onRackLocationSynced,
                  ),
                ),
                if (!narrow) const SizedBox(width: FormSpacing.gutter),
                _fieldSlot(
                  width: fieldWidth,
                  child: _buildRackCapacityField(fieldWidth),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
