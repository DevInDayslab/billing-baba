import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum NazdikwalaOnlineStoreBucket { active, newOrders, completed, all }

class NazdikwalaOnlineOrdersState {
  const NazdikwalaOnlineOrdersState({
    this.orders = const [],
    this.isLoading = false,
    this.isRefreshing = false,
    this.errorMessage,
    this.bucket = NazdikwalaOnlineStoreBucket.active,
  });

  final List<NazdikwalaOnlineOrder> orders;
  final bool isLoading;
  final bool isRefreshing;
  final String? errorMessage;
  final NazdikwalaOnlineStoreBucket bucket;

  NazdikwalaOnlineOrdersState copyWith({
    List<NazdikwalaOnlineOrder>? orders,
    bool? isLoading,
    bool? isRefreshing,
    String? errorMessage,
    bool clearError = false,
    NazdikwalaOnlineStoreBucket? bucket,
  }) {
    return NazdikwalaOnlineOrdersState(
      orders: orders ?? this.orders,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      bucket: bucket ?? this.bucket,
    );
  }

  int get pendingCount =>
      orders.where((o) => o.awaitsVendorAcceptance).length;

  int get activeCount => orders.where((o) => o.isActiveInStore).length;

  int get inFulfillmentCount => activeCount - pendingCount;

  int get completedCount => orders.where((o) => !o.isActiveInStore).length;

  int get newOrdersCount => pendingCount;

  List<NazdikwalaOnlineOrder> get filteredOrders {
    return switch (bucket) {
      NazdikwalaOnlineStoreBucket.active =>
        orders.where((o) => o.isActiveInStore).toList(),
      NazdikwalaOnlineStoreBucket.newOrders =>
        orders.where((o) => o.awaitsVendorAcceptance).toList(),
      NazdikwalaOnlineStoreBucket.completed =>
        orders.where((o) => !o.isActiveInStore).toList(),
      NazdikwalaOnlineStoreBucket.all => List<NazdikwalaOnlineOrder>.from(orders),
    };
  }
}

class NazdikwalaOnlineOrdersNotifier
    extends Notifier<NazdikwalaOnlineOrdersState> {
  @override
  NazdikwalaOnlineOrdersState build() {
    ref.listen(nazdikwalaIntegrationProvider, (prev, next) {
      if (next.phase == NazdikwalaIntegrationUiPhase.connected) {
        if (prev?.phase != NazdikwalaIntegrationUiPhase.connected) {
          refresh();
        }
      } else if (prev?.phase == NazdikwalaIntegrationUiPhase.connected) {
        state = const NazdikwalaOnlineOrdersState();
      }
    });
    final integration = ref.read(nazdikwalaIntegrationProvider);
    if (integration.phase == NazdikwalaIntegrationUiPhase.connected) {
      Future.microtask(() => refresh());
      return const NazdikwalaOnlineOrdersState(isLoading: true);
    }
    return const NazdikwalaOnlineOrdersState();
  }

  void setBucket(NazdikwalaOnlineStoreBucket bucket) {
    state = state.copyWith(bucket: bucket);
  }

  Future<void> refresh() async {
    final integration = ref.read(nazdikwalaIntegrationProvider);
    if (integration.phase != NazdikwalaIntegrationUiPhase.connected) {
      state = const NazdikwalaOnlineOrdersState();
      return;
    }

    final hasData = state.orders.isNotEmpty;
    state = state.copyWith(
      isLoading: !hasData,
      isRefreshing: hasData,
      clearError: true,
    );

    try {
      final repo = await ref.read(nazdikwalaIntegrationRepositoryProvider.future);
      final orders = await repo.listOnlineOrders();
      state = state.copyWith(
        orders: orders,
        isLoading: false,
        isRefreshing: false,
        clearError: true,
      );
    } on Object catch (e) {
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<void> acceptOrder(String onlineOrderId) => _mutate(
        (repo) => repo.acceptOnlineOrder(onlineOrderId),
      );

  Future<void> rejectOrder(String onlineOrderId) => _mutate(
        (repo) => repo.rejectOnlineOrder(onlineOrderId),
      );

  Future<void> finalizeOrder(String onlineOrderId) => _mutate(
        (repo) => repo.finalizeOnlineOrder(onlineOrderId),
      );

  Future<void> fulfillOrder(
    String onlineOrderId, {
    String? toStatus,
    bool assignPlatformDelivery = false,
  }) =>
      _mutate(
        (repo) => repo.patchOnlineOrderFulfillment(
          onlineOrderId,
          toStatus: toStatus,
          assignPlatformDelivery: assignPlatformDelivery,
        ),
      );

  Future<void> _mutate(
    Future<void> Function(NazdikwalaIntegrationRepository repo) action,
  ) async {
    try {
      final repo = await ref.read(nazdikwalaIntegrationRepositoryProvider.future);
      await action(repo);
      await refresh();
    } on Object catch (e) {
      state = state.copyWith(
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      rethrow;
    }
  }
}

final nazdikwalaOnlineOrdersProvider =
    NotifierProvider<NazdikwalaOnlineOrdersNotifier, NazdikwalaOnlineOrdersState>(
  NazdikwalaOnlineOrdersNotifier.new,
);