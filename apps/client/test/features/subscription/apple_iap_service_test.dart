import 'dart:async';

import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_service.dart';
import 'package:billing_baba/features/subscription/data/apple/apple_store_gateway.dart';
import 'package:billing_baba/features/subscription/data/apple/apple_subscription_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

const _accountId = '3f2b8c1e-5a4d-4e6f-9a7b-1c2d3e4f5a6b';

final _product = ProductDetails(
  id: 'bb.pro.1m',
  title: 'Billing Baba Pro',
  description: '1 month',
  price: '₹1,000.00',
  rawPrice: 1000,
  currencyCode: 'INR',
);

PurchaseDetails _purchase(
  PurchaseStatus status, {
  String jws = 'signed.jws.value',
}) {
  return PurchaseDetails(
    purchaseID: 't1',
    productID: _product.id,
    verificationData: PurchaseVerificationData(
      localVerificationData: '',
      serverVerificationData: jws,
      source: 'app_store',
    ),
    transactionDate: '1',
    status: status,
  )..pendingCompletePurchase = true;
}

DioException _http(int status, String code, {String message = 'x'}) {
  final options = RequestOptions(path: '/x');
  return DioException(
    requestOptions: options,
    type: DioExceptionType.badResponse,
    response: Response<Map<String, dynamic>>(
      requestOptions: options,
      statusCode: status,
      data: {
        'error': {'code': code, 'message': message},
      },
    ),
  );
}

class _FakeGateway implements AppleStoreGateway {
  final controller = StreamController<List<PurchaseDetails>>.broadcast();
  final finished = <PurchaseDetails>[];
  List<PurchaseDetails> onBuy = const [];
  List<PurchaseDetails> onRestore = const [];
  bool buyStarts = true;
  int buyCalls = 0;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => controller.stream;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ProductDetailsResponse> queryProducts(Set<String> ids) async =>
      ProductDetailsResponse(
        productDetails: [if (ids.contains(_product.id)) _product],
        notFoundIDs: const [],
      );

  @override
  Future<bool> buy(
    ProductDetails product, {
    required String accountToken,
  }) async {
    buyCalls++;
    expect(accountToken, _accountId);
    Future<void>.microtask(() => controller.add(onBuy));
    return buyStarts;
  }

  @override
  Future<void> restore() async {
    Future<void>.microtask(() => controller.add(onRestore));
  }

  @override
  Future<void> finish(PurchaseDetails purchase) async => finished.add(purchase);
}

class _FakeApi extends AppleSubscriptionApi {
  _FakeApi() : super(Dio());

  Object? verifyError;
  bool eligible = true;
  AppleVerifyResult verifyResult = AppleVerifyResult(
    entitled: true,
    expiresAt: DateTime(2030),
    providerStatus: 'active',
  );
  AppleRestoreResult restoreResult = const AppleRestoreResult(
    restored: 1,
    failed: 0,
    entitled: true,
  );
  final verified = <String>[];

  @override
  Future<AppleVerifyResult> verify(String signedTransaction) async {
    verified.add(signedTransaction);
    final error = verifyError;
    if (error != null) throw error;
    return verifyResult;
  }

  @override
  Future<AppleRestoreResult> restore(List<String> signedTransactions) async =>
      restoreResult;

  @override
  Future<AppleEligibility> eligibility() async => AppleEligibility(
    eligible: eligible,
    reason: eligible ? null : 'Plan active through another payment method.',
  );
}

void main() {
  late _FakeGateway gateway;
  late _FakeApi api;
  late AppleIapService service;
  var entitlementRefreshes = 0;

  setUp(() {
    gateway = _FakeGateway();
    api = _FakeApi();
    entitlementRefreshes = 0;
    service = AppleIapService(
      gateway: gateway,
      apiLoader: () async => api,
      accountToken: () async => _accountId,
      onEntitlementChanged: () async => entitlementRefreshes++,
      restoreSettleDelay: Duration.zero,
    );
  });

  tearDown(() => service.dispose());

  test(
    'purchase: backend verifies, then the transaction is finished',
    () async {
      gateway.onBuy = [_purchase(PurchaseStatus.purchased)];

      final result = await service.purchase(_product);

      expect(result.status, ApplePurchaseStatus.success);
      expect(api.verified, ['signed.jws.value']);
      expect(gateway.finished, hasLength(1));
      expect(entitlementRefreshes, 1);
    },
  );

  test(
    'purchase failure: transient backend error leaves it unfinished',
    () async {
      gateway.onBuy = [_purchase(PurchaseStatus.purchased)];
      api.verifyError = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionError,
      );

      final result = await service.purchase(_product);

      expect(result.status, ApplePurchaseStatus.pending);
      expect(result.message, contains('Restore Purchases'));
      expect(gateway.finished, isEmpty, reason: 'must be redelivered later');
      expect(entitlementRefreshes, 0);
    },
  );

  test(
    'purchase failure: transaction owned by another account is rejected',
    () async {
      gateway.onBuy = [_purchase(PurchaseStatus.purchased)];
      api.verifyError = _http(409, AppleApiErrorCodes.ownedByOther);

      final result = await service.purchase(_product);

      expect(result.status, ApplePurchaseStatus.failed);
      expect(result.message, contains('another Billing Baba account'));
      expect(gateway.finished, hasLength(1), reason: 'cleared from the queue');
    },
  );

  test('user cancelling the Apple sheet is not an error', () async {
    gateway.onBuy = [_purchase(PurchaseStatus.canceled)];

    final result = await service.purchase(_product);

    expect(result.status, ApplePurchaseStatus.cancelled);
    expect(api.verified, isEmpty);
  });

  test('ask-to-buy: pending purchase reports waiting for approval', () async {
    gateway.onBuy = [_purchase(PurchaseStatus.pending)];

    final result = await service.purchase(_product);

    expect(result.status, ApplePurchaseStatus.pending);
    expect(result.message, contains('approval'));
    expect(gateway.finished, isEmpty);
  });

  test('store error surfaces a friendly message, not a raw error', () async {
    gateway.onBuy = [
      _purchase(PurchaseStatus.error)
        ..error = IAPError(source: 'app_store', code: 'x', message: 'boom'),
    ];

    final result = await service.purchase(_product);

    expect(result.status, ApplePurchaseStatus.failed);
    expect(result.message, isNot(contains('boom')));
  });

  test(
    'never charges when another provider already owns an active plan',
    () async {
      api.eligible = false;

      final result = await service.purchase(_product);

      expect(result.status, ApplePurchaseStatus.failed);
      expect(result.message, contains('another payment method'));
      expect(gateway.buyCalls, 0);
    },
  );

  test('restore purchases: verified by backend, then finished', () async {
    gateway.onRestore = [_purchase(PurchaseStatus.restored)];

    final result = await service.restore();

    expect(result.status, ApplePurchaseStatus.success);
    expect(gateway.finished, hasLength(1));
    expect(entitlementRefreshes, 1);
  });

  test('restore purchases with nothing to restore explains why', () async {
    final result = await service.restore();

    expect(result.status, ApplePurchaseStatus.failed);
    expect(result.message, contains('No purchases were found'));
  });

  test(
    'restore purchases: expired subscription is not reported as active',
    () async {
      gateway.onRestore = [_purchase(PurchaseStatus.restored)];
      api.restoreResult = const AppleRestoreResult(
        restored: 1,
        failed: 0,
        entitled: false,
      );

      final result = await service.restore();

      expect(result.status, ApplePurchaseStatus.failed);
      expect(result.message, contains('No active subscription'));
    },
  );

  test(
    'background renewal is verified and finished without a purchase screen',
    () async {
      service.start();
      gateway.controller.add([_purchase(PurchaseStatus.purchased)]);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(api.verified, hasLength(1));
      expect(gateway.finished, hasLength(1));
      expect(entitlementRefreshes, 1);
    },
  );

  group('entitlements shared across platforms', () {
    test('parses provider fields so Android/desktop can show Apple status', () {
      final e = AccountEntitlements.fromJson({
        'licensed': true,
        'plan': 'pro',
        'planName': 'Billing Baba Pro',
        'status': 'active',
        'provider': 'apple',
        'autoRenews': true,
        'environment': 'Sandbox',
        'providerStatus': 'grace',
      });
      expect(e.isManagedByApple, isTrue);
      expect(e.isManagedByRazorpay, isFalse);
      expect(e.providerStatus, 'grace');
    });

    test('Razorpay entitlements from the existing API keep working', () {
      final e = AccountEntitlements.fromJson({
        'licensed': true,
        'plan': 'pro',
        'planName': 'Billing Baba Pro',
        'status': 'active',
        'provider': 'razorpay',
      });
      expect(e.isManagedByRazorpay, isTrue);
      final legacy = AccountEntitlements.fromJson({'licensed': true});
      expect(legacy.provider, isNull);
      expect(legacy.isManagedByApple, isFalse);
    });
  });
}
