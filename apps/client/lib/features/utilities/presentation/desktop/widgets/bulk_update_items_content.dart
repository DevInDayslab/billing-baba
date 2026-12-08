import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/models/item_model.dart';
import 'package:billing_baba/features/inventory/inventory_constants.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/bulk_update_items_grid_panel.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _cardBorder = Color(0xFFE7E9F0);
const _chipBg = Color(0xFFF3EEFF);

/// Utilities page for the same bulk item update used on the Items tab.
class BulkUpdateItemsContent extends StatefulWidget {
  const BulkUpdateItemsContent({this.showPageHeader = true, super.key});

  final bool showPageHeader;

  @override
  State<BulkUpdateItemsContent> createState() => _BulkUpdateItemsContentState();
}

class _BulkUpdateItemsContentState extends State<BulkUpdateItemsContent> {
  ItemType _itemType = ItemType.product;

  void _setItemType(ItemType type) {
    if (type == _itemType) return;
    setState(() => _itemType = type);
  }

  @override
  Widget build(BuildContext context) {
    final compact = !widget.showPageHeader;
    return ColoredBox(
      color: AppColors.background,
      child: Padding(
        padding: compact
            ? const EdgeInsets.fromLTRB(12, 8, 12, 12)
            : const EdgeInsets.fromLTRB(28, 8, 28, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showPageHeader) ...[
              const _Breadcrumb(),
              const SizedBox(height: 4),
              const _PageTitle(),
              const SizedBox(height: 2),
            ],
            Text(
              'Edit items in the grid and update only the fields you change.',
              style: AppTypography.inter(
                fontSize: 14,
                height: 1.3,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: _TypeSwitch(
                itemType: _itemType,
                onChanged: _setItemType,
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: BulkUpdateItemsGridPanel(
                // New state (drafts, selection, filters) per item type.
                key: ValueKey(_itemType),
                itemType: _itemType,
                embedded: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb();

  @override
  Widget build(BuildContext context) {
    final style = AppTypography.inter(
      fontSize: 13,
      height: 1.2,
      color: AppColors.textSecondary,
    );
    return Row(
      children: [
        InkWell(
          onTap: () => context.go(AppRoutes.utilities),
          borderRadius: AppRadius.smBorder,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text('Utilities', style: style),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Icon(
            Icons.chevron_right,
            size: 16,
            color: AppColors.textSecondary.withValues(alpha: 0.8),
          ),
        ),
        Text(
          'Bulk Update Items',
          style: style.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _PageTitle extends StatelessWidget {
  const _PageTitle();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          'Bulk Update Items',
          style: AppTypography.inter(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            height: 1.15,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 8),
        const Tooltip(
          message:
              'Edit the cells you want to change, tick the rows, then press Update Items. Untouched fields stay as they are.',
          child: Icon(
            Icons.info_outline,
            size: 18,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _TypeSwitch extends StatelessWidget {
  const _TypeSwitch({required this.itemType, required this.onChanged});

  final ItemType itemType;
  final ValueChanged<ItemType> onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TypeChip(
              icon: LucideIcons.package,
              label: 'Products',
              selected: itemType == ItemType.product,
              onTap: () => onChanged(ItemType.product),
            ),
            _TypeChip(
              icon: LucideIcons.settings,
              label: 'Services',
              selected: itemType == ItemType.service,
              onTap: () => onChanged(ItemType.service),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    return Material(
      color: selected ? _chipBg : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppTypography.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
