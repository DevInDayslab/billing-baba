import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/sales/presentation/desktop/widgets/sale_field_decoration.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Full-width tap target for adding the first item gallery image.
class ItemImagesEmptyDropZone extends StatelessWidget {
  const ItemImagesEmptyDropZone({
    required this.label,
    this.onTap,
    this.enabled = true,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(6),
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: saleFieldBorderColor),
            color: const Color(0xFFFAFAFA),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.imagePlus,
                size: 28,
                color: AppColors.primary.withValues(
                  alpha: enabled ? 0.9 : 0.45,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: enabled
                      ? AppColors.primary
                      : AppColors.primary.withValues(alpha: 0.45),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                enabled
                    ? 'JPG or PNG · tap to pick and crop'
                    : 'Loading images…',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
