import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/models/create_business_input.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_form_fields.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/shared/utils/validate_ifsc.dart';
import 'package:billing_baba/shared/utils/validators.dart';
import 'package:billing_baba/shared/widgets/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _fieldBorderColor = Color(0xFFCCCCCC);
const _fieldBorderRadius = 6.0;
const _cardBorder = Color(0xFFE0E0E0);
const double _upiQrUploadHeight = 112;
const double _upiQrUploadHeightDialog = 172;
const double _paymentDetailsDialogWidth = 760;

const _paymentDialogFieldPadding = EdgeInsets.symmetric(
  horizontal: AppSpacing.sm + 4,
  vertical: AppSpacing.md,
);

/// Whether the business already has UPI and/or bank payment info (form or saved).
bool hasBusinessPaymentDetails({
  CreateBusinessBankDetails bank = const CreateBusinessBankDetails(),
  String upiId = '',
  String? profileUpiId,
  String? upiQrUrl,
  String? profileUpiQrUrl,
  Uint8List? upiQrPreviewBytes,
  Uint8List? pendingUpiQrBytes,
  bool upiQrMarkedForRemoval = false,
}) {
  if (bank.hasAny) return true;

  final effectiveUpiId = upiId.trim().isNotEmpty
      ? upiId.trim()
      : (profileUpiId?.trim() ?? '');
  if (effectiveUpiId.isNotEmpty) return true;

  if (upiQrPreviewBytes != null || pendingUpiQrBytes != null) return true;

  if (upiQrMarkedForRemoval) return false;

  final effectiveQrUrl = (upiQrUrl ?? profileUpiQrUrl)?.trim() ?? '';
  return effectiveQrUrl.isNotEmpty;
}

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

/// UPI and bank fields laid out side-by-side for embedding in business forms.
class BusinessPaymentDetailsFields extends StatelessWidget {
  const BusinessPaymentDetailsFields({
    required this.displayNameController,
    required this.bankNameController,
    required this.accountNumberController,
    required this.ifscController,
    required this.upiIdController,
    required this.onPickUpiQr,
    required this.onClearUpiQr,
    this.ifscServerError,
    this.upiIdServerError,
    this.upiQrPreviewBytes,
    this.upiQrImageUrl,
    this.showOptionalHint = true,
    this.showSectionHeader = true,
    this.dialogLayout = false,
    this.compactBreakpoint = 640,
    super.key,
  });

  final TextEditingController displayNameController;
  final TextEditingController bankNameController;
  final TextEditingController accountNumberController;
  final TextEditingController ifscController;
  final TextEditingController upiIdController;
  final String? ifscServerError;
  final String? upiIdServerError;
  final Uint8List? upiQrPreviewBytes;
  final String? upiQrImageUrl;
  final Future<void> Function() onPickUpiQr;
  final VoidCallback onClearUpiQr;
  final bool showOptionalHint;
  final bool showSectionHeader;
  final bool dialogLayout;
  final double compactBreakpoint;

  double get _fieldGap => dialogLayout ? AppSpacing.sm : AppSpacing.md;

  EdgeInsets? get _fieldPadding =>
      dialogLayout ? _paymentDialogFieldPadding : null;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: dialogLayout ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSectionHeader)
          const BusinessProfileSectionHeader(
            title: 'Payment details',
            icon: LucideIcons.wallet,
          ),
        if (showOptionalHint) ...[
          if (showSectionHeader) const SizedBox(height: AppSpacing.xs),
          const Text(
            'Optional — used on invoices, payment links, and Cash & Bank.',
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ],
        SizedBox(height: dialogLayout ? AppSpacing.md : AppSpacing.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked = constraints.maxWidth < compactBreakpoint;
            final upi = _buildUpiColumn();
            final bank = _buildBankColumn();

            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  upi,
                  SizedBox(
                    height: dialogLayout ? AppSpacing.md : AppSpacing.lg,
                  ),
                  bank,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: upi),
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: bank),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildUpiColumn() {
    final qrHeight = dialogLayout
        ? _upiQrUploadHeightDialog
        : _upiQrUploadHeight;
    final qrField = BusinessUpiQrUploadField(
      previewBytes: upiQrPreviewBytes,
      imageUrl: upiQrImageUrl,
      onPick: onPickUpiQr,
      onClear: onClearUpiQr,
      height: qrHeight,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const BusinessProfileSectionHeader(
          title: 'UPI',
          icon: LucideIcons.qrCode,
        ),
        SizedBox(height: _fieldGap),
        BusinessLabeledField(
          label: 'UPI ID',
          child: BusinessOutlinedField(
            controller: upiIdController,
            hintText: 'merchant@upi',
            serverError: upiIdServerError,
            contentPadding: _fieldPadding,
            inputFormatters: [
              LengthLimitingTextInputFormatter(100),
              FilteringTextInputFormatter.allow(RegExp(r'[\w.\-@]')),
            ],
            validator: Validators.upiId,
          ),
        ),
        SizedBox(height: _fieldGap),
        BusinessLabeledField(
          label: 'UPI QR code',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              qrField,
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
      ],
    );
  }

  Widget _buildBankColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const BusinessProfileSectionHeader(
          title: 'Bank account',
          icon: LucideIcons.landmark,
        ),
        SizedBox(height: _fieldGap),
        BusinessLabeledField(
          label: 'Account label',
          child: BusinessOutlinedField(
            controller: displayNameController,
            hintText: 'e.g. Primary account',
            textCapitalization: TextCapitalization.words,
            contentPadding: _fieldPadding,
          ),
        ),
        SizedBox(height: _fieldGap),
        BusinessLabeledField(
          label: 'Bank name',
          child: BusinessOutlinedField(
            controller: bankNameController,
            hintText: 'Bank name',
            textCapitalization: TextCapitalization.words,
            contentPadding: _fieldPadding,
          ),
        ),
        SizedBox(height: _fieldGap),
        BusinessLabeledField(
          label: 'Account number',
          child: BusinessOutlinedField(
            controller: accountNumberController,
            hintText: 'Account number',
            keyboardType: TextInputType.number,
            contentPadding: _fieldPadding,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(18),
            ],
          ),
        ),
        SizedBox(height: _fieldGap),
        BusinessLabeledField(
          label: 'IFSC',
          child: BusinessOutlinedField(
            controller: ifscController,
            hintText: 'IFSC code',
            textCapitalization: TextCapitalization.characters,
            serverError: ifscServerError,
            contentPadding: _fieldPadding,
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
    );
  }
}

class BusinessUpiQrUploadField extends StatelessWidget {
  const BusinessUpiQrUploadField({
    required this.onPick,
    required this.onClear,
    this.previewBytes,
    this.imageUrl,
    this.height = _upiQrUploadHeight,
    super.key,
  });

  final Uint8List? previewBytes;
  final String? imageUrl;
  final Future<void> Function() onPick;
  final VoidCallback onClear;
  final double height;

  bool get _hasPreview =>
      previewBytes != null || (imageUrl != null && imageUrl!.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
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
          child: _hasPreview
              ? SizedBox(
                  width: double.infinity,
                  height: height,
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          child: previewBytes != null
                              ? Image.memory(
                                  previewBytes!,
                                  fit: BoxFit.contain,
                                )
                              : AppNetworkImage(
                                  imageUrl: imageUrl!,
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
                                onPick();
                              case _UpiQrMenuAction.remove:
                                onClear();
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
                  onTap: onPick,
                  borderRadius: BorderRadius.circular(_fieldBorderRadius),
                  child: SizedBox(
                    width: double.infinity,
                    height: height,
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

Future<bool?> showBusinessPaymentDetailsDialog(
  BuildContext context, {
  required TextEditingController displayNameController,
  required TextEditingController bankNameController,
  required TextEditingController accountNumberController,
  required TextEditingController ifscController,
  required TextEditingController upiIdController,
  required Future<Uint8List?> Function() onPickUpiQr,
  required VoidCallback onClearUpiQr,
  String? ifscServerError,
  String? upiIdServerError,
  Uint8List? initialUpiQrPreviewBytes,
  String? initialUpiQrImageUrl,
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
    required this.onPickUpiQr,
    required this.onClearUpiQr,
    this.ifscServerError,
    this.upiIdServerError,
    this.initialUpiQrPreviewBytes,
    this.initialUpiQrImageUrl,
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

  String? get _effectiveUpiQrImageUrl =>
      _clearedRemoteUpiQr ? null : _upiQrImageUrl;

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
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      content: SizedBox(
        width: _paymentDetailsDialogWidth,
        child: Form(
          key: _formKey,
          child: BusinessPaymentDetailsFields(
            displayNameController: widget.displayNameController,
            bankNameController: widget.bankNameController,
            accountNumberController: widget.accountNumberController,
            ifscController: widget.ifscController,
            upiIdController: widget.upiIdController,
            ifscServerError: widget.ifscServerError,
            upiIdServerError: widget.upiIdServerError,
            upiQrPreviewBytes: _upiQrPreviewBytes,
            upiQrImageUrl: _effectiveUpiQrImageUrl,
            onPickUpiQr: _pickUpiQr,
            onClearUpiQr: _removeUpiQr,
            showOptionalHint: true,
            showSectionHeader: false,
            dialogLayout: true,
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
}

enum _UpiQrMenuAction { replace, remove }
