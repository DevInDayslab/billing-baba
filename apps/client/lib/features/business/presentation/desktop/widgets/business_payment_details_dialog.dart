import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_form_fields.dart';
import 'package:billing_baba/shared/utils/validate_ifsc.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:billing_baba/shared/widgets/app_network_image.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _fieldBorderColor = Color(0xFFCCCCCC);
const _fieldBorderRadius = 6.0;
const _cardBorder = Color(0xFFE0E0E0);
const double _upiQrUploadHeight = 112;

class BusinessPaymentDetailsButton extends StatelessWidget {
  const BusinessPaymentDetailsButton({
    required this.hasPaymentDetails,
    required this.onPressed,
    this.fullWidth = true,
    super.key,
  });

  final bool hasPaymentDetails;
  final VoidCallback onPressed;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final label = hasPaymentDetails
        ? 'Edit payment details'
        : 'Add payment details';

    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: BorderSide(
          color: hasPaymentDetails
              ? AppColors.primary.withValues(alpha: 0.5)
              : _fieldBorderColor,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 4,
          vertical: AppSpacing.sm + 2,
        ),
        minimumSize: Size(fullWidth ? double.infinity : 0, 44),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Icon(
            hasPaymentDetails ? LucideIcons.circleCheck : LucideIcons.wallet,
            size: 16,
            color: hasPaymentDetails ? AppColors.success : AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Icon(
            LucideIcons.chevronRight,
            size: 16,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

Future<bool?> showBusinessPaymentDetailsDialog(
  BuildContext context, {
  required TextEditingController displayNameController,
  required TextEditingController bankNameController,
  required TextEditingController accountNumberController,
  required TextEditingController ifscController,
  required TextEditingController upiIdController,
  String? ifscServerError,
  String? upiIdServerError,
  Uint8List? initialUpiQrPreviewBytes,
  String? initialUpiQrImageUrl,
  required Future<Uint8List?> Function() onPickUpiQr,
  required VoidCallback onClearUpiQr,
}) {
  return showDialog<bool>(
    context: context,
    builder: (context) => _BusinessPaymentDetailsDialog(
      displayNameController: displayNameController,
      bankNameController: bankNameController,
      accountNumberController: accountNumberController,
      ifscController: ifscController,
      upiIdController: upiIdController,
      ifscServerError: ifscServerError,
      upiIdServerError: upiIdServerError,
      initialUpiQrPreviewBytes: initialUpiQrPreviewBytes,
      initialUpiQrImageUrl: initialUpiQrImageUrl,
      onPickUpiQr: onPickUpiQr,
      onClearUpiQr: onClearUpiQr,
    ),
  );
}

class _BusinessPaymentDetailsDialog extends StatefulWidget {
  const _BusinessPaymentDetailsDialog({
    required this.displayNameController,
    required this.bankNameController,
    required this.accountNumberController,
    required this.ifscController,
    required this.upiIdController,
    this.ifscServerError,
    this.upiIdServerError,
    this.initialUpiQrPreviewBytes,
    this.initialUpiQrImageUrl,
    required this.onPickUpiQr,
    required this.onClearUpiQr,
  });

  final TextEditingController displayNameController;
  final TextEditingController bankNameController;
  final TextEditingController accountNumberController;
  final TextEditingController ifscController;
  final TextEditingController upiIdController;
  final String? ifscServerError;
  final String? upiIdServerError;
  final Uint8List? initialUpiQrPreviewBytes;
  final String? initialUpiQrImageUrl;
  final Future<Uint8List?> Function() onPickUpiQr;
  final VoidCallback onClearUpiQr;

  @override
  State<_BusinessPaymentDetailsDialog> createState() =>
      _BusinessPaymentDetailsDialogState();
}

class _BusinessPaymentDetailsDialogState
    extends State<_BusinessPaymentDetailsDialog> {
  final _formKey = GlobalKey<FormState>();
  Uint8List? _upiQrPreviewBytes;
  String? _upiQrImageUrl;
  var _clearedRemoteUpiQr = false;

  @override
  void initState() {
    super.initState();
    _upiQrPreviewBytes = widget.initialUpiQrPreviewBytes;
    _upiQrImageUrl = widget.initialUpiQrImageUrl;
  }

  bool get _hasUpiQrPreview =>
      _upiQrPreviewBytes != null ||
      (!_clearedRemoteUpiQr &&
          _upiQrImageUrl != null &&
          _upiQrImageUrl!.trim().isNotEmpty);

  void _clearAll() {
    widget.displayNameController.clear();
    widget.bankNameController.clear();
    widget.accountNumberController.clear();
    widget.ifscController.clear();
    widget.upiIdController.clear();
    widget.onClearUpiQr();
    setState(() {
      _upiQrPreviewBytes = null;
      _clearedRemoteUpiQr = true;
    });
  }

  void _save() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _pickUpiQr() async {
    final preview = await widget.onPickUpiQr();
    if (!mounted) return;
    setState(() {
      _upiQrPreviewBytes = preview;
      _clearedRemoteUpiQr = false;
      _upiQrImageUrl = null;
    });
  }

  void _removeUpiQr() {
    widget.onClearUpiQr();
    setState(() {
      _upiQrPreviewBytes = null;
      _clearedRemoteUpiQr = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Payment details'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Optional — used on invoices, payment links, and Cash & Bank.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                const BusinessProfileSectionHeader(
                  title: 'UPI',
                  icon: LucideIcons.qrCode,
                ),
                const SizedBox(height: AppSpacing.md),
                BusinessLabeledField(
                  label: 'UPI ID',
                  child: BusinessOutlinedField(
                    controller: widget.upiIdController,
                    hintText: 'merchant@upi',
                    serverError: widget.upiIdServerError,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(100),
                      FilteringTextInputFormatter.allow(RegExp(r'[\w.\-@]')),
                    ],
                    validator: Validators.upiId,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                BusinessLabeledField(
                  label: 'UPI QR code',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildUpiQrPicker(),
                      const SizedBox(height: AppSpacing.xs),
                      const Text(
                        'JPG, PNG or SVG. Max 2MB',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                const BusinessProfileSectionHeader(
                  title: 'Bank account',
                  icon: LucideIcons.landmark,
                ),
                const SizedBox(height: AppSpacing.md),
                BusinessLabeledField(
                  label: 'Account label',
                  child: BusinessOutlinedField(
                    controller: widget.displayNameController,
                    hintText: 'e.g. Primary account',
                    textCapitalization: TextCapitalization.words,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                BusinessLabeledField(
                  label: 'Bank name',
                  child: BusinessOutlinedField(
                    controller: widget.bankNameController,
                    hintText: 'Bank name',
                    textCapitalization: TextCapitalization.words,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                BusinessLabeledField(
                  label: 'Account number',
                  child: BusinessOutlinedField(
                    controller: widget.accountNumberController,
                    hintText: 'Account number',
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(18),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                BusinessLabeledField(
                  label: 'IFSC',
                  child: BusinessOutlinedField(
                    controller: widget.ifscController,
                    hintText: 'IFSC code',
                    textCapitalization: TextCapitalization.characters,
                    serverError: widget.ifscServerError,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(11),
                      FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                    ],
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      return validateIfsc(trimmed) ? null : 'Invalid IFSC';
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _clearAll,
          child: const Text('Clear'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }

  Widget _buildUpiQrPicker() {
    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(_fieldBorderRadius),
          border: Border.all(color: _fieldBorderColor),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(_fieldBorderRadius),
          clipBehavior: Clip.antiAlias,
          child: _hasUpiQrPreview
              ? SizedBox(
                  width: double.infinity,
                  height: _upiQrUploadHeight,
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          child: _upiQrPreviewBytes != null
                              ? Image.memory(
                                  _upiQrPreviewBytes!,
                                  fit: BoxFit.contain,
                                )
                              : AppNetworkImage(
                                  imageUrl: _upiQrImageUrl!,
                                  displayContext: ImageDisplayContext.detail,
                                  fit: BoxFit.contain,
                                ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: PopupMenuButton<_UpiQrMenuAction>(
                          tooltip: 'Edit UPI QR',
                          offset: const Offset(0, 8),
                          onSelected: (action) {
                            switch (action) {
                              case _UpiQrMenuAction.replace:
                                _pickUpiQr();
                              case _UpiQrMenuAction.remove:
                                _removeUpiQr();
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: _UpiQrMenuAction.replace,
                              child: Text('Replace QR code'),
                            ),
                            PopupMenuItem(
                              value: _UpiQrMenuAction.remove,
                              child: Text('Remove QR code'),
                            ),
                          ],
                          child: Material(
                            color: AppColors.surface,
                            shape: CircleBorder(
                              side: BorderSide(color: _cardBorder),
                            ),
                            elevation: 1,
                            child: const SizedBox(
                              width: 32,
                              height: 32,
                              child: Icon(
                                Icons.edit_outlined,
                                size: 16,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : InkWell(
                  onTap: _pickUpiQr,
                  borderRadius: BorderRadius.circular(_fieldBorderRadius),
                  child: SizedBox(
                    width: double.infinity,
                    height: _upiQrUploadHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            LucideIcons.qrCode,
                            size: 24,
                            color: AppColors.primary.withValues(alpha: 0.85),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          const Text(
                            'Upload UPI QR',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          const Text(
                            'Scan-to-pay on invoices',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

enum _UpiQrMenuAction { replace, remove }
