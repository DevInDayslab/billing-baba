import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:flutter/material.dart';

const _options = <(InvoiceTemplateId, String, String)>[
  (
    InvoiceTemplateId.standard,
    'Standard',
    'The layout set on this screen (text size, orientation).',
  ),
  (
    InvoiceTemplateId.commercial,
    'GST commercial',
    'HSN/SAC and GST columns, tax summary, amount in words, signature.',
  ),
  (
    InvoiceTemplateId.modern,
    'Modern',
    'Clean design with an accent colour of your choice.',
  ),
  (
    InvoiceTemplateId.classicTax,
    'Classic tax invoice',
    'Fully boxed invoice with HSN tax summary and signatory.',
  ),
  (
    InvoiceTemplateId.photoQuotation,
    'Quotation with photos',
    'Item photo, code, MRP, discount and final price.',
  ),
  (
    InvoiceTemplateId.retailGst,
    'Retail GST bill',
    'Logo header, item-wise tax, UPI QR, received and balance.',
  ),
];

/// Template choice for A4 documents. Only reports changes: the screen
/// saves them with its other print settings (Apply / Save).
class InvoiceTemplatePicker extends StatelessWidget {
  const InvoiceTemplatePicker({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final InvoiceTemplateChoice value;
  final ValueChanged<InvoiceTemplateChoice> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = value;
    void save(InvoiceTemplateChoice next) {
      if (next != current) onChanged(next);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Invoice template',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Used for A4 prints, PDFs you share and PDFs sent on WhatsApp. '
          'Thermal receipts are not affected.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final (id, title, hint) in _options) ...[
          if (id == InvoiceTemplateId.classicTax)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'BillingBaba bills',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(
              current.id == id
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: current.id == id
                  ? AppColors.primary
                  : AppColors.textSecondary,
            ),
            title: Text(title),
            subtitle: Text(hint),
            onTap: () => save(current.copyWith(id: id)),
          ),
        ],
        if (current.id == InvoiceTemplateId.modern) ...[
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'Accent colour',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _Swatch(
                key: const ValueKey('accent-Default'),
                name: 'Default',
                color: const Color(0xFF0F172A),
                selected: current.accentHex == null,
                onTap: () => save(current.copyWith(clearAccent: true)),
              ),
              for (final MapEntry(key: name, value: hex)
                  in kTemplateAccents.entries)
                _Swatch(
                  key: ValueKey('accent-$name'),
                  name: name,
                  color: Color(int.parse('FF${hex.substring(1)}', radix: 16)),
                  selected: current.accentHex == hex,
                  onTap: () => save(current.copyWith(accentHex: hex)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: name,
      child: Semantics(
        button: true,
        selected: selected,
        label: '$name accent',
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? AppColors.textPrimary : Colors.transparent,
                width: 2,
              ),
            ),
            child: selected
                ? const Icon(Icons.check, size: 16, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
  }
}
