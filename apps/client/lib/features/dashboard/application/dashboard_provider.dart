import 'dart:async';

import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/network/offline_ui_messages.dart';
import 'package:billing_baba/core/providers/async_provider_guard.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/dashboard/application/dashboard_service.dart';
import 'package:billing_baba/features/dashboard/application/local_business_metrics_provider.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_model_merger.dart';
import 'package:billing_baba/features/dashboard/models/dashboard_view_state.dart';
import 'package:billing_baba/features/dashboard/models/requests/dashboard_requests.dart';
import 'package:billing_baba/features/inventory/application/inventory_items_provider.dart';
import 'package:billing_baba/features/inventory/data/expiring_stock_loader.dart';
import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'dashboard_provider.g.dart';

@Riverpod(keepAlive: true)
class DashboardPeriodFilter extends _$DashboardPeriodFilter {
  @override
  DashboardPeriod build() => DashboardPeriod.thisMonth;

  void setPeriod(DashboardPeriod period) => state = period;
}

@Riverpod(keepAlive: true)
class Dashboard extends _$Dashboard {
  @override
  Future<DashboardViewState> build() async {
    // Read, don't watch. Period changes go through [setPeriod] so the rest of
    // the dashboard stays on screen while only the chart reloads.
    final period = ref.read(dashboardPeriodFilterProvider);
    // The Expiring Soon rows depend on the setting, so reload when it changes.
    ref.listen(expiryTrackingValueProvider, (previous, next) {
      if (previous == null) return;
      if (previous.enabled != next.enabled ||
          previous.warnDays != next.warnDays) {
        unawaited(refresh());
      }
    });
    return _load(period);
  }

  Future<DashboardViewState> _load(DashboardPeriod period) async {
    try {
      return await _loadOnce(period);
    } on Object catch (error) {
      // Business-scope invalidation can dispose partyServiceProvider while
      // the first home load is still merging local metrics. Retry against
      // the providers that replaced it instead of showing that as an error.
      if (!isAsyncProviderStaleError(error) || !ref.mounted) rethrow;
      return _loadOnce(period);
    }
  }

  Future<DashboardViewState> _loadOnce(DashboardPeriod period) async {
    final service = await ref.read(dashboardServiceProvider.future);
    if (!ref.mounted) throw const AsyncProviderStaleBuild();
    final query = DashboardQuery(period: period);
    final cached = service.readCachedViewState(query);
    if (cached != null) {
      final initial = await _mergeLocalMetrics(
        cached.copyWith(isRefreshing: true),
        period,
      );
      unawaited(_refreshInBackground(period, hadCache: true));
      return initial;
    }
    final remote = await service.fetchDashboard(query);
    if (!ref.mounted) throw const AsyncProviderStaleBuild();
    return _mergeLocalMetrics(remote, period);
  }

  Future<void> _refreshInBackground(
    DashboardPeriod period, {
    required bool hadCache,
  }) async {
    try {
      final service = await ref.read(dashboardServiceProvider.future);
      final fresh = await _mergeLocalMetrics(
        await service.fetchDashboard(DashboardQuery(period: period)),
        period,
      );
      if (!ref.mounted) return;
      state = AsyncData(
        hadCache ? fresh.copyWith(isRefreshing: false) : fresh,
      );
    } on Object catch (error) {
      if (!ref.mounted || !hadCache) return;
      final current = state.value;
      if (current == null) return;

      if (!OfflineUiMessages.isOfflineError(error)) {
        state = AsyncData(current.copyWith(isRefreshing: false));
        return;
      }

      // Network/server unreachable — keep last synced numbers and show offline UX.
      state = AsyncData(
        current.copyWith(
          isCachedSnapshot: true,
          isRefreshing: false,
        ),
      );
    }
  }

  Future<void> refresh() async {
    final period = ref.read(dashboardPeriodFilterProvider);
    final previous = state.value;
    if (previous != null) {
      state = AsyncData(
        previous.copyWith(isRefreshing: true, isChartLoading: false),
      );
      try {
        final fresh = await _loadFresh(period);
        if (!ref.mounted) return;
        state = AsyncData(
          fresh.copyWith(isRefreshing: false, isChartLoading: false),
        );
      } on Object catch (error) {
        if (!ref.mounted) return;
        state = AsyncData(
          previous.copyWith(
            isRefreshing: false,
            isChartLoading: false,
            isCachedSnapshot:
                OfflineUiMessages.isOfflineError(error) ||
                previous.isCachedSnapshot,
          ),
        );
      }
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _loadFresh(period));
  }

  Future<void> setPeriod(DashboardPeriod period) async {
    ref.read(dashboardPeriodFilterProvider.notifier).setPeriod(period);
    final previous = state.value;
    if (previous != null) {
      state = AsyncData(
        previous.copyWith(isChartLoading: true, isRefreshing: false),
      );
    }
    final service = await ref.read(dashboardServiceProvider.future);
    final cached = service.readCachedViewState(DashboardQuery(period: period));
    if (cached != null) {
      state = AsyncData(
        await _mergeLocalMetrics(
          cached.copyWith(
            isRefreshing: true,
            isCachedSnapshot: false,
            isChartLoading: false,
          ),
          period,
        ),
      );
      unawaited(_refreshInBackground(period, hadCache: true));
      return;
    }
    if (previous != null) {
      try {
        final fresh = await _loadFresh(period);
        if (!ref.mounted) return;
        state = AsyncData(
          fresh.copyWith(isChartLoading: false, isRefreshing: false),
        );
      } on Object {
        if (!ref.mounted) return;
        state = AsyncData(
          previous.copyWith(isChartLoading: false, isRefreshing: false),
        );
      }
      return;
    }
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _loadFresh(period));
  }

  Future<DashboardViewState> _loadFresh(DashboardPeriod period) async {
    final service = await ref.read(dashboardServiceProvider.future);
    final viewState = await service.fetchDashboard(
      DashboardQuery(period: period),
    );
    return _mergeLocalMetrics(viewState, period);
  }

  Future<DashboardViewState> _mergeLocalMetrics(
    DashboardViewState viewState,
    DashboardPeriod period,
  ) async {
    final metricsService = await ref.read(
      localBusinessMetricsServiceProvider.future,
    );
    if (!ref.mounted) throw const AsyncProviderStaleBuild();
    final query = DashboardQuery(period: period);
    final localOverview = await metricsService.loadOutstandingOverview();
    final localPeriod = await metricsService.loadPeriodMetrics(query);
    final localSalesTrend = await metricsService.loadSalesTrend(query);
    final localPurchasesTrend = await metricsService.loadPurchasesTrend(query);
    if (!ref.mounted) throw const AsyncProviderStaleBuild();
    final inventoryItems = ref.read(inventoryItemListProvider);
    final expiry = ref.read(expiryTrackingValueProvider);
    final businessId = ref.read(currentBusinessProvider)?.id;
    var expiring = const <ExpiringStockRow>[];
    if (expiry.enabled && businessId != null) {
      expiring = await ExpiringStockLoader(
        ref.read(appDatabaseProvider),
      ).load(businessId: businessId, warnDays: expiry.warnDays);
      if (!ref.mounted) throw const AsyncProviderStaleBuild();
    }
    return viewState.copyWith(
      dashboard: DashboardModelMerger.merge(
        remote: viewState.dashboard,
        localOverview: localOverview,
        localPeriod: localPeriod,
        inventoryItems: inventoryItems,
        metrics: metricsService,
        query: query,
        localSalesTrend: localSalesTrend,
        localPurchasesTrend: localPurchasesTrend,
        expiringItems: expiring,
      ),
    );
  }

  void seedCached(DashboardViewState cached) {
    state = AsyncData(cached);
  }
}
