import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/documents/application/document_number_preview.dart';
import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:billing_baba/features/sales/application/sale_invoice_settings_provider.dart';
import 'package:billing_baba/features/sales/application/sale_transaction_header_visibility.dart';
import 'package:billing_baba/features/sales/models/sale_invoice_form_model.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_generic_select_dropdown.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_single_date_picker.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_time_dropdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

final _posHeaderTimeFormat = DateFormat('hh:mm a');

const _headerLabelStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w500,
  height: 1.2,
  color: AppColors.textSecondary,
);

const _headerFieldRadius = AppRadius.sm;

/// Header for invoice no, order type, and date/time on the write panel.
class SalePanelDocumentHeader extends ConsumerStatefulWidget {
  const SalePanelDocumentHeader({
    required this.cartSessionKey,
    required this.invoiceDatePickerKey,
    super.key,
  });

  final String cartSessionKey;
  final GlobalKey<SaleSingleDatePickerAnchorState> invoiceDatePickerKey;

  @override
  ConsumerState<SalePanelDocumentHeader> createState() =>
      _SalePanelDocumentHeaderState();
}

class _SalePanelDocumentHeaderState extends ConsumerState<SalePanelDocumentHeader> {
  static const _topInset = 5.0;
  /// Standard sale field height minus 36% (~20% smaller than the prior header size).
  static const _controlHeight = saleFieldHeight * 0.64;
  static const _dropdownTriggerInset = 6.0;
  static const _labelLineHeight = 15.0;
  static const _sectionGap = AppSpacing.md;
  static const _invoiceWidthFraction = 0.28;
  static const _orderTypeWidthFraction = 0.26;
  static const _dateColumnWidth = 148.0;
  static const _minInvoiceWidth = 88.0;
  static const _maxInvoiceWidth = 132.0;
  static const _minOrderTypeWidth = 100.0;
  static const _maxOrderTypeWidth = 168.0;

  @override
  Widget build(BuildContext context) {
    final cartSessionKey = widget.cartSessionKey;
    final cart = ref.watch(posCartProvider(sessionKey: cartSessionKey));
    final notifier = ref.read(posCartProvider(sessionKey: cartSessionKey).notifier);
    final textTheme = Theme.of(context).textTheme;
    final orderType = cart.orderType;
    final headerVisibility = ref.watch(saleTransactionHeaderVisibilityProvider);
    final showInvoiceNumber = ref.watch(saleInvoiceBillNumberVisibleProvider);
    final allowManualInvoice = ref.watch(saleManualInvoiceNumberEnabledProvider);
    final allowEditDateTime = ref.watch(
      saleEditTransactionDateAndTimeEnabledProvider,
    );

    final preview = watchDocumentNumberPreview(ref, orderType.documentSeries);
    final isManual = cart.invoiceNumberMode == InvoiceNumberMode.manual;
    final displayNumber = resolveDocumentNumberDisplay(
      documentId: null,
      currentNumber: cart.invoiceNumber,
      preview: preview,
      forceAuto: !isManual,
    );
    final fieldValue = isManual ? cart.invoiceNumber : displayNumber;

    final orderTypeLabels = SaleScreenOrderType.dropdownOptions
        .map((type) => type.label)
        .toList();
    final orderTypeIcons = {
      for (final type in SaleScreenOrderType.dropdownOptions)
        type.label: type.menuIcon,
    };

    final documentDate = allowEditDateTime
        ? cart.effectiveDocumentDate
        : DateTime.now();
    final systemNow = DateTime.now();
    final invoiceTime = allowEditDateTime
        ? (cart.invoiceTime ?? TimeOfDay.fromDateTime(systemNow))
        : TimeOfDay.fromDateTime(systemNow);
    final dateLabel = formatSaleSingleDate(
      allowEditDateTime
          ? cart.effectiveDocumentDate
          : DateTime(systemNow.year, systemNow.month, systemNow.day),
    );
    final timeLabel = _posHeaderTimeFormat.format(systemNow);

    final showInvoiceField =
        showInvoiceNumber && headerVisibility.showInvoiceBillNumber;

    return Padding(
      padding: const EdgeInsets.only(top: _topInset),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          final invoiceWidth = (totalWidth * _invoiceWidthFraction).clamp(
            _minInvoiceWidth,
            _maxInvoiceWidth,
          );
          final orderTypeWidth = (totalWidth * _orderTypeWidthFraction).clamp(
            _minOrderTypeWidth,
            _maxOrderTypeWidth,
          );
          final reservedRight = _dateColumnWidth + _sectionGap;
          final reservedLeft =
              showInvoiceField ? invoiceWidth + _sectionGap : 0.0;
          final flexibleOrderTypeWidth = (totalWidth - reservedLeft - reservedRight)
              .clamp(_minOrderTypeWidth, double.infinity);
          final resolvedOrderTypeWidth = flexibleOrderTypeWidth > orderTypeWidth
              ? flexibleOrderTypeWidth
              : orderTypeWidth;

          final orderTypeField = _HeaderOutlinedField(
            height: _controlHeight,
            child: SaleGenericSelectDropdown(
              value: orderType.label,
              options: orderTypeLabels,
              optionIcons: orderTypeIcons,
              hintText: 'Select',
              highlight: SaleDropdownHighlight.blue,
              textAlign: TextAlign.start,
              compact: true,
              borderless: true,
              triggerHeight: _controlHeight - _dropdownTriggerInset,
              maxMenuHeight: 360,
              useRootOverlay: false,
              onSelected: (label) {
                  final selected = SaleScreenOrderType.dropdownOptions
                      .firstWhere((type) => type.label == label);
                  final applied = notifier.setOrderType(selected);
                  if (!applied && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          selected.partyRequiredMessage ??
                              'Select a customer first',
                        ),
                      ),
                    );
                  }
                },
              ),
            );

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showInvoiceField) ...[
                _DocumentHeaderFieldSlot(
                  width: invoiceWidth,
                  label: orderType.documentNumberLabel,
                  labelLineHeight: _labelLineHeight,
                  fieldHeight: _controlHeight,
                  child: _InvoiceNumberValue(
                    value: fieldValue,
                    readOnly: !allowManualInvoice,
                    fieldHeight: _controlHeight,
                    onChanged: allowManualInvoice
                        ? notifier.updateInvoiceNumberFromUser
                        : null,
                  ),
                ),
                const SizedBox(width: _sectionGap),
              ],
              Expanded(
                child: _DocumentHeaderFieldSlot(
                  width: resolvedOrderTypeWidth,
                  label: 'Order Type',
                  labelLineHeight: _labelLineHeight,
                  fieldHeight: _controlHeight,
                  child: orderTypeField,
                ),
              ),
              const SizedBox(width: _sectionGap),
              _DocumentHeaderDateTimeSlot(
                width: _dateColumnWidth,
                labelLineHeight: _labelLineHeight,
                fieldHeight: _controlHeight,
                invoiceDatePickerKey: widget.invoiceDatePickerKey,
                allowEditDateTime: allowEditDateTime,
                documentDate: documentDate,
                dateLabel: dateLabel,
                timeLabel: timeLabel,
                invoiceTime: invoiceTime,
                onDateSelected: notifier.updateInvoiceDate,
                onTimeSelected: notifier.updateInvoiceTime,
                textTheme: textTheme,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Rounded outlined control shell aligned with customer / sale form fields.
class _HeaderOutlinedField extends StatelessWidget {
  const _HeaderOutlinedField({
    required this.height,
    required this.child,
    this.filled = false,
  });

  final double height;
  final Widget child;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: SaleFieldChrome(
        compact: true,
        height: height,
        filled: filled,
        borderRadius: _headerFieldRadius,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

class _DocumentHeaderFieldSlot extends StatelessWidget {
  const _DocumentHeaderFieldSlot({
    required this.width,
    required this.label,
    required this.labelLineHeight,
    required this.fieldHeight,
    required this.child,
  });

  final double width;
  final String label;
  final double labelLineHeight;
  final double fieldHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: labelLineHeight,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Text(label, style: _headerLabelStyle),
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          SizedBox(
            height: fieldHeight,
            width: width,
            child: child,
          ),
        ],
      ),
    );
  }
}

class _DocumentHeaderDateTimeSlot extends StatelessWidget {
  const _DocumentHeaderDateTimeSlot({
    required this.width,
    required this.labelLineHeight,
    required this.fieldHeight,
    required this.invoiceDatePickerKey,
    required this.allowEditDateTime,
    required this.documentDate,
    required this.dateLabel,
    required this.timeLabel,
    required this.invoiceTime,
    required this.onDateSelected,
    required this.onTimeSelected,
    required this.textTheme,
  });

  final double width;
  final double labelLineHeight;
  final double fieldHeight;
  final GlobalKey<SaleSingleDatePickerAnchorState> invoiceDatePickerKey;
  final bool allowEditDateTime;
  final DateTime documentDate;
  final String dateLabel;
  final String timeLabel;
  final TimeOfDay invoiceTime;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<TimeOfDay> onTimeSelected;
  final TextTheme textTheme;

  TextStyle get _dateStyle =>
      (textTheme.labelLarge ?? const TextStyle()).copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        height: 1,
      );

  TextStyle get _timeStyle =>
      (textTheme.labelMedium ?? const TextStyle()).copyWith(
        fontSize: 12,
        color: AppColors.textSecondary,
        height: 1,
      );

  Widget _dateLine() {
    if (allowEditDateTime) {
      return SaleSingleDatePickerAnchor(
        key: invoiceDatePickerKey,
        selectedDate: documentDate,
        onDateSelected: onDateSelected,
        child: InkWell(
          onTap: () => invoiceDatePickerKey.currentState?.toggle(),
          borderRadius: AppRadius.smBorder,
          child: Text(
            dateLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _dateStyle,
          ),
        ),
      );
    }

    return Text(
      dateLabel,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.end,
      style: _dateStyle,
    );
  }

  Widget _timeLine() {
    if (allowEditDateTime) {
      return SizedBox(
        width: 88,
        height: saleCompactFieldHeight,
        child: SaleTimeDropdown(
          value: invoiceTime,
          compact: true,
          onSelected: onTimeSelected,
        ),
      );
    }

    return Text(
      timeLabel,
      maxLines: 1,
      textAlign: TextAlign.end,
      style: _timeStyle,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: labelLineHeight,
            child: Align(
              alignment: Alignment.bottomRight,
              child: _dateLine(),
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          SizedBox(
            height: fieldHeight,
            width: width,
            child: Align(
              alignment: Alignment.topRight,
              child: _timeLine(),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceNumberValue extends StatefulWidget {
  const _InvoiceNumberValue({
    required this.value,
    required this.readOnly,
    required this.fieldHeight,
    this.onChanged,
  });

  final String value;
  final bool readOnly;
  final double fieldHeight;
  final ValueChanged<String>? onChanged;

  @override
  State<_InvoiceNumberValue> createState() => _InvoiceNumberValueState();
}

class _InvoiceNumberValueState extends State<_InvoiceNumberValue> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant _InvoiceNumberValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const fontSize = 13.0;
    final fieldStyle = textTheme.titleMedium?.copyWith(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      height: 1,
    );

    return _HeaderOutlinedField(
      height: widget.fieldHeight,
      filled: widget.readOnly,
      child: Padding(
          padding: const EdgeInsets.only(left: 2),
          child: widget.readOnly
              ? Text(
                  widget.value,
                  style: fieldStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textHeightBehavior: const TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                  ),
                )
              : TextField(
                  controller: _controller,
                  style: fieldStyle,
                  strutStyle: const StrutStyle(
                    fontSize: fontSize,
                    height: 1,
                    leading: 0,
                    forceStrutHeight: true,
                  ),
                  maxLines: 1,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                  onChanged: widget.onChanged,
              ),
      ),
    );
  }
}
