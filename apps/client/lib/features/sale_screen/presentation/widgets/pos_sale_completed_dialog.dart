import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/pos/application/pos_receipt_printer.dart';
import 'package:billing_baba/features/pos/models/pos_sale.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/pos_styles.dart';
import 'package:billing_baba/features/pos/presentation/desktop/widgets/receipt_view_widget.dart';
import 'package:billing_baba/shared/utils/output_error_mapper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Bill preview shown after a POS sale is completed.
///
/// Enter prints the bill; Esc closes it so the next sale can start.
class PosSaleCompletedDialog extends ConsumerStatefulWidget {
  const PosSaleCompletedDialog({required this.sale, super.key});

  final PosSale sale;

  static const printButtonKey = Key('pos-sale-print');

  static Future<void> show(BuildContext context, PosSale sale) {
    return showDialog<void>(
      context: context,
      builder: (_) => PosSaleCompletedDialog(sale: sale),
    );
  }

  @override
  ConsumerState<PosSaleCompletedDialog> createState() =>
      _PosSaleCompletedDialogState();
}

class _PosSaleCompletedDialogState
    extends ConsumerState<PosSaleCompletedDialog> {
  bool _busy = false;
  String? _status;
  bool _statusIsError = false;

  Future<void> _run(
    Future<String?> Function() action, {
    bool closeOnSuccess = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final message = await action();
      if (!mounted) return;
      if (closeOnSuccess) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _status = message;
        _statusIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = OutputErrorMapper.printMessage(error);
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _print() => _run(() async {
    await ref
        .read(posReceiptPrinterProvider)
        .print(context: context, sale: widget.sale, ref: ref);
    return null;
  }, closeOnSuccess: true);

  Future<void> _savePdf() => _run(() async {
    final path = await ref
        .read(posReceiptPrinterProvider)
        .savePdf(sale: widget.sale, ref: ref);
    return path == null ? null : 'Saved to $path';
  });

  Future<void> _share() => _run(() async {
    await ref
        .read(posReceiptPrinterProvider)
        .share(sale: widget.sale, ref: ref);
    return null;
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.lg,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.circleCheck,
                    color: AppColors.success,
                    size: 22,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Sale ${widget.sale.docNumber} completed',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close (Esc)',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                child: Center(child: ReceiptViewWidget(sale: widget.sale)),
              ),
            ),
            const Divider(height: 1),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  0,
                ),
                child: Text(
                  _status!,
                  style: TextStyle(
                    fontSize: 12,
                    color: _statusIsError
                        ? AppColors.error
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _savePdf,
                    style: PosButtonStyles.primaryOutlined,
                    icon: const Icon(LucideIcons.download, size: 16),
                    label: const Text('Save PDF'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _share,
                    style: PosButtonStyles.primaryOutlined,
                    icon: const Icon(LucideIcons.share2, size: 16),
                    label: const Text('Share'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('New sale'),
                  ),
                  FilledButton.icon(
                    key: PosSaleCompletedDialog.printButtonKey,
                    autofocus: true,
                    onPressed: _busy ? null : _print,
                    style: PosButtonStyles.primaryFilled,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.printer, size: 16),
                    label: const Text('Print'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
