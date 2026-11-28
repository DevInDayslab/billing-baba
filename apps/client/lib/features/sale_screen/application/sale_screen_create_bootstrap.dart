import 'package:billing_baba/features/pos/application/pos_cart_provider.dart';
import 'package:billing_baba/features/sale_screen/application/sale_screen_tabs_provider.dart';
import 'package:billing_baba/features/sale_screen/models/sale_screen_order_type.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void _applyPartyToCart({
  required WidgetRef ref,
  required String sessionKey,
  String? partyId,
  String? partyName,
}) {
  final trimmedName = partyName?.trim();
  final hasPartyId = partyId != null && partyId.isNotEmpty;
  final hasName = trimmedName != null && trimmedName.isNotEmpty;
  if (!hasPartyId && !hasName) return;

  ref
      .read(posCartProvider(sessionKey: sessionKey).notifier)
      .setCustomerName(
        hasName ? trimmedName : null,
        partyId: hasPartyId ? partyId : null,
      );
}

/// Applies deep-link / redirect query params to the active sale-screen tab cart.
void applySaleScreenCreateBootstrap({
  required WidgetRef ref,
  required SaleScreenOrderType orderType,
  String? partyId,
  String? partyName,
}) {
  final tabsNotifier = ref.read(saleScreenTabsProvider.notifier);
  var sessionKey = ref.read(saleScreenTabsProvider).activeTab.sessionKey;
  var cart = ref.read(posCartProvider(sessionKey: sessionKey));

  _applyPartyToCart(
    ref: ref,
    sessionKey: sessionKey,
    partyId: partyId,
    partyName: partyName,
  );
  cart = ref.read(posCartProvider(sessionKey: sessionKey));

  if (cart.items.isNotEmpty) {
    if (tabsNotifier.canAddTab) {
      tabsNotifier.addTab();
      sessionKey = ref.read(saleScreenTabsProvider).activeTab.sessionKey;
      _applyPartyToCart(
        ref: ref,
        sessionKey: sessionKey,
        partyId: partyId,
        partyName: partyName,
      );
    }
  }

  cart = ref.read(posCartProvider(sessionKey: sessionKey));
  final cartNotifier = ref.read(
    posCartProvider(sessionKey: sessionKey).notifier,
  );

  if (cart.items.isNotEmpty) {
    cartNotifier.prepareNewDocument(orderType);
  } else if (cart.orderType != orderType) {
    cartNotifier.setOrderType(orderType);
  }
}
