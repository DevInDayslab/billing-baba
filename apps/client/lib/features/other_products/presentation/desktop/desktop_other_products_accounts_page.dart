import 'package:billing_baba/core/router/app_routes.dart';
import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/bank_accounts/presentation/cash_and_bank_page.dart';
import 'package:billing_baba/features/dashboard/presentation/desktop/widgets/dashboard_typography.dart';
import 'package:billing_baba/features/loans/presentation/loan_accounts_page.dart';
import 'package:billing_baba/features/other_income/presentation/desktop/other_incomes_page.dart';
import 'package:billing_baba/features/other_products/application/other_products_accounts_tab_provider.dart';
import 'package:billing_baba/features/settings/application/general_settings_provider.dart';
import 'package:billing_baba/features/settings/models/general_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _accountsTabActiveColor = Color(0xFF38BDF8);

class _AccountsTabSpec {
  const _AccountsTabSpec({
    required this.icon,
    required this.label,
    required this.tabIndex,
  });

  final IconData icon;
  final String label;
  final int tabIndex;
}

const _otherIncomeTab = _AccountsTabSpec(
  icon: LucideIcons.circlePlus,
  label: 'Other Income',
  tabIndex: otherProductsAccountsTabOtherIncomeIndex,
);

const _cashAndBankTab = _AccountsTabSpec(
  icon: LucideIcons.landmark,
  label: 'Cash & Bank',
  tabIndex: otherProductsAccountsTabCashAndBankIndex,
);

const _loanAccountsTab = _AccountsTabSpec(
  icon: LucideIcons.handCoins,
  label: 'Loan Accounts',
  tabIndex: otherProductsAccountsTabLoanAccountsIndex,
);

List<_AccountsTabSpec> _visibleAccountsTabs(GeneralSettings settings) {
  return [
    if (settings.enableOtherIncome) _otherIncomeTab,
    _cashAndBankTab,
    _loanAccountsTab,
  ];
}

Widget _tabBodyForIndex(int tabIndex) {
  return switch (tabIndex) {
    otherProductsAccountsTabOtherIncomeIndex => const DesktopOtherIncomesPage(
      embeddedInAccountsHub: true,
    ),
    otherProductsAccountsTabCashAndBankIndex => const CashAndBankPage(
      embeddedInAccountsHub: true,
    ),
    otherProductsAccountsTabLoanAccountsIndex => const LoanAccountsPage(
      embeddedInAccountsHub: true,
    ),
    _ => const SizedBox.shrink(),
  };
}

class DesktopOtherProductsAccountsPage extends ConsumerStatefulWidget {
  const DesktopOtherProductsAccountsPage({super.key});

  @override
  ConsumerState<DesktopOtherProductsAccountsPage> createState() =>
      _DesktopOtherProductsAccountsPageState();
}

class _DesktopOtherProductsAccountsPageState
    extends ConsumerState<DesktopOtherProductsAccountsPage>
    with TickerProviderStateMixin {
  TabController? _tabController;
  int _tabControllerLength = 0;
  String? _lastRouteLocation;

  @override
  void dispose() {
    _tabController?.removeListener(_onTabChanged);
    _tabController?.dispose();
    super.dispose();
  }

  void _ensureTabController(int length, {int initialIndex = 0}) {
    if (_tabController != null && _tabControllerLength == length) return;
    _tabController?.removeListener(_onTabChanged);
    _tabController?.dispose();
    _tabControllerLength = length;
    final safeIndex = initialIndex.clamp(0, length - 1);
    _tabController = TabController(
      length: length,
      vsync: this,
      initialIndex: safeIndex,
    );
    _tabController!.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    final controller = _tabController;
    if (controller == null || controller.indexIsChanging) return;

    final settings =
        ref.read(generalSettingsProvider).value ?? GeneralSettings.defaults();
    final tabs = _visibleAccountsTabs(settings);
    if (controller.index >= tabs.length) return;

    final tab = tabs[controller.index];
    ref.read(otherProductsAccountsTabIndexProvider.notifier).tabIndex =
        tab.tabIndex;
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(generalSettingsProvider).value ?? GeneralSettings.defaults();
    final tabs = _visibleAccountsTabs(settings);
    final location = GoRouterState.of(context).uri.path;
    final routeTabIndex = otherProductsAccountsTabIndexForRoute(location);

    if (!settings.enableOtherIncome &&
        routeTabIndex == otherProductsAccountsTabOtherIncomeIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        context.go(AppRoutes.saleCashAndBank);
      });
    }

    final targetIndex = tabs.indexWhere((tab) => tab.tabIndex == routeTabIndex);
    final initialIndex = targetIndex >= 0 ? targetIndex : 0;
    _ensureTabController(tabs.length, initialIndex: initialIndex);

    if (_lastRouteLocation != location) {
      _lastRouteLocation = location;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(otherProductsAccountsTabIndexProvider.notifier).tabIndex =
            routeTabIndex;
        final index = tabs.indexWhere((tab) => tab.tabIndex == routeTabIndex);
        if (index >= 0 &&
            _tabController != null &&
            _tabController!.index != index) {
          _tabController!.animateTo(index);
        }
      });
    }

    ref.listen<int>(otherProductsAccountsTabIndexProvider, (previous, next) {
      if (!mounted) return;
      final index = tabs.indexWhere((tab) => tab.tabIndex == next);
      if (index < 0) return;
      if (_tabController != null && _tabController!.index != index) {
        _tabController!.animateTo(index);
      }
    });

    final controller = _tabController!;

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
                animation: controller,
                builder: (context, _) {
                  return Row(
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        Expanded(
                          child: _AccountsTabButton(
                            spec: tabs[i],
                            isSelected: controller.index == i,
                            onTap: () => controller.animateTo(i),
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
              controller: controller,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final tab in tabs)
                  _AccountsTabKeepAlive(
                    child: _tabBodyForIndex(tab.tabIndex),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountsTabKeepAlive extends StatefulWidget {
  const _AccountsTabKeepAlive({required this.child});

  final Widget child;

  @override
  State<_AccountsTabKeepAlive> createState() => _AccountsTabKeepAliveState();
}

class _AccountsTabKeepAliveState extends State<_AccountsTabKeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _AccountsTabButton extends StatelessWidget {
  const _AccountsTabButton({
    required this.spec,
    required this.isSelected,
    required this.onTap,
  });

  final _AccountsTabSpec spec;
  final bool isSelected;
  final VoidCallback onTap;

  static const _iconTextGap = 8.0;

  @override
  Widget build(BuildContext context) {
    final color = isSelected
        ? _accountsTabActiveColor
        : AppColors.textSecondary;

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
                color: isSelected
                    ? _accountsTabActiveColor
                    : Colors.transparent,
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
