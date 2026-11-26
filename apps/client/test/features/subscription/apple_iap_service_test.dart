import 'dart:async';

import 'package:billing_baba/features/licensing/domain/account_entitlements.dart';
import 'package:billing_baba/features/subscription/application/apple/apple_iap_service.dart';
import 'package:billing_baba/features/subscription/data/apple/apple_store_gateway.dart';
import 'package:billing_baba/features/subscription/data/apple/apple_subscription_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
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
  bool buyStarts = true;
  Object? buyError;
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
    final error = buyError;
    if (error != null) throw error;
    Future<void>.microtask(() => controller.add(onBuy));
    return buyStarts;
  }

  List<PurchaseDetails> pending = [];
  List<PurchaseDetails> owned = const [];
  List<PurchaseDetails> ownedAfterSync = const [];
  int syncCalls = 0;

  @override
  Future<List<PurchaseDetails>> unfinished() async => List.of(pending);

  @override
  Future<List<PurchaseDetails>> currentEntitlements() async => owned;

  @override
  Future<void> sync() async {
    syncCalls++;
    owned = ownedAfterSync;
  }

  @override
  Future<void> finish(PurchaseDetails purchase) async {
    finished.add(purchase);
    pending.remove(purchase);
  }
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
      planChangeGrace: const Duration(milliseconds: 20),
      purchaseTimeout: const Duration(milliseconds: 60),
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
    gateway
      ..owned = [_purchase(PurchaseStatus.restored)]
      ..pending = [_purchase(PurchaseStatus.purchased)];

    final result = await service.restore();

    expect(result.status, ApplePurchaseStatus.success);
    expect(gateway.finished, hasLength(1));
    expect(gateway.syncCalls, 0, reason: 'no sign-in prompt when cached');
    expect(entitlementRefreshes, greaterThan(0));
  });

  test('restore purchases with nothing to restore explains why', () async {
    final result = await service.restore();

    expect(result.status, ApplePurchaseStatus.failed);
    expect(result.message, contains('No purchases were found'));
  });

  test(
    'restore purchases: expired subscription is not reported as active',
    () async {
      gateway.owned = [_purchase(PurchaseStatus.restored)];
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

  group('edge cases', () {
    test(
      'restore syncs with the App Store only when nothing is cached',
      () async {
        gateway.ownedAfterSync = [_purchase(PurchaseStatus.restored)];

        final result = await service.restore();

        expect(gateway.syncCalls, 1);
        expect(result.status, ApplePurchaseStatus.success);
      },
    );

    test(
      'an already paid, unfinished purchase is activated, not re-bought',
      () async {
        gateway.pending = [_purchase(PurchaseStatus.purchased)];

        final result = await service.purchase(_product);

        expect(result.status, ApplePurchaseStatus.success);
        expect(gateway.buyCalls, 0, reason: 'must not charge twice');
        expect(gateway.finished, hasLength(1));
      },
    );

    test(
      'an unfinished purchase that still cannot activate blocks re-buying',
      () async {
        gateway.pending = [_purchase(PurchaseStatus.purchased)];
        api.verifyError = _http(500, 'SERVER_ERROR');

        final result = await service.purchase(_product);

        expect(result.status, ApplePurchaseStatus.pending);
        expect(gateway.buyCalls, 0);
        expect(gateway.finished, isEmpty);
      },
    );

    test('syncPending does nothing while signed out', () async {
      final signedOut = AppleIapService(
        gateway: gateway,
        apiLoader: () async => api,
        accountToken: () async => null,
        onEntitlementChanged: () async {},
      );
      gateway.pending = [_purchase(PurchaseStatus.purchased)];

      expect(await signedOut.syncPending(), isEmpty);
      expect(api.verified, isEmpty);
      expect(gateway.finished, isEmpty);
      await signedOut.dispose();
    });

    test('one transaction seen twice at once is verified once', () async {
      final transaction = _purchase(PurchaseStatus.purchased);
      gateway.pending = [transaction];
      service.start();
      gateway.controller.add([transaction]);

      await service.syncPending();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(api.verified, hasLength(1));
    });

    test('a second tap while purchasing is refused', () async {
      gateway.onBuy = [_purchase(PurchaseStatus.purchased)];

      final first = service.purchase(_product);
      final second = await service.purchase(_product);

      expect(second.message, contains('already in progress'));
      expect((await first).status, ApplePurchaseStatus.success);
      expect(gateway.buyCalls, 1);
    });

    test('a cancellation thrown by StoreKit is a cancellation', () async {
      gateway.buyError = PlatformException(
        code: 'storekit2_purchase_cancelled',
      );

      final result = await service.purchase(_product);

      expect(result.status, ApplePurchaseStatus.cancelled);
    });

    test(
      'duplicate unfinished product reports pending, not an error',
      () async {
        gateway.buyError = PlatformException(
          code: 'storekit_duplicate_product_object',
        );

        final result = await service.purchase(_product);

        expect(result.status, ApplePurchaseStatus.pending);
      },
    );

    test(
      'switching duration reported on the current product succeeds',
      () async {
        gateway.onBuy = [
          PurchaseDetails(
            purchaseID: 't2',
            productID: 'bb.pro.1y',
            verificationData: PurchaseVerificationData(
              localVerificationData: '',
              serverVerificationData: 'other.jws',
              source: 'app_store',
            ),
            transactionDate: '1',
            status: PurchaseStatus.purchased,
          )..pendingCompletePurchase = true,
        ];

        final result = await service.purchase(_product);

        expect(result.status, ApplePurchaseStatus.success);
        expect(result.message, contains('next renewal'));
      },
    );

    test('no answer from StoreKit ends as pending, not a hang', () async {
      final result = await service.purchase(_product);

      expect(result.status, ApplePurchaseStatus.pending);
    });

    test('a failed plan refresh does not undo a verified purchase', () async {
      final flaky = AppleIapService(
        gateway: gateway,
        apiLoader: () async => api,
        accountToken: () async => _accountId,
        onEntitlementChanged: () async => throw StateError('offline'),
      );
      gateway.onBuy = [_purchase(PurchaseStatus.purchased)];

      final result = await flaky.purchase(_product);

      expect(result.status, ApplePurchaseStatus.success);
      expect(gateway.finished, hasLength(1));
      await flaky.dispose();
    });

    test(
      'no products from the App Store explains instead of loading forever',
      () async {
        expect(
          service.loadProducts({'missing.product'}),
          throwsA(isA<AppleStoreUnavailableException>()),
        );
      },
    );
  });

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
