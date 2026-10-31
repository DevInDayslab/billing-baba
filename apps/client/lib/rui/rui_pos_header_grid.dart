import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/rui/rui_metrics.dart';
import 'package:flutter/material.dart';

/// Grey label above POS header controls (reference typography).
class RuiHeaderLabel extends StatelessWidget {
  const RuiHeaderLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: RuiMetrics.labelHeight,
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            height: 1.2,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Invoice + order stacked on the left; date/time pinned to the top-right
/// (same vertical start as the label row — not below invoice/order fields).
class RuiPosHeaderGrid extends StatelessWidget {
  const RuiPosHeaderGrid({
    required this.orderTypeControl,
    required this.dateTimeControl,
    this.invoiceLabel,
    this.invoiceControl,
    super.key,
  });

  final String? invoiceLabel;
  final Widget? invoiceControl;
  final Widget orderTypeControl;
  final Widget dateTimeControl;

  @override
  Widget build(BuildContext context) {
    final showInvoice =
        invoiceLabel != null && invoiceControl != null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (showInvoice) ...[
                    SizedBox(
                      width: RuiMetrics.invoiceFieldWidth,
                      child: RuiHeaderLabel(invoiceLabel!),
                    ),
                    const SizedBox(width: RuiMetrics.headerFieldGap),
                  ],
                  const Expanded(child: RuiHeaderLabel('Order Type')),
                ],
              ),
              const SizedBox(height: RuiMetrics.labelGap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showInvoice) ...[
                    SizedBox(
                      width: RuiMetrics.invoiceFieldWidth,
                      child: invoiceControl!,
                    ),
                    const SizedBox(width: RuiMetrics.headerFieldGap),
                  ],
                  Expanded(child: orderTypeControl),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: RuiMetrics.headerFieldGap),
        SizedBox(
          width: RuiMetrics.dateTimePanelWidth,
          child: dateTimeControl,
        ),
      ],
    );
  }
}
