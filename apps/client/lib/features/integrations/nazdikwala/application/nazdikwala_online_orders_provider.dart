import 'dart:async';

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

  int get pendingCount => orders.where((o) => o.awaitsVendorAcceptance).length;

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
      NazdikwalaOnlineStoreBucket.all => List<NazdikwalaOnlineOrder>.from(
        orders,
      ),
    };
  }
}

/// A failed order change, worded for the shop.
class NazdikwalaOrderException implements Exception {
  const NazdikwalaOrderException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NazdikwalaOnlineOrdersNotifier
    extends Notifier<NazdikwalaOnlineOrdersState> {
  /// Bumped when an order changes here, so a list requested earlier cannot
  /// overwrite it.
  int _revision = 0;

  @override
  NazdikwalaOnlineOrdersState build() {
    ref.listen(nazdikwalaIntegrationProvider, (prev, next) {
      if (next.phase == NazdikwalaIntegrationUiPhase.connected) {
        if (prev?.phase != NazdikwalaIntegrationUiPhase.connected) {
          refresh(fromNazdikwala: true);
        }
      } else if (prev?.phase == NazdikwalaIntegrationUiPhase.connected) {
        state = const NazdikwalaOnlineOrdersState();
      }
    });
    final integration = ref.read(nazdikwalaIntegrationProvider);
    if (integration.phase == NazdikwalaIntegrationUiPhase.connected) {
      Future.microtask(() => refresh(fromNazdikwala: true));
      return const NazdikwalaOnlineOrdersState(isLoading: true);
    }
    return const NazdikwalaOnlineOrdersState();
  }

  void setBucket(NazdikwalaOnlineStoreBucket bucket) {
    state = state.copyWith(bucket: bucket);
  }

  /// [fromNazdikwala] also catches up on changes that never reached us.
  Future<void> refresh({bool fromNazdikwala = false}) async {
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

    final revision = _revision;
    try {
      final repo = await ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      final orders = await repo.listOnlineOrders(refresh: fromNazdikwala);
      state = state.copyWith(
        orders: revision == _revision ? orders : null,
        isLoading: false,
        isRefreshing: false,
        clearError: true,
      );
    } on Object catch (e) {
      state = state.copyWith(
        isLoading: false,
        isRefreshing: false,
        errorMessage: nazdikwalaErrorMessage(e),
      );
    }
  }

  /// Brings one order up to date; the list stays as it is if that fails.
  Future<void> refreshOrder(String onlineOrderId) async {
    try {
      final repo = await ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      _replace(await repo.getOnlineOrder(onlineOrderId));
    } on Object {
      // The periodic refresh reports connection problems.
    }
  }

  Future<void> runAction(
    String onlineOrderId,
    Map<String, dynamic> request,
  ) async {
    try {
      final repo = await ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      _replace(await repo.runOnlineOrderAction(onlineOrderId, request));
    } on Object catch (e) {
      // The order may have moved on (cancelled, expired): show where it is.
      unawaited(refresh());
      throw NazdikwalaOrderException(nazdikwalaErrorMessage(e));
    }
  }

  Future<void> finalizeOrder(String onlineOrderId) async {
    try {
      final repo = await ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      await repo.finalizeOnlineOrder(onlineOrderId);
    } on Object catch (e) {
      unawaited(refresh());
      throw NazdikwalaOrderException(nazdikwalaErrorMessage(e));
    }
    _revision++;
    await refresh();
  }

  void _replace(NazdikwalaOnlineOrder updated) {
    _revision++;
    state = state.copyWith(
      orders: [
        for (final order in state.orders)
          if (order.id == updated.id) updated else order,
      ],
    );
  }
}

final nazdikwalaOnlineOrdersProvider =
    NotifierProvider<
      NazdikwalaOnlineOrdersNotifier,
      NazdikwalaOnlineOrdersState
    >(
      NazdikwalaOnlineOrdersNotifier.new,
    );
