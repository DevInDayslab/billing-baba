import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/parties/presentation/mobile/widgets/add_party/mobile_add_party_theme.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

typedef MobileAddPartyTabSpec = ({
  IconData icon,
  String label,
  bool showNewBadge,
});

/// Scrollable tab strip for mobile Add Party (GST, Credit, Additional).
class MobileAddPartyTabBar extends StatelessWidget {
  const MobileAddPartyTabBar({
    required this.tabs,
    required this.activeIndex,
    required this.onTabSelected,
    super.key,
  });

  final List<MobileAddPartyTabSpec> tabs;
  final int activeIndex;
  final ValueChanged<int> onTabSelected;

  static const defaultTabs = <MobileAddPartyTabSpec>[
    (icon: LucideIcons.house, label: 'GST & Address', showNewBadge: false),
    (
      icon: LucideIcons.creditCard,
      label: 'Credit & Balance',
      showNewBadge: true,
    ),
    (
      icon: LucideIcons.settings,
      label: 'Additional Fields',
      showNewBadge: false,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: MobileAddPartyTheme.sectionSpacing),
          SizedBox(
            height: MobileAddPartyTheme.tabBarHeight,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              itemCount: tabs.length,
              itemBuilder: (context, index) {
                final tab = tabs[index];
                return _TabChip(
                  icon: tab.icon,
                  label: tab.label,
                  showNewBadge: tab.showNewBadge,
                  isActive: index == activeIndex,
                  onTap: () => onTabSelected(index),
                );
              },
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE0E0E0)),
        ],
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.icon,
    required this.label,
    required this.showNewBadge,
    required this.isActive,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool showNewBadge;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final labelColor = isActive ? AppColors.primary : AppColors.textSecondary;
    final iconColor = labelColor;

    return IntrinsicWidth(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: MobileAddPartyTheme.tabBarHeight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 16, color: iconColor),
                          const SizedBox(width: 6),
                          Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isActive
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: labelColor,
                            ),
                          ),
                          if (showNewBadge) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.error,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                'New',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 3,
                  color: isActive ? AppColors.primary : Colors.transparent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
