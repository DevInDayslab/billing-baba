import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/application/invoice_template_provider.dart';
import 'package:billing_baba/features/settings/models/invoice_template_choice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
];

/// Template choice for A4 documents. Saves as soon as the owner picks one.
class InvoiceTemplatePicker extends ConsumerWidget {
  const InvoiceTemplatePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current =
        ref.watch(invoiceTemplateProvider).value ??
        const InvoiceTemplateChoice();

    Future<void> save(InvoiceTemplateChoice next) async {
      if (next == current) return;
      try {
        await ref.read(invoiceTemplateProvider.notifier).save(next);
      } on Object {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save the template.')),
        );
      }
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
        for (final (id, title, hint) in _options)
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
