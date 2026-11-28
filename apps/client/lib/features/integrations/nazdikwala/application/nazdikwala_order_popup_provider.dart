import 'dart:async';

import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_integration_repository.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_order_popup_local_store.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NazdikwalaOrderPopupState {
  const NazdikwalaOrderPopupState({
    this.activeOrder,
    this.isMutating = false,
    this.mutationError,
  });

  final NazdikwalaOnlineOrder? activeOrder;
  final bool isMutating;
  final String? mutationError;

  NazdikwalaOrderPopupState copyWith({
    NazdikwalaOnlineOrder? activeOrder,
    bool clearActiveOrder = false,
    bool? isMutating,
    String? mutationError,
    bool clearMutationError = false,
  }) {
    return NazdikwalaOrderPopupState(
      activeOrder: clearActiveOrder ? null : (activeOrder ?? this.activeOrder),
      isMutating: isMutating ?? this.isMutating,
      mutationError: clearMutationError
          ? null
          : (mutationError ?? this.mutationError),
    );
  }
}

class NazdikwalaOrderPopupNotifier extends Notifier<NazdikwalaOrderPopupState> {
  static const _pollInterval = Duration(seconds: 15);

  Timer? _poll;
  final Set<String> _handledOrderIds = {};
  Set<String> _dismissedOrderIds = {};

  @override
  NazdikwalaOrderPopupState build() {
    ref.onDispose(_stopPoll);
    ref.listen(nazdikwalaIntegrationProvider, (_, next) {
      _syncPolling(next);
    });
    Future.microtask(
      () => _syncPolling(ref.read(nazdikwalaIntegrationProvider)),
    );
    ref.listen(authProvider, (prev, next) {
      final prevBiz = _businessIdFromToken(prev?.session?.accessToken);
      final nextBiz = _businessIdFromToken(next.session?.accessToken);
      if (prevBiz != nextBiz) {
        _handledOrderIds.clear();
        _dismissedOrderIds = {};
        state = const NazdikwalaOrderPopupState();
        unawaited(_loadDismissedIds());
      }
      _syncPolling(ref.read(nazdikwalaIntegrationProvider));
    });
    return const NazdikwalaOrderPopupState();
  }

  String? _businessIdFromToken(String? token) {
    if (token == null || token.isEmpty) return null;
    return JwtUtils.businessId(token);
  }

  String? _businessId() {
    final token = ref.read(authProvider).session?.accessToken;
    return _businessIdFromToken(token);
  }

  bool _shouldPoll() {
    // The integration can still read as connected after sign-out.
    if (ref.read(authProvider).session == null) return false;
    final integration = ref.read(nazdikwalaIntegrationProvider);
    if (integration.phase != NazdikwalaIntegrationUiPhase.connected) {
      return false;
    }
    return integration.status?.orderPopupsEnabled == true;
  }

  void _syncPolling(NazdikwalaIntegrationState integration) {
    if (!_shouldPoll()) {
      _stopPoll();
      if (state.activeOrder != null) {
        state = state.copyWith(clearActiveOrder: true);
      }
      return;
    }
    unawaited(_loadDismissedIds());
    _startPoll();
    unawaited(_pollPendingOrders());
  }

  void _startPoll() {
    if (_poll != null) return;
    _poll = Timer.periodic(_pollInterval, (_) {
      unawaited(_pollPendingOrders());
    });
  }

  void _stopPoll() {
    _poll?.cancel();
    _poll = null;
  }

  Future<void> _loadDismissedIds() async {
    final businessId = _businessId();
    if (businessId == null) return;
    final storage = await ref.read(storageServiceProvider.future);
    _dismissedOrderIds = NazdikwalaOrderPopupLocalStore.readDismissedIds(
      storage,
      businessId,
    );
  }

  Future<void> _pollPendingOrders() async {
    if (!_shouldPoll() || state.activeOrder != null || state.isMutating) {
      return;
    }
    try {
      final repo = await ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      final pending = await repo.listOnlineOrders(status: 'pending');
      for (final order in pending) {
        if (!order.isPendingVendorDecision) continue;
        if (_handledOrderIds.contains(order.id)) continue;
        if (_dismissedOrderIds.contains(order.id)) continue;
        state = NazdikwalaOrderPopupState(activeOrder: order);
        return;
      }
    } on Object {
      // Silent — next poll retries.
    }
  }

  Future<void> dismissActive() async {
    final order = state.activeOrder;
    if (order == null) return;
    _handledOrderIds.add(order.id);
    final businessId = _businessId();
    if (businessId != null) {
      final storage = await ref.read(storageServiceProvider.future);
      await NazdikwalaOrderPopupLocalStore.addDismissedId(
        storage,
        businessId,
        order.id,
      );
      _dismissedOrderIds.add(order.id);
    }
    state = state.copyWith(clearActiveOrder: true, clearMutationError: true);
    unawaited(_pollPendingOrders());
  }

  Future<void> acceptActive() => _mutateActive(
    (repo, orderId) => repo.acceptOnlineOrder(orderId),
  );

  Future<void> rejectActive() => _mutateActive(
    (repo, orderId) => repo.rejectOnlineOrder(orderId),
  );

  Future<void> _mutateActive(
    Future<void> Function(
      NazdikwalaIntegrationRepository repo,
      String onlineOrderId,
    )
    action,
  ) async {
    final order = state.activeOrder;
    if (order == null || state.isMutating) return;
    state = state.copyWith(isMutating: true, clearMutationError: true);
    try {
      final repo = await ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      await action(repo, order.id);
      _handledOrderIds.add(order.id);
      state = const NazdikwalaOrderPopupState();
      unawaited(_pollPendingOrders());
    } on Object catch (e) {
      state = state.copyWith(
        isMutating: false,
        mutationError: nazdikwalaErrorMessage(e),
      );
    }
  }
}

final nazdikwalaOrderPopupProvider =
    NotifierProvider<NazdikwalaOrderPopupNotifier, NazdikwalaOrderPopupState>(
      NazdikwalaOrderPopupNotifier.new,
    );
