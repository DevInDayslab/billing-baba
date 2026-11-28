import 'dart:async';

import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_notified_orders_local_store.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_online_order_models.dart';
import 'package:billing_baba/features/notifications/application/notification_providers.dart';
import 'package:billing_baba/features/notifications/domain/models/notification_type.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Polls Nazdikwala for pending orders and mirrors new ones into the app bell.
final nazdikwalaOnlineOrderNotificationWatcherProvider =
    Provider<_NazdikwalaOnlineOrderNotificationWatcher>((ref) {
      final watcher = _NazdikwalaOnlineOrderNotificationWatcher(ref);
      ref.onDispose(watcher.dispose);
      watcher.start();
      return watcher;
    });

class _NazdikwalaOnlineOrderNotificationWatcher {
  _NazdikwalaOnlineOrderNotificationWatcher(this._ref);

  final Ref _ref;
  static const _pollInterval = Duration(seconds: 20);

  Timer? _poll;
  Set<String> _notifiedOrderIds = {};
  bool _bootstrappedPending = false;

  void start() {
    _ref.listen(nazdikwalaIntegrationProvider, (_, next) {
      _syncPolling(next);
    });
    _ref.listen(authProvider, (prev, next) {
      final prevBiz = _businessIdFromToken(prev?.session?.accessToken);
      final nextBiz = _businessIdFromToken(next.session?.accessToken);
      if (prevBiz != nextBiz) {
        _notifiedOrderIds = {};
        _bootstrappedPending = false;
        unawaited(_loadNotifiedIds());
      }
      _syncPolling(_ref.read(nazdikwalaIntegrationProvider));
    });
    Future.microtask(() {
      unawaited(_loadNotifiedIds());
      _syncPolling(_ref.read(nazdikwalaIntegrationProvider));
    });
  }

  void dispose() {
    _poll?.cancel();
    _poll = null;
  }

  String? _businessIdFromToken(String? token) {
    if (token == null || token.isEmpty) return null;
    return JwtUtils.businessId(token);
  }

  String? _businessId() {
    final token = _ref.read(authProvider).session?.accessToken;
    return _businessIdFromToken(token);
  }

  bool _shouldPoll(NazdikwalaIntegrationState integration) {
    return integration.phase == NazdikwalaIntegrationUiPhase.connected;
  }

  void _syncPolling(NazdikwalaIntegrationState integration) {
    if (!_shouldPoll(integration)) {
      _poll?.cancel();
      _poll = null;
      _bootstrappedPending = false;
      return;
    }
    unawaited(_loadNotifiedIds());
    if (_poll != null) return;
    _poll = Timer.periodic(_pollInterval, (_) {
      unawaited(_pollOnce());
    });
    unawaited(_bootstrapExistingPending());
    unawaited(_pollOnce());
  }

  Future<void> _loadNotifiedIds() async {
    final businessId = _businessId();
    if (businessId == null) return;
    final storage = await _ref.read(storageServiceProvider.future);
    _notifiedOrderIds = NazdikwalaNotifiedOrdersLocalStore.readNotifiedIds(
      storage,
      businessId,
    );
  }

  Future<void> _bootstrapExistingPending() async {
    if (_bootstrappedPending) return;
    final businessId = _businessId();
    if (businessId == null) return;

    try {
      final repo = await _ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      final pending = await repo.listOnlineOrders(status: 'pending');
      final storage = await _ref.read(storageServiceProvider.future);
      for (final order in pending) {
        if (!order.isPendingVendorDecision) continue;
        if (_notifiedOrderIds.contains(order.id)) continue;
        _notifiedOrderIds.add(order.id);
        await NazdikwalaNotifiedOrdersLocalStore.addNotifiedId(
          storage,
          businessId,
          order.id,
        );
      }
      _bootstrappedPending = true;
    } on Object {
      // Retry on next sync.
    }
  }

  Future<void> _pollOnce() async {
    final integration = _ref.read(nazdikwalaIntegrationProvider);
    if (!_shouldPoll(integration)) return;
    if (!_bootstrappedPending) {
      await _bootstrapExistingPending();
    }

    try {
      final repo = await _ref.read(
        nazdikwalaIntegrationRepositoryProvider.future,
      );
      final pending = await repo.listOnlineOrders(status: 'pending');
      final newcomers = pending.where(_isNotifiable).toList();
      if (newcomers.isEmpty) return;

      for (final order in newcomers) {
        await _notifyForOrder(order);
      }

      if (_ref.exists(nazdikwalaOnlineOrdersProvider)) {
        unawaited(_ref.read(nazdikwalaOnlineOrdersProvider.notifier).refresh());
      }
    } on Object {
      // Next poll retries.
    }
  }

  bool _isNotifiable(NazdikwalaOnlineOrder order) {
    if (!order.isPendingVendorDecision) return false;
    return !_notifiedOrderIds.contains(order.id);
  }

  Future<void> _notifyForOrder(NazdikwalaOnlineOrder order) async {
    final businessId = _businessId();
    if (businessId == null) return;

    try {
      final notificationService = await _ref.read(
        notificationServiceProvider.future,
      );
      await notificationService.createNotification(
        title: 'New order · ${order.displayOrderNumber}',
        body: order.displaySubtitle,
        type: NotificationType.nazdikwalaOnlineOrder,
        actionRoute: AppRoutes.home,
        actionPayload: order.id,
        showSystemAlert: true,
      );
    } on Object {
      // Preferences may disable the type; still mark seen to avoid spam retries.
    }

    _notifiedOrderIds.add(order.id);
    final storage = await _ref.read(storageServiceProvider.future);
    await NazdikwalaNotifiedOrdersLocalStore.addNotifiedId(
      storage,
      businessId,
      order.id,
    );
  }
}
