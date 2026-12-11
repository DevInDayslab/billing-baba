import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/presentation/shared/expiry_date_text_field.dart';
import 'package:billing_baba/features/purchases/application/add_purchase_form_provider.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:billing_baba/features/sales/application/sale_line_item_column_visibility_provider.dart';
import 'package:billing_baba/features/sales/application/sale_line_item_table_settings_provider.dart';
import 'package:billing_baba/features/purchases/models/purchase_bill_form_model.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/compact_number_field.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/purchase_item_name_autocomplete_field.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_dropdown_options.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/shared/forms/transaction_form_validation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

const _cardBorder = Color(0xFFE0E0E0);
const _headerBackground = Color(0xFFF5F5F5);
const _rowHeight = 48.0;
const _addRowColor = Color(0xFF1565C0);
const _rowHorizontalPadding = 12.0;

const _indexColWidth = 28.0;
const _deleteColWidth = 28.0;
const _qtyColWidth = 72.0;
const _freeQtyColWidth = 72.0;
const _unitColWidth = 80.0;
const _priceColWidth = 100.0;
const _priceTaxModeWidth = 92.0;
const _taxPercentColWidth = 72.0;
const _taxAmtColWidth = 88.0;
const _amountColWidth = 96.0;
const _colGap = 6.0;
const _itemFlex = 2;
const _descriptionFlex = 2;

/// Below this width the table scrolls horizontally instead of crushing columns.
const _minLineItemsTableWidth = 1020.0;
const _batchColWidth = 96.0;
const _expColWidth = 88.0;
const _expiryColsExtraWidth = _batchColWidth + _expColWidth + 2 * _colGap;

class PurchaseLineItemsTable extends ConsumerWidget {
  const PurchaseLineItemsTable({this.embedded = false, this.billId, super.key});

  final bool embedded;
  final String? billId;

  static final _amountFormat = NumberFormat('#,##0.00', 'en_IN');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final form = ref.watch(addPurchaseFormProvider(billId: billId));
    final notifier = ref.read(addPurchaseFormProvider(billId: billId).notifier);
    final showFreeQty = ref
        .watch(purchaseLineItemTableSettingsProvider)
        .freeItemQuantity;
    final showExpiry = ref.watch(expiryTrackingEnabledProvider);
    final minTableWidth =
        _minLineItemsTableWidth + (showExpiry ? _expiryColsExtraWidth : 0);

    final tableContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final tableColumn = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _LineItemsHeader(billId: billId),
                const Divider(height: 1, color: _cardBorder),
                for (var i = 0; i < form.items.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: _cardBorder),
                  _LineItemRow(
                    index: i,
                    item: form.items[i],
                    billId: billId,
                  ),
                ],
                if (form.lineItemsHasError)
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 4, 12, 0),
                    child: Text(
                      kLineItemsValidationMessage,
                      style: TextStyle(
                        fontSize: 11,
                        color: saleFieldErrorColor,
                      ),
                    ),
                  ),
                const Divider(height: 1, color: _cardBorder),
                _TotalsRow(
                  totalQty: form.totalQty,
                  totalTax: form.totalTax,
                  showTaxTotals: form.items.any(
                    (item) => item.priceIsTaxInclusive,
                  ),
                  showFreeQty: showFreeQty,
                  showExpiry: showExpiry,
                ),
                const Divider(height: 1, color: _cardBorder),
                _PaymentSummaryRow(
                  grandTotal: form.grandTotal,
                  paidAmount: form.paymentAmount,
                  balanceAmount: form.balanceAmount,
                  onPaidChanged: notifier.updatePaymentAmount,
                ),
              ],
            );

            if (constraints.maxWidth < minTableWidth) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: minTableWidth,
                  child: tableColumn,
                ),
              );
            }

            return tableColumn;
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: notifier.addLineItem,
              style: TextButton.styleFrom(
                foregroundColor: _addRowColor,
                padding: const EdgeInsets.symmetric(vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                '+ ADD ROW',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ],
    );

    if (embedded) return tableContent;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: _cardBorder),
        borderRadius: AppRadius.lgBorder,
      ),
      child: tableContent,
    );
  }
}

class _LineItemsTableRow extends StatelessWidget {
  const _LineItemsTableRow({
    required this.children,
    this.showFreeQty = false,
    this.showExpiry = false,
  });

  final List<Widget> children;
  final bool showFreeQty;
  final bool showExpiry;

  @override
  Widget build(BuildContext context) {
    final expectedLength = (showFreeQty ? 11 : 10) + (showExpiry ? 2 : 0);
    assert(
      children.length == expectedLength,
      'Purchase line items table row must have $expectedLength children',
    );

    var index = 0;
    Widget nextChild() => children[index++];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: _rowHorizontalPadding),
      child: Row(
        children: [
          SizedBox(width: _indexColWidth, child: nextChild()),
          const SizedBox(width: _colGap),
          SizedBox(width: _deleteColWidth, child: nextChild()),
          const SizedBox(width: _colGap),
          Expanded(flex: _itemFlex, child: nextChild()),
          const SizedBox(width: _colGap),
          Expanded(flex: _descriptionFlex, child: nextChild()),
          if (showExpiry) ...[
            const SizedBox(width: _colGap),
            SizedBox(width: _batchColWidth, child: nextChild()),
            const SizedBox(width: _colGap),
            SizedBox(width: _expColWidth, child: nextChild()),
          ],
          const SizedBox(width: _colGap),
          SizedBox(width: _qtyColWidth, child: nextChild()),
          if (showFreeQty) ...[
            const SizedBox(width: _colGap),
            SizedBox(width: _freeQtyColWidth, child: nextChild()),
          ],
          const SizedBox(width: _colGap),
          SizedBox(width: _unitColWidth, child: nextChild()),
          const SizedBox(width: _colGap),
          SizedBox(
            width: _priceColWidth + _priceTaxModeWidth + 2,
            child: nextChild(),
          ),
          const SizedBox(width: _colGap),
          SizedBox(width: _taxPercentColWidth, child: nextChild()),
          const SizedBox(width: _colGap),
          SizedBox(width: _taxAmtColWidth, child: nextChild()),
          const SizedBox(width: _colGap),
          SizedBox(width: _amountColWidth, child: nextChild()),
        ],
      ),
    );
  }
}

class _LineItemsHeader extends ConsumerWidget {
  const _LineItemsHeader({this.billId});

  final String? billId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(addPurchaseFormProvider(billId: billId).notifier);
    final showFreeQty = ref
        .watch(purchaseLineItemTableSettingsProvider)
        .freeItemQuantity;
    final showItemWiseTax = ref.watch(itemWiseTaxOnLineItemsProvider);
    final showExpiry = ref.watch(expiryTrackingEnabledProvider);

    return Container(
      color: _headerBackground,
      height: _rowHeight,
      child: _LineItemsTableRow(
        showFreeQty: showFreeQty,
        showExpiry: showExpiry,
        children: [
          const Text('#', style: _headerStyle),
          const SizedBox.shrink(),
          const Text('ITEM', style: _headerStyle),
          const Text('DESCRIPTION', style: _headerStyle),
          if (showExpiry) ...const [
            Text('BATCH NO.', style: _headerStyle),
            Text('EXP. DATE', style: _headerStyle),
          ],
          const Text('QTY', style: _headerStyle),
          if (showFreeQty)
            const Text(
              'FREE QTY',
              style: _headerStyle,
              overflow: TextOverflow.ellipsis,
            ),
          const Text('UNIT', style: _headerStyle),
          const Text(
            'PRICE/UNIT',
            style: _headerStyle,
            overflow: TextOverflow.ellipsis,
          ),
          if (showItemWiseTax)
            _TaxPercentHeaderCell(
              onSelected: (value) => notifier.applyTaxPercentToAllLines(
                saleTaxSlabs[value] ?? 0,
              ),
            )
          else
            const SizedBox.shrink(),
          if (showItemWiseTax)
            const Text(
              'TAX AMT',
              style: _headerStyle,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
            )
          else
            const SizedBox.shrink(),
          const Text(
            'AMOUNT',
            style: _headerStyle,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  static const _headerStyle = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
    color: Color(0xFF1F2A44),
  );
}

class _TaxPercentHeaderCell extends StatelessWidget {
  const _TaxPercentHeaderCell({required this.onSelected});

  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Apply tax rate to all rows',
      child: SaleGenericSelectDropdown(
        value: '',
        options: SaleDropdownOptions.taxSlabs,
        hintText: 'TAX %',
        compact: true,
        borderless: true,
        minMenuWidth: 88,
        onSelected: onSelected,
      ),
    );
  }
}

class _TotalsRow extends StatelessWidget {
  const _TotalsRow({
    required this.totalQty,
    required this.totalTax,
    required this.showTaxTotals,
    this.showFreeQty = false,
    this.showExpiry = false,
  });

  final double totalQty;
  final double totalTax;
  final bool showTaxTotals;
  final bool showFreeQty;
  final bool showExpiry;

  static const _valueStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _headerBackground,
      height: _rowHeight,
      child: _LineItemsTableRow(
        showFreeQty: showFreeQty,
        showExpiry: showExpiry,
        children: [
          const SizedBox.shrink(),
          const SizedBox.shrink(),
          const Text(
            'TOTAL',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
            softWrap: false,
            overflow: TextOverflow.visible,
          ),
          const SizedBox.shrink(),
          if (showExpiry) ...const [SizedBox.shrink(), SizedBox.shrink()],
          Text(
            totalQty == 0 ? '0' : totalQty.toString(),
            style: _valueStyle,
          ),
          if (showFreeQty) const SizedBox.shrink(),
          const SizedBox.shrink(),
          const SizedBox.shrink(),
          const SizedBox.shrink(),
          Text(
            showTaxTotals
                ? PurchaseLineItemsTable._amountFormat.format(totalTax)
                : '',
            textAlign: TextAlign.right,
            style: _valueStyle,
          ),
          const SizedBox.shrink(),
        ],
      ),
    );
  }
}

class _PaymentSummaryRow extends StatefulWidget {
  const _PaymentSummaryRow({
    required this.grandTotal,
    required this.paidAmount,
    required this.balanceAmount,
    required this.onPaidChanged,
  });

  final double grandTotal;
  final double paidAmount;
  final double balanceAmount;
  final ValueChanged<double> onPaidChanged;

  @override
  State<_PaymentSummaryRow> createState() => _PaymentSummaryRowState();
}

class _PaymentSummaryRowState extends State<_PaymentSummaryRow> {
  late final TextEditingController _paidController;

  @override
  void initState() {
    super.initState();
    _paidController = TextEditingController(
      text: widget.paidAmount == 0 ? '0' : widget.paidAmount.toString(),
    );
  }

  @override
  void didUpdateWidget(_PaymentSummaryRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newText = widget.paidAmount == 0 ? '0' : widget.paidAmount.toString();
    if (widget.paidAmount != oldWidget.paidAmount &&
        newText != _paidController.text) {
      _paidController.text = newText;
    }
  }

  @override
  void dispose() {
    _paidController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _headerBackground,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          const Spacer(),
          _SummaryCell(
            label: 'Total',
            value: PurchaseLineItemsTable._amountFormat.format(
              widget.grandTotal,
            ),
            emphasized: true,
          ),
          const SizedBox(width: 16),
          _SummaryCell(
            label: 'Paid',
            child: SizedBox(
              width: 88,
              child: SaleTextField(
                controller: _paidController,
                compact: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                ],
                onChanged: (text) =>
                    widget.onPaidChanged(double.tryParse(text) ?? 0),
              ),
            ),
          ),
          const SizedBox(width: 16),
          _SummaryCell(
            label: 'Balance',
            value: PurchaseLineItemsTable._amountFormat.format(
              widget.balanceAmount,
            ),
            emphasized: true,
          ),
        ],
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({
    required this.label,
    this.value,
    this.child,
    this.emphasized = false,
  });

  final String label;
  final String? value;
  final Widget? child;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        child ??
            Text(
              value ?? '',
              style: TextStyle(
                fontSize: emphasized ? 14 : 13,
                fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
      ],
    );
  }
}

class _LineItemRow extends ConsumerWidget {
  const _LineItemRow({
    required this.index,
    required this.item,
    this.billId,
  });

  final int index;
  final PurchaseLineItem item;
  final String? billId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(addPurchaseFormProvider(billId: billId).notifier);
    final showFreeQty = ref
        .watch(purchaseLineItemTableSettingsProvider)
        .freeItemQuantity;
    final showItemWiseTax = ref.watch(itemWiseTaxOnLineItemsProvider);
    final showExpiry = ref.watch(expiryTrackingEnabledProvider);

    return SizedBox(
      height: _rowHeight,
      child: _LineItemsTableRow(
        showFreeQty: showFreeQty,
        showExpiry: showExpiry,
        children: [
          Text(
            '${index + 1}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          SizedBox(
            width: _deleteColWidth,
            height: 28,
            child: IconButton(
              onPressed: () => notifier.removeLineItem(index),
              icon: const Icon(
                Icons.delete_outline,
                size: 16,
                color: AppColors.error,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              tooltip: 'Delete row',
            ),
          ),
          PurchaseItemNameAutocompleteField(
            value: item.itemName,
            onChanged: (value) => notifier.updateLineItem(
              index,
              item.copyWith(itemName: value),
            ),
            onItemSelected: (SaleItemOption catalogItem) =>
                notifier.selectCatalogItem(index, catalogItem),
          ),
          _CompactTextField(
            initialValue: item.description,
            hintText: 'Description',
            onChanged: (value) => notifier.updateLineItem(
              index,
              item.copyWith(description: value),
            ),
          ),
          if (showExpiry) ...[
            _CompactTextField(
              initialValue: item.batchNo,
              hintText: 'Batch',
              onChanged: (value) => notifier.updateLineItem(
                index,
                item.copyWith(batchNo: value),
              ),
            ),
            ExpiryDateTextField(
              value: item.expDate,
              formatId: ref
                  .watch(itemSettingsProvider)
                  .value
                  ?.vyapar
                  .batchExpDateFormatId,
              onChanged: (date) => notifier.updateLineItem(
                index,
                date == null
                    ? item.copyWith(clearExpDate: true)
                    : item.copyWith(expDate: date),
              ),
            ),
          ],
          CompactNumberField(
            value: item.qty,
            hintText: '0',
            integerOnly: true,
            selectAllOnFocus: false,
            onChanged: (value) => notifier.updateLineItem(
              index,
              item.copyWith(qty: value),
            ),
          ),
          if (showFreeQty)
            CompactNumberField(
              value: item.freeQty,
              hintText: '0',
              integerOnly: true,
              selectAllOnFocus: false,
              onChanged: (value) => notifier.updateLineItem(
                index,
                item.copyWith(freeQty: value),
              ),
            ),
          SaleGenericSelectDropdown(
            value: item.unit,
            options: SaleDropdownOptions.units,
            hintText: 'UNIT',
            highlight: SaleDropdownHighlight.red,
            compact: true,
            minMenuWidth: 88,
            onSelected: (value) => notifier.updateLineItem(
              index,
              item.copyWith(unit: value),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: CompactNumberField(
                  value: item.pricePerUnit,
                  hintText: '0',
                  selectAllOnFocus: false,
                  onChanged: (value) => notifier.updateLineItem(
                    index,
                    item.copyWith(pricePerUnit: value),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              SizedBox(
                width: _priceTaxModeWidth,
                child: SaleGenericSelectDropdown(
                  value: item.priceIsTaxInclusive ? 'With Tax' : 'Without Tax',
                  options: purchasePriceTaxModes,
                  hintText: '',
                  highlight: SaleDropdownHighlight.red,
                  compact: true,
                  minMenuWidth: 132,
                  onSelected: (value) {
                    final withTax = value == 'With Tax';
                    notifier.updateLineItem(
                      index,
                      item.copyWith(
                        priceIsTaxInclusive: withTax,
                        taxPercent: withTax ? item.taxPercent : 0,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          if (showItemWiseTax)
            _TaxPercentCell(
              enabled: item.priceIsTaxInclusive,
              taxPercent: item.taxPercent,
              onSelected: (value) => notifier.updateLineItem(
                index,
                item.copyWith(taxPercent: saleTaxSlabs[value] ?? 0),
              ),
            )
          else
            const SizedBox.shrink(),
          if (showItemWiseTax)
            Text(
              item.priceIsTaxInclusive
                  ? PurchaseLineItemsTable._amountFormat.format(item.lineTax)
                  : '',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                color: item.priceIsTaxInclusive
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
            )
          else
            const SizedBox.shrink(),
          Text(
            PurchaseLineItemsTable._amountFormat.format(item.amount),
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _TaxPercentCell extends StatelessWidget {
  const _TaxPercentCell({
    required this.enabled,
    required this.taxPercent,
    required this.onSelected,
  });

  final bool enabled;
  final double taxPercent;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: SaleGenericSelectDropdown(
          value: enabled ? taxLabelForPurchasePercent(taxPercent) : '',
          options: SaleDropdownOptions.taxSlabs,
          hintText: 'TAX',
          highlight: SaleDropdownHighlight.red,
          compact: true,
          minMenuWidth: 88,
          onSelected: onSelected,
        ),
      ),
    );
  }
}

class _CompactTextField extends StatefulWidget {
  const _CompactTextField({
    required this.initialValue,
    required this.onChanged,
    this.hintText,
  });

  final String initialValue;
  final ValueChanged<String> onChanged;
  final String? hintText;

  @override
  State<_CompactTextField> createState() => _CompactTextFieldState();
}

class _CompactTextFieldState extends State<_CompactTextField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(_CompactTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != oldWidget.initialValue &&
        widget.initialValue != _controller.text) {
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SaleTextField(
      controller: _controller,
      hint: widget.hintText,
      compact: true,
      onChanged: widget.onChanged,
    );
  }
}
