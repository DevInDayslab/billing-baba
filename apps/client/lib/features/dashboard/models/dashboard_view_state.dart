import 'package:billing_baba/features/dashboard/models/dashboard_model.dart';

/// Dashboard data plus offline/cache metadata for the UI layer.
class DashboardViewState {
  const DashboardViewState({
    required this.dashboard,
    this.isCachedSnapshot = false,
    this.snapshotSavedAt,
    this.isRefreshing = false,
    this.isChartLoading = false,
  });

  final DashboardModel dashboard;
  final bool isCachedSnapshot;
  final DateTime? snapshotSavedAt;
  final bool isRefreshing;

  /// Period switch is in flight and the chart should show its own loader.
  /// The rest of the dashboard keeps the last rendered data.
  final bool isChartLoading;

  DashboardViewState copyWith({
    DashboardModel? dashboard,
    bool? isCachedSnapshot,
    DateTime? snapshotSavedAt,
    bool? isRefreshing,
    bool? isChartLoading,
    bool clearSnapshotSavedAt = false,
  }) {
    return DashboardViewState(
      dashboard: dashboard ?? this.dashboard,
      isCachedSnapshot: isCachedSnapshot ?? this.isCachedSnapshot,
      snapshotSavedAt: clearSnapshotSavedAt
          ? null
          : (snapshotSavedAt ?? this.snapshotSavedAt),
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isChartLoading: isChartLoading ?? this.isChartLoading,
    );
  }
}
