import 'dart:async';

import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_vendor_notification_watcher.dart';
import 'package:billing_baba/features/notifications/application/notification_navigation.dart';
import 'package:billing_baba/features/notifications/application/notification_providers.dart';
import 'package:billing_baba/features/notifications/domain/models/notification_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Short-lived cards for new Nazdik Wala notifications. Desktop has no system
/// alerts, so this is what makes them visible there.
class NazdikwalaNotificationToasts extends ConsumerWidget {
  const NazdikwalaNotificationToasts({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toasts = ref.watch(nazdikwalaToastsProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final toast in toasts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _ToastCard(key: ValueKey(toast.id), notification: toast),
          ),
      ],
    );
  }
}

class _ToastCard extends ConsumerStatefulWidget {
  const _ToastCard({required this.notification, super.key});

  final AppNotification notification;

  @override
  ConsumerState<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends ConsumerState<_ToastCard> {
  static const _visibleFor = Duration(seconds: 7);

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_visibleFor, _dismiss);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _dismiss() {
    if (!mounted) return;
    ref
        .read(nazdikwalaToastsProvider.notifier)
        .dismiss(widget.notification.id);
  }

  void _open() {
    unawaited(
      ref
          .read(notificationActionsProvider.notifier)
          .markRead(widget.notification.id),
    );
    NotificationNavigation.navigate(
      GoRouter.of(context),
      widget.notification,
      ref: ref,
    );
    _dismiss();
  }

  @override
  Widget build(BuildContext context) {
    final notification = widget.notification;
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(12),
      color: AppColors.surface,
      child: InkWell(
        onTap: _open,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 340,
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(notification.type.icon, size: 20, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      notification.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.inter(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // No tooltip: this sits outside the navigator's overlay.
              IconButton(
                onPressed: _dismiss,
                icon: const Icon(Icons.close, size: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
