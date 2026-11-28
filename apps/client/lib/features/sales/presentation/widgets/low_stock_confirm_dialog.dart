import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class LowStockConfirmResult {
  const LowStockConfirmResult({
    required this.proceed,
    required this.doNotShowAgain,
  });

  final bool proceed;
  final bool doNotShowAgain;
}

/// Vyapar-style confirm when sale would push items below minimum stock.
Future<LowStockConfirmResult?> showLowStockConfirmDialog(
  BuildContext context, {
  required List<String> itemNames,
}) {
  if (itemNames.isEmpty) {
    return Future.value(
      const LowStockConfirmResult(proceed: true, doNotShowAgain: false),
    );
  }

  return showDialog<LowStockConfirmResult>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _LowStockConfirmDialog(itemNames: itemNames),
  );
}

class _LowStockConfirmDialog extends StatefulWidget {
  const _LowStockConfirmDialog({required this.itemNames});

  final List<String> itemNames;

  @override
  State<_LowStockConfirmDialog> createState() => _LowStockConfirmDialogState();
}

class _LowStockConfirmDialogState extends State<_LowStockConfirmDialog> {
  var _doNotShowAgain = false;

  @override
  Widget build(BuildContext context) {
    final bodyStyle = AppTypography.inter(
      fontSize: AppTypography.bodyMediumSize,
      color: AppColors.textPrimary,
      height: 1.45,
    );

    return AlertDialog(
      title: const Text('Confirm'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Stock for the following items is going to become less than '
              'the specified Minimum Stock Quantity.',
              style: bodyStyle,
            ),
            const SizedBox(height: AppSpacing.md),
            for (final name in widget.itemNames)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(name, style: bodyStyle),
              ),
            const SizedBox(height: AppSpacing.sm),
            Text('Do you want to continue ?', style: bodyStyle),
          ],
        ),
      ),
      actions: [
        SizedBox(
          width: double.maxFinite,
          child: Row(
            children: [
              Checkbox(
                value: _doNotShowAgain,
                onChanged: (value) =>
                    setState(() => _doNotShowAgain = value ?? false),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              Expanded(
                child: GestureDetector(
                  onTap: () =>
                      setState(() => _doNotShowAgain = !_doNotShowAgain),
                  child: Text(
                    'Do not show next time.',
                    style: AppTypography.inter(
                      fontSize: AppTypography.bodySmallSize,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(
                  const LowStockConfirmResult(
                    proceed: false,
                    doNotShowAgain: false,
                  ),
                ),
                child: const Text('NO'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(
                  LowStockConfirmResult(
                    proceed: true,
                    doNotShowAgain: _doNotShowAgain,
                  ),
                ),
                child: const Text('YES'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
