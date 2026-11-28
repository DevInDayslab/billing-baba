import 'dart:typed_data';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/business/presentation/desktop/widgets/business_form_fields.dart';
import 'package:billing_baba/shared/media/image_display_context.dart';
import 'package:billing_baba/shared/widgets/app_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _fieldBorderColor = Color(0xFFCCCCCC);
const _fieldBorderRadius = 6.0;
const _cardBorder = Color(0xFFE0E0E0);
const double kBusinessSignaturePreviewHeight = 96;

enum _SignatureMenuAction { replace, adjust, remove }

class BusinessSignatureUploadField extends StatelessWidget {
  const BusinessSignatureUploadField({
    this.previewBytes,
    this.imageUrl,
    required this.onPick,
    this.onClear,
    this.onAdjustCrop,
    super.key,
  });

  final Uint8List? previewBytes;
  final String? imageUrl;
  final VoidCallback onPick;
  final VoidCallback? onClear;
  final VoidCallback? onAdjustCrop;

  bool get _hasPreview =>
      previewBytes != null || (imageUrl != null && imageUrl!.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    return BusinessLabeledField(
      label: 'Signature',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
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
                      height: kBusinessSignaturePreviewHeight,
                      child: Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: AppSpacing.xs,
                              ),
                              child: previewBytes != null
                                  ? Image.memory(
                                      previewBytes!,
                                      fit: BoxFit.contain,
                                    )
                                  : AppNetworkImage(
                                      imageUrl: imageUrl!,
                                      displayContext:
                                          ImageDisplayContext.detail,
                                      fit: BoxFit.contain,
                                    ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.sm,
                            ),
                            child: PopupMenuButton<_SignatureMenuAction>(
                              tooltip: 'Edit signature',
                              offset: const Offset(0, 8),
                              onSelected: (action) {
                                switch (action) {
                                  case _SignatureMenuAction.replace:
                                    onPick();
                                  case _SignatureMenuAction.adjust:
                                    onAdjustCrop?.call();
                                  case _SignatureMenuAction.remove:
                                    onClear?.call();
                                }
                              },
                              itemBuilder: (context) => [
                                const PopupMenuItem(
                                  value: _SignatureMenuAction.replace,
                                  child: Text('Replace signature'),
                                ),
                                if (previewBytes != null &&
                                    onAdjustCrop != null)
                                  const PopupMenuItem(
                                    value: _SignatureMenuAction.adjust,
                                    child: Text('Adjust crop'),
                                  ),
                                if (onClear != null)
                                  const PopupMenuItem(
                                    value: _SignatureMenuAction.remove,
                                    child: Text('Remove signature'),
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
                        height: kBusinessSignaturePreviewHeight,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              LucideIcons.plus,
                              size: 22,
                              color: AppColors.primary.withValues(alpha: 0.85),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            const Text(
                              'Upload signature',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Optional — used on invoices & vouchers',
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
    );
  }
}
