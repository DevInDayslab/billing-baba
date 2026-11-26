import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';

/// Thin seam over StoreKit so the purchase logic can be tested without a device.
abstract class AppleStoreGateway {
  Stream<List<PurchaseDetails>> get purchaseStream;

  Future<bool> isAvailable();

  Future<ProductDetailsResponse> queryProducts(Set<String> productIds);

  /// Starts a purchase. [accountToken] becomes the StoreKit `appAccountToken`
  /// (must be a UUID) so Apple's server notifications can be tied to the account.
  Future<bool> buy(ProductDetails product, {required String accountToken});

  /// Transactions Apple delivered that this app has not finished yet. StoreKit
  /// does not reliably resend them on [purchaseStream], and refuses to sell the
  /// same product again while one exists.
  Future<List<PurchaseDetails>> unfinished();

  /// Latest transaction of each subscription the Apple ID currently owns.
  Future<List<PurchaseDetails>> currentEntitlements();

  /// Re-syncs with the App Store. Apple may ask the user to sign in, so only
  /// call it from an explicit "Restore Purchases".
  Future<void> sync();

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
  Future<List<PurchaseDetails>> unfinished() async => [
    for (final t in await SK2Transaction.unfinishedTransactions())
      _details(t, PurchaseStatus.purchased),
  ];

  @override
  Future<List<PurchaseDetails>> currentEntitlements() async => [
    for (final t in await SK2Transaction.currentEntitlements())
      _details(t, PurchaseStatus.restored),
  ];

  @override
  Future<void> sync() => AppStore().sync();

  @override
  Future<void> finish(PurchaseDetails purchase) =>
      _iap.completePurchase(purchase);

  PurchaseDetails _details(SK2Transaction t, PurchaseStatus status) =>
      SK2PurchaseDetails(
        productID: t.productId,
        purchaseID: t.id,
        verificationData: PurchaseVerificationData(
          localVerificationData: t.jsonRepresentation ?? '',
          // The signed (JWS) transaction the server verifies.
          serverVerificationData: t.receiptData ?? '',
          source: 'app_store',
        ),
        transactionDate: t.purchaseDate,
        status: status,
        appAccountToken: t.appAccountToken,
      );
}
