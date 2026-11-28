import 'package:billing_baba/features/integrations/nazdikwala/application/nazdikwala_order_popup_provider.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_new_order_popup.dart';
import 'package:billing_baba/features/integrations/nazdikwala/presentation/nazdikwala_notification_toasts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// App-shell overlay for pending Nazdikwala orders and new notifications.
class NazdikwalaOrderPopupOverlay extends ConsumerWidget {
  const NazdikwalaOrderPopupOverlay({
    required this.child,
    super.key,
  });

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final popup = ref.watch(nazdikwalaOrderPopupProvider);
    final order = popup.activeOrder;

    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        const Positioned(
          top: 56,
          right: 16,
          child: SafeArea(child: NazdikwalaNotificationToasts()),
        ),
        if (order != null)
          Positioned(
            right: 24,
            bottom: 24,
            child: SafeArea(
              child: NazdikwalaNewOrderPopupCard(
                order: order,
                isBusy: popup.isMutating,
              ),
            ),
          ),
      ],
    );
  }
}
