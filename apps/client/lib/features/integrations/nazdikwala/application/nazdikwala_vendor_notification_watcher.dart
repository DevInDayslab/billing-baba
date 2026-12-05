import 'dart:async';

import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/routing/app_routes.dart';
import 'package:billing_baba/features/auth/application/auth_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_chat_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_integration_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_online_orders_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/data/nazdikwala_seen_notifications_local_store.dart';
import 'package:billing_baba/features/integrations/nazdikwala/domain/nazdikwala_chat_models.dart';
import 'package:billing_baba/features/notifications/application/notification_providers.dart';
import 'package:billing_baba/features/notifications/domain/models/notification_model.dart';
import 'package:billing_baba/features/notifications/domain/models/notification_type.dart';
import 'package:billing_baba/shared/utils/jwt_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Notifications to announce on screen, oldest first.
class NazdikwalaToasts extends Notifier<List<AppNotification>> {
  static const _maxVisible = 3;

  @override
  List<AppNotification> build() => const [];

  void show(AppNotification notification) {
    final next = [...state, notification];
    state = next.length > _maxVisible
        ? next.sublist(next.length - _maxVisible)
        : next;
  }

  void dismiss(String id) {
    state = state.where((n) => n.id != id).toList();
  }

  void clear() => state = const [];
}

final nazdikwalaToastsProvider =
    NotifierProvider<NazdikwalaToasts, List<AppNotification>>(
      NazdikwalaToasts.new,
    );

/// The entries of [inbox] that have not been announced yet, oldest first.
List<NazdikwalaVendorNotification> unseenNazdikwalaNotifications(
  List<NazdikwalaVendorNotification> inbox,
  Set<String> seen,
) {
  return inbox.where((n) => !seen.contains(n.id)).toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
}

/// Mirrors the shop's Nazdik Wala inbox (messages, payments, bookings and so
/// on) into Billing Baba notifications.
final nazdikwalaVendorNotificationWatcherProvider =
    Provider<NazdikwalaVendorNotificationWatcher>((ref) {
      final watcher = NazdikwalaVendorNotificationWatcher(ref);
      ref.onDispose(watcher.dispose);
      watcher.start();
      return watcher;
    });

class NazdikwalaVendorNotificationWatcher {
  NazdikwalaVendorNotificationWatcher(this._ref);

  final Ref _ref;
  static const _pollInterval = Duration(seconds: 10);

  Timer? _poll;
  bool _inFlight = false;

  void start() {
    _ref.listen(nazdikwalaIntegrationProvider, (_, _) => _syncPolling());
    _ref.listen(authProvider, (prev, next) {
      if (_businessIdFrom(prev?.session?.accessToken) !=
          _businessIdFrom(next.session?.accessToken)) {
        // Never show one company's alerts or chat inside another.
        _ref.read(nazdikwalaToastsProvider.notifier).clear();
        _ref.read(nazdikwalaSelectedConversationProvider.notifier).select(null);
      }
      _syncPolling();
    });
    unawaited(Future.microtask(_syncPolling));
  }

  void dispose() => _stop();

  void _stop() {
    _poll?.cancel();
    _poll = null;
  }

  String? _businessIdFrom(String? token) {
    if (token == null || token.isEmpty) return null;
    return JwtUtils.businessId(token);
  }

  String? get _businessId =>
      _businessIdFrom(_ref.read(authProvider).session?.accessToken);

  bool get _shouldPoll =>
      _businessId != null &&
      _ref.read(nazdikwalaIntegrationProvider).phase ==
          NazdikwalaIntegrationUiPhase.connected;

  void _syncPolling() {
    if (!_shouldPoll) {
      _stop();
      return;
    }
    if (_poll != null) return;
    _poll = Timer.periodic(_pollInterval, (_) => unawaited(_pollOnce()));
    unawaited(_pollOnce());
    unawaited(_ref.read(nazdikwalaConversationsProvider.notifier).refresh());
  }

  Future<void> _pollOnce() async {
    final businessId = _businessId;
    if (_inFlight || !_shouldPoll || businessId == null) return;
    _inFlight = true;
    try {
      final repo = await _ref.read(
        nazdikwalaMessagingRepositoryProvider.future,
      );
      final inbox = await repo.listNotifications();
      // The company may have changed while the request was out.
      if (_businessId != businessId) return;

      final storage = await _ref.read(storageServiceProvider.future);
      final seen = NazdikwalaSeenNotificationsLocalStore.read(
        storage,
        businessId,
      );
      final fresh = seen == null
          // First run: what is already there is history, not news.
          ? const <NazdikwalaVendorNotification>[]
          : unseenNazdikwalaNotifications(inbox, seen);

      await NazdikwalaSeenNotificationsLocalStore.write(storage, businessId, [
        ...inbox.map((n) => n.id),
        ...?seen,
      ]);
      for (final notification in fresh) {
        await _announce(notification);
      }
      if (fresh.isNotEmpty) _refreshAffected(fresh);
    } on Object {
      // The next poll retries.
    } finally {
      _inFlight = false;
    }
  }

  Future<void> _announce(NazdikwalaVendorNotification source) async {
    if (source.isNewOrderRequest) return;
    final conversationId = source.conversationId;
    final type = conversationId != null
        ? NotificationType.nazdikwalaMessage
        : source.orderId != null
        ? NotificationType.nazdikwalaOnlineOrder
        : NotificationType.nazdikwalaUpdate;
    try {
      final service = await _ref.read(notificationServiceProvider.future);
      final created = await service.createNotification(
        title: source.title,
        body: source.body,
        type: type,
        actionRoute: AppRoutes.home,
        actionPayload: conversationId ?? source.orderId,
        showSystemAlert: true,
        createdAt: source.createdAt,
      );
      // No pop-up for the chat the shop is already looking at.
      final openChat = _ref.read(nazdikwalaSelectedConversationProvider);
      final isOnScreen =
          conversationId != null &&
          conversationId == openChat &&
          _ref.exists(nazdikwalaThreadProvider(conversationId));
      if (!isOnScreen) {
        _ref.read(nazdikwalaToastsProvider.notifier).show(created);
      }
    } on Object {
      // Notifications turned off in preferences.
    }
  }

  void _refreshAffected(List<NazdikwalaVendorNotification> fresh) {
    if (fresh.any((n) => n.conversationId != null)) {
      unawaited(_ref.read(nazdikwalaConversationsProvider.notifier).refresh());
    }
    if (fresh.any((n) => n.orderId != null) &&
        _ref.exists(nazdikwalaOnlineOrdersProvider)) {
      unawaited(_ref.read(nazdikwalaOnlineOrdersProvider.notifier).refresh());
    }
  }
}
