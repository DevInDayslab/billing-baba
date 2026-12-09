import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/widgets/delete_dialog_illustration.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _cardBorder = Color(0xFFE0E0E0);
const _secondaryButtonBg = Color(0xFFF2F2F2);
const _deleteActionRed = Color(0xFFE53935);

enum SaleInvoiceDeleteDialogResult {
  continueDeleting,
  cancelInvoice,
}

/// Shows the delete-invoice confirmation. Always shown (no opt-out): deleting
/// a finalized invoice reverses stock and party balance.
///
/// Keyboard: Enter activates the focused button, Left/Right switch buttons,
/// Esc closes without doing anything.
Future<SaleInvoiceDeleteDialogResult?> showSaleInvoiceDeleteDialog(
  BuildContext context,
) {
  return showDialog<SaleInvoiceDeleteDialogResult>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x99000000),
    builder: (context) => const Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: SaleInvoiceDeleteDialog(),
    ),
  );
}

class SaleInvoiceDeleteDialog extends StatefulWidget {
  const SaleInvoiceDeleteDialog({super.key});

  @override
  State<SaleInvoiceDeleteDialog> createState() =>
      _SaleInvoiceDeleteDialogState();
}

class _SaleInvoiceDeleteDialogState extends State<SaleInvoiceDeleteDialog> {
  final _continueFocus = FocusNode(debugLabel: 'invoice-delete-continue');
  final _cancelInvoiceFocus = FocusNode(debugLabel: 'invoice-delete-cancel');

  @override
  void dispose() {
    _continueFocus.dispose();
    _cancelInvoiceFocus.dispose();
    super.dispose();
  }

  void _popWithResult(SaleInvoiceDeleteDialogResult? result) =>
      Navigator.of(context).pop(result);

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            _continueFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            _cancelInvoiceFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _popWithResult(null),
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.lgBorder,
            border: Border.all(color: _cardBorder),
            boxShadow: const [
              BoxShadow(
                color: Color(0x26000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: AppRadius.lgBorder,
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xl + AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: DeleteDialogIllustration()),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Delete this invoice?',
                        textAlign: TextAlign.center,
                        style: AppTypography.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Deleting removes all records of the invoice and reverses '
                        'its stock and party balance. This cannot be undone.\n'
                        'You can also CANCEL the invoice instead, which keeps the '
                        'cancelled copy and its serial number.',
                        textAlign: TextAlign.center,
                        style: AppTypography.inter(
                          fontSize: 13,
                          height: 1.55,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          _DialogActionButton(
                            focusNode: _continueFocus,
                            autofocus: true,
                            label: 'Continue Deleting',
                            backgroundColor: _secondaryButtonBg,
                            foregroundColor: AppColors.textPrimary,
                            onPressed: () => _popWithResult(
                              SaleInvoiceDeleteDialogResult.continueDeleting,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          _DialogActionButton(
                            focusNode: _cancelInvoiceFocus,
                            label: 'Cancel Invoice',
                            backgroundColor: _deleteActionRed,
                            foregroundColor: Colors.white,
                            onPressed: () => _popWithResult(
                              SaleInvoiceDeleteDialogResult.cancelInvoice,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: AppSpacing.sm,
                  right: AppSpacing.sm,
                  child: IconButton(
                    onPressed: () => _popWithResult(null),
                    icon: const Icon(
                      Icons.close,
                      size: 20,
                      color: AppColors.textSecondary,
                    ),
                    tooltip: 'Close',
                    visualDensity: VisualDensity.compact,
                    splashRadius: 18,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogActionButton extends StatelessWidget {
  const _DialogActionButton({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onPressed,
    this.focusNode,
    this.autofocus = false,
  });

  final FocusNode? focusNode;
  final bool autofocus;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      focusNode: focusNode,
      autofocus: autofocus,
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: const StadiumBorder(),
      ),
      child: Text(
        label,
        style: AppTypography.inter(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
