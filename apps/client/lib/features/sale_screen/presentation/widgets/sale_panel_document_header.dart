import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/collaboration/domain/models/permission_module.dart';
import 'package:billing_baba/features/collaboration/permissions/permission_extensions.dart';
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
import 'package:billing_baba/rui/rui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

final _posHeaderTimeFormat = DateFormat('h:mm a');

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
  double get _compactHeight => RuiMetrics.compactControlHeight;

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
      documentId: cart.editingDocumentId,
      currentNumber: cart.invoiceNumber,
      preview: preview,
      forceAuto: !isManual,
    );
    final fieldValue = isManual ? cart.invoiceNumber : displayNumber;

    final orderTypeLabels = SaleScreenOrderType.dropdownOptions
        .where((type) {
          if (type != SaleScreenOrderType.saleReturn) return true;
          return ref.canCreate(PermissionModule.creditNote);
        })
        .map((type) => type.label)
        .toList();
    final orderTypeIcons = {
      for (final type in SaleScreenOrderType.dropdownOptions.where((type) {
        if (type != SaleScreenOrderType.saleReturn) return true;
        return ref.canCreate(PermissionModule.creditNote);
      }))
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
    final timeLabel = allowEditDateTime
        ? _posHeaderTimeFormat.format(
            DateTime(
              systemNow.year,
              systemNow.month,
              systemNow.day,
              invoiceTime.hour,
              invoiceTime.minute,
            ),
          )
        : _posHeaderTimeFormat.format(systemNow);

    final showInvoiceField =
        showInvoiceNumber && headerVisibility.showInvoiceBillNumber;

    final dateStyle = (textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: RuiMetrics.dateTimeRowFontSize,
      fontWeight: FontWeight.w600,
      height: 1,
      color: AppColors.textPrimary,
    );
    final timeStyle = dateStyle;

    Widget buildDateRow() {
      final dateText = Text(
        dateLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: dateStyle,
      );
      if (!allowEditDateTime) {
        return RuiDateTimeRow(
          icon: Icons.calendar_today_outlined,
          child: dateText,
        );
      }
      return RuiDateTimeRow(
        icon: Icons.calendar_today_outlined,
        interactive: true,
        onTap: () => widget.invoiceDatePickerKey.currentState?.toggle(),
        child: SaleSingleDatePickerAnchor(
          key: widget.invoiceDatePickerKey,
          selectedDate: documentDate,
          onDateSelected: notifier.updateInvoiceDate,
          child: dateText,
        ),
      );
    }

    Widget buildTimeRow() {
      final timeText = Text(
        timeLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: timeStyle,
      );
      if (allowEditDateTime) {
        return RuiDateTimeRow(
          icon: Icons.schedule_outlined,
          interactive: true,
          onTap: () async {
            final picked = await showSaleDigitalTimePicker(
              context,
              initialTime: invoiceTime,
            );
            if (picked != null) {
              notifier.updateInvoiceTime(picked);
            }
          },
          child: timeText,
        );
      }
      return RuiDateTimeRow(
        icon: Icons.schedule_outlined,
        child: timeText,
      );
    }

    return RuiPosHeaderGrid(
        invoiceLabel: showInvoiceField ? orderType.documentNumberLabel : null,
        invoiceControl: showInvoiceField
            ? _InvoiceNumberValue(
                value: fieldValue,
                readOnly: !allowManualInvoice,
                onChanged: allowManualInvoice
                    ? notifier.updateInvoiceNumberFromUser
                    : null,
              )
            : null,
        orderTypeControl: RuiOutlinedSurface(
          height: _compactHeight,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: SaleGenericSelectDropdown(
            value: orderType.label,
            options: orderTypeLabels,
            optionIcons: orderTypeIcons,
            hintText: 'Select',
            highlight: SaleDropdownHighlight.blue,
            textAlign: TextAlign.start,
            compact: true,
            borderless: true,
            triggerHeight: _compactHeight,
            maxMenuHeight: 360,
            useRootOverlay: true,
            onSelected: (label) {
              if (cart.isEditingExistingDocument) return;
              final selected = SaleScreenOrderType.dropdownOptions
                  .firstWhere((type) => type.label == label);
              if (selected == SaleScreenOrderType.saleReturn &&
                  !ref.canCreate(PermissionModule.creditNote)) {
                return;
              }
              notifier.setOrderType(selected);
            },
          ),
        ),
        dateTimeControl: RuiDateTimePanel(
          date: buildDateRow(),
          time: buildTimeRow(),
        ),
      );
  }
}

class _InvoiceNumberValue extends StatefulWidget {
  const _InvoiceNumberValue({
    required this.value,
    required this.readOnly,
    this.onChanged,
  });

  final String value;
  final bool readOnly;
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
    const fontSize = 13.0;
    const textHeightBehavior = TextHeightBehavior(
      applyHeightToFirstAscent: false,
      applyHeightToLastDescent: false,
    );
    const fieldHeight = RuiMetrics.compactControlHeight;
    const fieldStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      height: 1,
      color: AppColors.textPrimary,
    );
    // Same TextField chrome for read-only and editable so toggling manual invoice
    // does not swap widgets and shift vertical alignment.
    const invoiceNumberTextNudgeUp = -1.0;
    final contentPadding = saleSingleLineFieldPadding(
      fieldHeight: fieldHeight,
      fontSize: fontSize,
      nudgeUp: invoiceNumberTextNudgeUp,
    );

    final valueChild = TextField(
      controller: _controller,
      readOnly: widget.readOnly,
      enableInteractiveSelection: !widget.readOnly,
      style: fieldStyle,
      strutStyle: const StrutStyle(
        fontSize: fontSize,
        height: 1,
        forceStrutHeight: true,
        leading: 0,
      ),
      maxLines: 1,
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        isDense: true,
        contentPadding: contentPadding,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        filled: false,
      ),
      onChanged: widget.readOnly ? null : widget.onChanged,
    );

    return RuiOutlinedSurface(
      height: fieldHeight,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
      child: DefaultTextHeightBehavior(
        textHeightBehavior: textHeightBehavior,
        child: valueChild,
      ),
    );
  }
}
