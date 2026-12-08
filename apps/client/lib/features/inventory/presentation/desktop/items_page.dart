import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_typography.dart';
import 'package:billing_baba/features/inventory/application/inventory_providers.dart';
import 'package:billing_baba/features/inventory/application/item_settings_provider.dart';
import 'package:billing_baba/features/inventory/models/item_settings.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/brands_tab_content.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/categories_tab_content.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/products_tab_content.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/services_tab_content.dart';
import 'package:billing_baba/features/inventory/presentation/desktop/widgets/units_tab_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Matches inventory tab accent in the reference layout.
const _itemsTabActiveColor = Color(0xFF7C3AED);

const _itemsTabs = [
  _ItemsTabSpec(icon: LucideIcons.package, label: 'Products'),
  _ItemsTabSpec(icon: LucideIcons.settings, label: 'Services'),
  _ItemsTabSpec(icon: LucideIcons.layoutGrid, label: 'Category'),
  _ItemsTabSpec(icon: LucideIcons.tag, label: 'Brand'),
  _ItemsTabSpec(icon: LucideIcons.ruler, label: 'Units'),
];

class DesktopItemsPage extends ConsumerStatefulWidget {
  const DesktopItemsPage({super.key});

  @override
  ConsumerState<DesktopItemsPage> createState() => _ItemsPageState();
}

class _ItemsPageState extends ConsumerState<DesktopItemsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _itemsTabs.length, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) {
      ref.read(inventoryItemsTabIndexProvider.notifier).tabIndex =
          _tabController.index;
    }
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  /// Tab indices allowed by the "What do you sell?" item setting.
  List<int> _visibleTabIndices(ItemTypeScope scope) => [
    for (var i = 0; i < _itemsTabs.length; i++)
      if (!(i == inventoryProductsTabIndex && !scope.allowsProducts) &&
          !(i == inventoryServicesTabIndex && !scope.allowsServices))
        i,
  ];

  /// Moves to the first visible tab when the active one was hidden.
  void _ensureTabVisible(ItemTypeScope scope, int index) {
    final visible = _visibleTabIndices(scope);
    if (visible.contains(index)) return;
    ref.read(inventoryItemsTabIndexProvider.notifier).tabIndex = visible.first;
  }

  @override
  Widget build(BuildContext context) {
    final scope =
        ref.watch(itemSettingsProvider).value?.itemTypeScope ??
        ItemTypeScope.productsAndServices;
    final visibleTabs = _visibleTabIndices(scope);

    ref.listen<ItemTypeScope>(
      itemSettingsProvider.select(
        (a) => a.value?.itemTypeScope ?? ItemTypeScope.productsAndServices,
      ),
      (previous, next) {
        _ensureTabVisible(next, ref.read(inventoryItemsTabIndexProvider));
      },
    );

    ref.listen<int>(inventoryItemsTabIndexProvider, (previous, next) {
      if (!visibleTabs.contains(next)) {
        _ensureTabVisible(scope, next);
        return;
      }
      if (_tabController.index != next && mounted) {
        _tabController.animateTo(next);
      }
    });

    // Cover the initial build, where the stored tab may already be hidden.
    if (!visibleTabs.contains(_tabController.index)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureTabVisible(scope, _tabController.index);
      });
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: DashboardColors.border)),
            ),
            child: SizedBox(
              height: DashboardSpacing.topBarHeight,
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  return Row(
                    children: [
                      for (final i in visibleTabs)
                        Expanded(
                          child: _ItemsTabButton(
                            spec: _itemsTabs[i],
                            isSelected: _tabController.index == i,
                            onTap: () => _tabController.animateTo(i),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                ProductsTabContent(),
                ServicesTabContent(),
                CategoriesTabContent(),
                BrandsTabContent(),
                UnitsTabContent(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemsTabSpec {
  const _ItemsTabSpec({required this.icon, required this.label});

  final IconData icon;
  final String label;
}

class _ItemsTabButton extends StatelessWidget {
  const _ItemsTabButton({
    required this.spec,
    required this.isSelected,
    required this.onTap,
  });

  final _ItemsTabSpec spec;
  final bool isSelected;
  final VoidCallback onTap;

  static const _iconTextGap = 8.0;

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? _itemsTabActiveColor : AppColors.textSecondary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: AppColors.background.withValues(alpha: 0.6),
        child: Container(
          width: double.infinity,
          height: DashboardSpacing.topBarHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isSelected ? _itemsTabActiveColor : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(spec.icon, size: 18, color: color),
              const SizedBox(width: _iconTextGap),
              Text(
                spec.label,
                style: DashboardTypography.tabLabel.copyWith(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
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
