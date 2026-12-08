import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:billing_baba/features/inventory/presentation/shared/expiry_date_input.dart';
import 'package:billing_baba/features/sales/application/sale_line_item_table_settings_provider.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/presentation/mobile/widgets/mobile_sale_form_widgets.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_bottom_sheet.dart';
import 'package:billing_baba/shared/widgets/mobile/mobile_option_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Field visibility for the shared mobile line-item editor.
///
/// Only enable fields that exist on the document's desktop line model.
class MobileDocumentLineEditFields {
  const MobileDocumentLineEditFields({
    this.showUnit = true,
    this.showDiscountPercent = false,
    this.showTaxPercent = true,
    this.showSerial = false,
    this.showBatch = false,
    this.showMrp = false,
    this.showDescription = true,
    this.showInclusiveExclusiveTax = false,
    this.showFreeQty = false,
    this.showCountReadOnly = false,
    this.countLabel = 'Count',
    this.showExpiry = false,
    this.expiryFormatId,
  });

  /// Sale / credit note / sale order / challan / estimate-proforma.
  static const sale = MobileDocumentLineEditFields(
    showDiscountPercent: true,
    showSerial: true,
    showBatch: true,
    showMrp: true,
  );

  /// Purchase / debit note / purchase order.
  static const purchase = MobileDocumentLineEditFields();

  /// Expense lines (no unit on model).
  static const expense = MobileDocumentLineEditFields(
    showUnit: false,
  );

  /// Items Table settings merged onto the sale line editor field set.
  static MobileDocumentLineEditFields saleFromTableSettings(
    SaleLineItemTableSettings table,
  ) {
    return MobileDocumentLineEditFields.sale.copyWithTableSettings(table);
  }

  /// Sale line editor fields gated by Item Settings (item-wise tax / discount).
  static MobileDocumentLineEditFields saleForTransaction({
    required SaleLineItemTableSettings table,
    required bool itemWiseTax,
    required bool itemWiseDiscount,
    required bool transactionWiseTax,
    required bool transactionWiseDiscount,
  }) {
    final merged = saleFromTableSettings(table);
    return MobileDocumentLineEditFields(
      showUnit: merged.showUnit,
      showDiscountPercent: itemWiseDiscount && !transactionWiseDiscount,
      showTaxPercent: itemWiseTax && !transactionWiseTax,
      showSerial: merged.showSerial,
      showBatch: merged.showBatch,
      showMrp: merged.showMrp,
      showDescription: merged.showDescription,
      showInclusiveExclusiveTax: merged.showInclusiveExclusiveTax,
      showFreeQty: merged.showFreeQty,
      showCountReadOnly: merged.showCountReadOnly,
      countLabel: merged.countLabel,
    );
  }

  /// Items Table settings merged onto the purchase line editor field set.
  static MobileDocumentLineEditFields purchaseFromTableSettings(
    PurchaseLineItemTableSettings table,
  ) {
    return MobileDocumentLineEditFields(
      showFreeQty: table.freeItemQuantity,
    );
  }

  /// Purchase line editor fields gated by Item Settings (item-wise tax).
  static MobileDocumentLineEditFields purchaseForTransaction({
    required PurchaseLineItemTableSettings table,
    required bool itemWiseTax,
    required bool transactionWiseTax,
    bool showExpiry = false,
    String? expiryFormatId,
  }) {
    final merged = purchaseFromTableSettings(table);
    return MobileDocumentLineEditFields(
      showFreeQty: merged.showFreeQty,
      showTaxPercent: itemWiseTax && !transactionWiseTax,
      showBatch: showExpiry,
      showExpiry: showExpiry,
      expiryFormatId: expiryFormatId,
    );
  }

  final bool showUnit;
  final bool showDiscountPercent;
  final bool showTaxPercent;
  final bool showSerial;
  final bool showBatch;
  final bool showMrp;
  final bool showDescription;
  final bool showInclusiveExclusiveTax;
  final bool showFreeQty;
  final bool showCountReadOnly;
  final String countLabel;

  /// Ask for an expiry date (business-wide expiry tracking).
  final bool showExpiry;

  /// Item-settings expiry date format (null = dd/mm/yyyy).
  final String? expiryFormatId;

  MobileDocumentLineEditFields copyWithTableSettings(
    SaleLineItemTableSettings table,
  ) {
    return MobileDocumentLineEditFields(
      showUnit: showUnit,
      showDiscountPercent: showDiscountPercent,
      showTaxPercent: showTaxPercent,
      showSerial: showSerial,
      showBatch: showBatch,
      showMrp: showMrp,
      showDescription: showDescription,
      showInclusiveExclusiveTax: table.allowInclusiveExclusiveTax,
      showFreeQty: table.freeItemQuantity,
      showCountReadOnly: table.countColumnEnabled,
      countLabel: table.countColumnLabel.isEmpty
          ? 'Count'
          : table.countColumnLabel,
      showExpiry: showExpiry,
      expiryFormatId: expiryFormatId,
    );
  }
}

/// Editable draft returned by [showMobileDocumentLineEditSheet].
class MobileDocumentLineEditDraft {
  const MobileDocumentLineEditDraft({
    required this.qty,
    required this.unit,
    required this.pricePerUnit,
    this.discountPercent = 0,
    this.taxPercent = 0,
    this.serialNo = '',
    this.batchNo = '',
    this.mrp = 0,
    this.description = '',
    this.priceIsTaxInclusive = true,
    this.freeQty = 0,
    this.packetCount = 0,
    this.expDate,
  });

  final double qty;
  final String unit;
  final double pricePerUnit;
  final double discountPercent;
  final double taxPercent;
  final String serialNo;
  final String batchNo;
  final double mrp;
  final String description;
  final bool priceIsTaxInclusive;
  final double freeQty;
  final double packetCount;
  final DateTime? expDate;
}

/// Opens a bottom sheet to edit line fields; returns updated draft or null.
Future<MobileDocumentLineEditDraft?> showMobileDocumentLineEditSheet({
  required BuildContext context,
  required String itemName,
  required MobileDocumentLineEditDraft initial,
  required MobileDocumentLineEditFields fields,
}) {
  return showMobileBottomSheet<MobileDocumentLineEditDraft>(
    context: context,
    title: itemName.isEmpty ? 'Edit Item' : itemName,
    heightFraction: 0.85,
    builder: (sheetContext) => _MobileDocumentLineEditBody(
      initial: initial,
      fields: fields,
    ),
  );
}

class _MobileDocumentLineEditBody extends StatefulWidget {
  const _MobileDocumentLineEditBody({
    required this.initial,
    required this.fields,
  });

  final MobileDocumentLineEditDraft initial;
  final MobileDocumentLineEditFields fields;

  @override
  State<_MobileDocumentLineEditBody> createState() =>
      _MobileDocumentLineEditBodyState();
}

class _MobileDocumentLineEditBodyState
    extends State<_MobileDocumentLineEditBody> {
  late final TextEditingController _qtyController;
  late final TextEditingController _rateController;
  late final TextEditingController _discountController;
  late final TextEditingController _taxController;
  late final TextEditingController _serialController;
  late final TextEditingController _batchController;
  late final TextEditingController _mrpController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _freeQtyController;
  late final TextEditingController _countDisplayController;
  late final TextEditingController _expiryController;
  late String _unit;
  late bool _priceIsTaxInclusive;
  late final double _packetCount;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _qtyController = TextEditingController(text: _formatNum(initial.qty));
    _rateController = TextEditingController(
      text: _formatNum(initial.pricePerUnit),
    );
    _discountController = TextEditingController(
      text: _formatNum(initial.discountPercent),
    );
    _taxController = TextEditingController(
      text: _formatNum(initial.taxPercent),
    );
    _serialController = TextEditingController(text: initial.serialNo);
    _batchController = TextEditingController(text: initial.batchNo);
    _mrpController = TextEditingController(text: _formatNum(initial.mrp));
    _descriptionController = TextEditingController(text: initial.description);
    _freeQtyController = TextEditingController(
      text: _formatNum(initial.freeQty),
    );
    _countDisplayController = TextEditingController(
      text: _formatNum(initial.packetCount),
    );
    _expiryController = TextEditingController(
      text: displayExpiry(initial.expDate, widget.fields.expiryFormatId),
    );
    _unit = initial.unit.isEmpty ? 'NONE' : initial.unit;
    _priceIsTaxInclusive = initial.priceIsTaxInclusive;
    _packetCount = initial.packetCount;
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _rateController.dispose();
    _discountController.dispose();
    _taxController.dispose();
    _serialController.dispose();
    _batchController.dispose();
    _mrpController.dispose();
    _descriptionController.dispose();
    _freeQtyController.dispose();
    _countDisplayController.dispose();
    _expiryController.dispose();
    super.dispose();
  }

  static String _formatNum(double value) {
    if (value == value.roundToDouble()) {
      return value.toStringAsFixed(0);
    }
    return value.toStringAsFixed(2);
  }

  double _parse(TextEditingController controller) =>
      double.tryParse(controller.text.trim()) ?? 0;

  void _apply() {
    Navigator.of(context).pop(
      MobileDocumentLineEditDraft(
        qty: _parse(_qtyController),
        unit: _unit,
        pricePerUnit: _parse(_rateController),
        discountPercent: _parse(_discountController),
        taxPercent: _parse(_taxController),
        serialNo: _serialController.text.trim(),
        batchNo: _batchController.text.trim(),
        mrp: _parse(_mrpController),
        description: _descriptionController.text.trim(),
        priceIsTaxInclusive: _priceIsTaxInclusive,
        freeQty: widget.fields.showFreeQty ? _parse(_freeQtyController) : 0,
        packetCount: _packetCount,
        expDate: _resolveExpiry(),
      ),
    );
  }

  /// Blank clears the date; an unparseable or past entry keeps the previous one.
  DateTime? _resolveExpiry() {
    if (!widget.fields.showExpiry) return widget.initial.expDate;
    final text = _expiryController.text.trim();
    if (text.isEmpty) return null;
    final parsed = parseTypedExpiry(text, isExpiry: true);
    // Unparseable or past entries are ignored; the previous date is kept.
    if (parsed == null || isPastExpiry(parsed)) return widget.initial.expDate;
    return parsed;
  }

  @override
  Widget build(BuildContext context) {
    final fields = widget.fields;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MobileSaleFormField(
          label: 'Quantity',
          controller: _qtyController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
          ],
        ),
        if (fields.showUnit) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSalePickerField(
            label: 'Unit',
            value: _unit,
            onTap: () async {
              final selected = await showMobileOptionSheet<String>(
                context: context,
                title: 'Unit',
                selected: _unit,
                options: [
                  for (final unit in SaleDropdownOptions.units)
                    MobileOption(value: unit, label: unit),
                ],
              );
              if (selected != null) setState(() => _unit = selected);
            },
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        MobileSaleFormField(
          label: 'Rate',
          controller: _rateController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
          ],
        ),
        if (fields.showInclusiveExclusiveTax) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSalePickerField(
            label: 'Rate type',
            value: _priceIsTaxInclusive ? 'With Tax' : 'Without Tax',
            onTap: () async {
              final selected = await showMobileOptionSheet<String>(
                context: context,
                title: 'Rate type',
                selected: _priceIsTaxInclusive ? 'With Tax' : 'Without Tax',
                options: const [
                  MobileOption(value: 'With Tax', label: 'With Tax'),
                  MobileOption(value: 'Without Tax', label: 'Without Tax'),
                ],
              );
              if (selected == null) return;
              setState(() {
                _priceIsTaxInclusive = selected == 'With Tax';
              });
            },
          ),
        ],
        if (fields.showFreeQty) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: 'Free Qty',
            controller: _freeQtyController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
            ],
          ),
        ],
        if (fields.showCountReadOnly) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: fields.countLabel,
            readOnly: true,
            controller: _countDisplayController,
          ),
        ],
        if (fields.showDiscountPercent) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: 'Discount %',
            controller: _discountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
            ],
          ),
        ],
        if (fields.showTaxPercent) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: 'Tax %',
            controller: _taxController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
            ],
          ),
        ],
        if (fields.showSerial) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: 'Serial No',
            controller: _serialController,
          ),
        ],
        if (fields.showBatch) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: 'Batch No',
            controller: _batchController,
          ),
        ],
        if (fields.showExpiry) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: 'Expiry date (${expiryHint(fields.expiryFormatId)})',
            controller: _expiryController,
            keyboardType: TextInputType.number,
            inputFormatters: [ExpiryDateMaskFormatter(fields.expiryFormatId)],
          ),
        ],
        if (fields.showMrp) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: 'MRP',
            controller: _mrpController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
            ],
          ),
        ],
        if (fields.showDescription) ...[
          const SizedBox(height: AppSpacing.md),
          MobileSaleFormField(
            label: 'Description',
            controller: _descriptionController,
            maxLines: 3,
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        FilledButton(
          onPressed: _apply,
          child: const Text('Apply'),
        ),
        SizedBox(height: MediaQuery.viewInsetsOf(context).bottom),
      ],
    );
  }
}
