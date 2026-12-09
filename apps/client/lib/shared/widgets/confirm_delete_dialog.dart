import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/shared/widgets/delete_dialog_illustration.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared "Delete …?" confirmation used across Items, Services and Parties.
///
/// Keyboard: Enter confirms, Esc cancels, Left/Right (or Tab) switch between
/// the two buttons.
Future<bool> showConfirmDeleteDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _ConfirmDeleteDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
    ),
  );
  return result ?? false;
}

class _ConfirmDeleteDialog extends StatefulWidget {
  const _ConfirmDeleteDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;

  @override
  State<_ConfirmDeleteDialog> createState() => _ConfirmDeleteDialogState();
}

class _ConfirmDeleteDialogState extends State<_ConfirmDeleteDialog> {
  final _cancelFocus = FocusNode(debugLabel: 'confirm-delete-cancel');
  final _confirmFocus = FocusNode(debugLabel: 'confirm-delete-confirm');

  @override
  void dispose() {
    _cancelFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _close({required bool confirmed}) =>
      Navigator.of(context).pop(confirmed);

  Widget _pillButton({
    required FocusNode focusNode,
    required String label,
    required Color background,
    required Color foreground,
    required VoidCallback onPressed,
    bool autofocus = false,
  }) {
    return FilledButton(
      focusNode: focusNode,
      autofocus: autofocus,
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: const StadiumBorder(),
      ),
      child: Text(
        label,
        style: AppTypography.inter(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            _cancelFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            _confirmFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            _close(confirmed: false),
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.lgBorder,
              border: Border.all(color: const Color(0xFFE0E0E0)),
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
                          widget.title,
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
                          widget.message,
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
                            _pillButton(
                              focusNode: _cancelFocus,
                              label: 'Cancel',
                              background: const Color(0xFFF2F2F2),
                              foreground: AppColors.textPrimary,
                              onPressed: () => _close(confirmed: false),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _pillButton(
                              focusNode: _confirmFocus,
                              autofocus: true,
                              label: widget.confirmLabel,
                              background: const Color(0xFFE53935),
                              foreground: Colors.white,
                              onPressed: () => _close(confirmed: true),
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
                      onPressed: () => _close(confirmed: false),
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
      ),
    );
  }
}
