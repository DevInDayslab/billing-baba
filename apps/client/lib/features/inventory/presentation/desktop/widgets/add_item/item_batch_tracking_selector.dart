import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/item_settings_info_catalog.dart';
import 'package:billing_baba/features/settings/presentation/desktop/widgets/settings_info_dialog.dart';
import 'package:flutter/material.dart';

enum ItemTrackingMode { batch, serial }

/// Batch / Serial tracking chooser on add/edit item: two radio options side by
/// side, only one can be active at a time, with a single "Clear Tracking".
class ItemTrackingModeSelector extends StatelessWidget {
  const ItemTrackingModeSelector({
    required this.showBatch,
    required this.showSerial,
    required this.batchEnabled,
    required this.serialEnabled,
    required this.serialLabel,
    required this.onSelected,
    required this.onClear,
    super.key,
  });

  final bool showBatch;
  final bool showSerial;
  final bool batchEnabled;
  final bool serialEnabled;
  final String serialLabel;
  final ValueChanged<ItemTrackingMode> onSelected;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    // Only one mode can be active; batch wins if legacy data has both.
    final selected = batchEnabled
        ? ItemTrackingMode.batch
        : (serialEnabled ? ItemTrackingMode.serial : null);
    return Wrap(
      spacing: 24,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showBatch)
          _option(
            label: 'Batch Tracking',
            infoHeading: 'Batch Tracking',
            infoKey: ItemSettingsInfoKey.batchTracking,
            active: selected == ItemTrackingMode.batch,
            onTap: () => onSelected(ItemTrackingMode.batch),
          ),
        if (showSerial)
          _option(
            label: serialLabel,
            infoHeading: 'Serial No. Tracking',
            infoKey: ItemSettingsInfoKey.serialTracking,
            active: selected == ItemTrackingMode.serial,
            onTap: () => onSelected(ItemTrackingMode.serial),
          ),
        if (selected != null)
          TextButton(
            onPressed: onClear,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Clear Tracking',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }

  Widget _option({
    required String label,
    required String infoHeading,
    required ItemSettingsInfoKey infoKey,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: active ? null : onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  active
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 20,
                  color: active ? AppColors.primary : AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: AppTypography.inter(
                    fontSize: AppTypography.bodyMediumSize,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 4),
        SettingsInfoHoverIcon(
          heading: infoHeading,
          sections: ItemSettingsInfoCatalog.sectionsFor(infoKey),
        ),
      ],
    );
  }
}
