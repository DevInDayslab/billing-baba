import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/settings/models/settings_sub_route.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Horizontal category strip — mobile equivalent of the desktop settings sidebar.
class MobileSettingsCategoryNav extends StatelessWidget {
  const MobileSettingsCategoryNav({super.key});

  static const _activeBlue = Color(0xFF1976D2);
  static const _activeBackground = Color(0xFFE8F1FB);
  static const _borderColor = Color(0xFFE0E0E0);

  @override
  Widget build(BuildContext context) {
    final selectedRoute = GoRouterState.of(context).uri.path;

    return Material(
      color: AppColors.surface,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _borderColor)),
        ),
        child: SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            itemCount: SettingsSubRoutes.items.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
            itemBuilder: (context, index) {
              final item = SettingsSubRoutes.items[index];
              final isSelected = _isRouteSelected(item.route, selectedRoute);
              return _CategoryChip(
                label: _displayLabel(item.label),
                isSelected: isSelected,
                showProBadge: item.showProBadge,
                onTap: () {
                  if (isSelected) return;
                  context.go(item.route);
                },
              );
            },
          ),
        ),
      ),
    );
  }

  static bool _isRouteSelected(String itemRoute, String currentRoute) {
    if (currentRoute == itemRoute) return true;
    if (itemRoute == AppRoutes.settingsPreferences &&
        currentRoute.startsWith('${AppRoutes.settingsPreferences}?')) {
      return true;
    }
    return false;
  }

  static String _displayLabel(String label) {
    return label
        .split(' ')
        .map((word) {
          if (word == '&' || word.isEmpty) return word;
          final lower = word.toLowerCase();
          return lower[0].toUpperCase() + lower.substring(1);
        })
        .join(' ');
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.showProBadge = false,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final bool showProBadge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? MobileSettingsCategoryNav._activeBackground
          : AppColors.background,
      borderRadius: AppRadius.mdBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdBorder,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: AppRadius.mdBorder,
            border: Border.all(
              color: isSelected
                  ? MobileSettingsCategoryNav._activeBlue
                  : _borderColor,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected
                      ? MobileSettingsCategoryNav._activeBlue
                      : AppColors.textSecondary,
                ),
              ),
              if (showProBadge) ...[
                const SizedBox(width: 4),
                Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(
                    color: Color(0xFF2563EB),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    LucideIcons.crown,
                    size: 8,
                    color: Colors.white,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static const _borderColor = Color(0xFFE0E0E0);
}
