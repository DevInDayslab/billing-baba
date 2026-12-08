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
import 'package:billing_baba/shared/widgets/forms/form_spacing.dart';
import 'package:billing_baba/shared/widgets/forms/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Stock tab — Opening Stock and Rack & Shelf section cards (Vyapar-style).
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
    required this.rackCapacityUnitId,
    required this.onOpeningQtyUnitChanged,
    required this.onMinStockUnitChanged,
    required this.onRackCapacityUnitChanged,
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
    this.itemId,
    this.godownId,
    this.rackCapacity = 0,
    this.onServerLocationIdResolved,
    this.decimalInputFormatter,
    required this.quantityDecimalPlaces,
    this.showOpeningBatchButton = false,
    this.onOpeningBatchTap,
    this.showOpeningSerialButton = false,
    this.openingBatchIncludesSerial = false,
    this.onOpeningSerialTap,
    this.openingSerialCount = 0,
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
  final String? rackCapacityUnitId;
  final ValueChanged<String> onOpeningQtyUnitChanged;
  final ValueChanged<String> onMinStockUnitChanged;
  final ValueChanged<String> onRackCapacityUnitChanged;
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
  final String? itemId;
  final String? godownId;
  final int rackCapacity;
  final ValueChanged<String>? onServerLocationIdResolved;
  final TextInputFormatter? decimalInputFormatter;
  final int quantityDecimalPlaces;
  final bool showOpeningBatchButton;
  final VoidCallback? onOpeningBatchTap;

  /// Serial-only items (no batch tracking) enter opening serials here; with
  /// batch tracking on, serials are entered per batch in the batch dialog.
  final bool showOpeningSerialButton;

  /// Batch dialog also collects serials (item has both trackings on).
  final bool openingBatchIncludesSerial;
  final VoidCallback? onOpeningSerialTap;
  final int openingSerialCount;

  static const EdgeInsets _cardPadding = EdgeInsets.all(12);

  /// Half of each Stock tab section column (span 6 of the 12-col reference).
  static const double _stockTabInputWidthFactor = 0.5;

  static double get _stockTabInputWidth =>
      FormSpacing.contentColumnWidth *
      6 /
      FormSpacing.columns *
      _stockTabInputWidthFactor;

  static const List<TextInputFormatter> _priceFormatters = [
    indianItemPriceInputFormatter,
  ];

  TextInputFormatter get _qtyFormatter => IndianDecimalInputFormatter(
    maxDecimalDigits: quantityDecimalPlaces,
    maxWholeDigitCount: ItemQuantityLimits.maxWholeDigits,
    maxAmount: ItemQuantityLimits.maxQuantity,
  );

  static const TextInputFormatter _rackCapacityFormatter =
      IndianDecimalInputFormatter(
        maxDecimalDigits: 0,
        maxWholeDigitCount: ItemQuantityLimits.maxWholeDigits,
        maxAmount: ItemQuantityLimits.maxQuantity,
      );

  Widget _floatingField({
    required String label,
    required Widget child,
  }) {
    return SizedBox(
      width: _stockTabInputWidth,
      child: AppFormField(
        label: label,
        floatingLabel: true,
        child: child,
      ),
    );
  }

  String _formatQtyDisplay(double value) {
    if (value == 0) return '';
    final rounded = ItemQuantityInput.roundToPlaces(
      value,
      quantityDecimalPlaces,
    );
    return IndianDecimalInputFormatter.formatCleanedDecimal(
      ItemQuantityInput.formatStored(rounded, quantityDecimalPlaces),
    );
  }

  String _formatRackCapacityDisplay(double value) {
    if (value == 0) return '';
    final whole = value.round();
    return IndianDecimalInputFormatter.formatCleanedDecimal(whole.toString());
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
    required String Function(double displayQty) formatDisplay,
  }) {
    if (baseUnitId == null) return;
    final fromUnitId = _effectiveUnitId(currentUnitId);
    final displayQty = parseIndianDecimalInput(controller.text.trim());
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
  }) {
    final parsed = parseIndianDecimalInput(text);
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

  void _onRackCapacityDisplayChanged(String text, String? displayUnitId) {
    final parsed = parseIndianDecimalInput(text);
    final displayQty = parsed.round();
    if (baseUnitId == null) {
      onRackCapacityChanged(displayQty);
      return;
    }
    final baseQty = qtyInBaseUnit(
      qty: displayQty.toDouble(),
      qtyUnitId: _effectiveUnitId(displayUnitId),
      baseUnitId: baseUnitId!,
      secondaryUnitId: secondaryUnitId,
      baseToSecondaryRate: baseToSecondaryRate,
    );
    onRackCapacityChanged(baseQty.round());
  }

  void _onRackCapacityUnitChanged(String unitId) {
    _onQtyUnitChanged(
      controller: rackCapacityController,
      currentUnitId: rackCapacityUnitId,
      newUnitId: unitId,
      onUnitChanged: onRackCapacityUnitChanged,
      onBaseQtyChanged: (base) => onRackCapacityChanged(base.round()),
      formatDisplay: _formatRackCapacityDisplay,
    );
  }

  Widget _buildOpeningStockSection() {
    return FormSection(
      title: 'Opening Stock',
      padding: _cardPadding,
      hugWidth: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _floatingField(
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
                    if (showOpeningSerialButton && onOpeningSerialTap != null)
                      TextButton(
                        onPressed: onOpeningSerialTap,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Serial No.',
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
                        formatDisplay: _formatQtyDisplay,
                      ),
                    ),
                  ],
                ),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_qtyFormatter],
              onChanged: (v) => _onDisplayQtyChanged(
                text: v,
                displayUnitId: openingQtyUnitId,
                onBaseQtyChanged: onOpeningQtyChanged,
              ),
            ),
          ),
          if (showOpeningBatchButton && onOpeningBatchTap != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: onOpeningBatchTap,
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  openingBatchIncludesSerial
                      ? 'Add batch & serial details'
                      : 'Add batch details (batch no., expiry)',
                ),
              ),
            ),
          ],
          if (showOpeningSerialButton &&
              onOpeningSerialTap != null &&
              !(showOpeningBatchButton && onOpeningBatchTap != null)) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: onOpeningSerialTap,
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  openingSerialCount > 0
                      ? 'Serial numbers ($openingSerialCount)'
                      : 'Add serial numbers',
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          _floatingField(
            label: 'At Purchase Price',
            child: TextField(
              controller: openingPriceController,
              style: saleFieldTextStyle,
              decoration: buildFormControlDecoration(
                labelText: 'At Purchase Price',
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: _priceFormatters,
              onChanged: (v) {
                final parsed = parseIndianItemPriceInput(v);
                onOpeningPriceChanged(parsed);
                if (parsed == 0 && openingPriceController.text.isNotEmpty) {
                  openingPriceController.text = '';
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          _floatingField(
            label: 'As of Date',
            child: SaleEditableSingleDateField(
              datePickerKey: asOfDatePickerKey,
              selectedDate: asOfDate,
              onDateSelected: onAsOfDateSelected,
              decoration: buildFormControlDecoration(labelText: 'As of Date'),
            ),
          ),
          const SizedBox(height: 12),
          _floatingField(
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
                    formatDisplay: _formatQtyDisplay,
                  ),
                ),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_qtyFormatter],
              onChanged: (v) => _onDisplayQtyChanged(
                text: v,
                displayUnitId: minStockUnitId,
                onBaseQtyChanged: onMinStockChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRackShelfSection() {
    return FormSection(
      title: 'Rack & Shelf',
      padding: _cardPadding,
      hugWidth: true,
      child: RackShelfSection(
        stockTabInputWidth: _stockTabInputWidth,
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
        itemId: itemId,
        godownId: godownId,
        rackCapacity: rackCapacity,
        onServerLocationIdResolved: onServerLocationIdResolved,
        rackCapacityController: rackCapacityController,
        onRackCapacityChanged: onRackCapacityChanged,
        rackCapacityUnitOptions: stockQtyUnitOptions,
        baseUnitId: baseUnitId,
        secondaryUnitId: secondaryUnitId,
        baseToSecondaryRate: baseToSecondaryRate,
        rackCapacityUnitId: rackCapacityUnitId,
        onRackCapacityUnitSelected: _onRackCapacityUnitChanged,
        onRackCapacityDisplayChanged: _onRackCapacityDisplayChanged,
        rackCapacityInputFormatter: _rackCapacityFormatter,
        formatRackCapacityDisplay: _formatRackCapacityDisplay,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stackVertically =
            constraints.maxWidth < FormSpacing.narrowBreakpoint;
        if (stackVertically) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildOpeningStockSection(),
              const SizedBox(height: 12),
              _buildRackShelfSection(),
            ],
          );
        }

        return SizedBox(
          width: constraints.maxWidth,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildOpeningStockSection(),
              const SizedBox(width: FormSpacing.gutter),
              _buildRackShelfSection(),
            ],
          ),
        );
      },
    );
  }
}
