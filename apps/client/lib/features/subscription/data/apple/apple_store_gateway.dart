import 'package:in_app_purchase/in_app_purchase.dart';

/// Thin seam over StoreKit so the purchase logic can be tested without a device.
abstract class AppleStoreGateway {
  Stream<List<PurchaseDetails>> get purchaseStream;

  Future<bool> isAvailable();

  Future<ProductDetailsResponse> queryProducts(Set<String> productIds);

  /// Starts a purchase. [accountToken] becomes the StoreKit `appAccountToken`
  /// (must be a UUID) so Apple's server notifications can be tied to the account.
  Future<bool> buy(ProductDetails product, {required String accountToken});

  /// Syncs with the App Store; purchases arrive on [purchaseStream].
  Future<void> restore();

  Future<void> finish(PurchaseDetails purchase);
}

class StoreKitGateway implements AppleStoreGateway {
  StoreKitGateway([InAppPurchase? iap]) : _iap = iap ?? InAppPurchase.instance;

  final InAppPurchase _iap;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => _iap.purchaseStream;

  @override
  Future<bool> isAvailable() => _iap.isAvailable();

  @override
  Future<ProductDetailsResponse> queryProducts(Set<String> productIds) =>
      _iap.queryProductDetails(productIds);

  @override
  Future<bool> buy(ProductDetails product, {required String accountToken}) {
    // Auto-renewable subscriptions are purchased through buyNonConsumable.
    return _iap.buyNonConsumable(
      purchaseParam: PurchaseParam(
        productDetails: product,
        applicationUserName: accountToken,
      ),
    );
  }

  @override
  Future<void> restore() => _iap.restorePurchases();

  @override
  Future<void> finish(PurchaseDetails purchase) =>
      _iap.completePurchase(purchase);
}
