import 'dart:async';

import 'package:billing_baba/core/network/api_error_parser.dart';
import 'package:billing_baba/features/subscription/data/apple/apple_store_gateway.dart';
import 'package:billing_baba/features/subscription/data/apple/apple_subscription_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

enum ApplePurchaseStatus { success, pending, cancelled, failed }

class ApplePurchaseResult {
  const ApplePurchaseResult(
    this.status, {
    this.message,
    this.expiresAt,
    this.productId,
  });

  final ApplePurchaseStatus status;

  /// User-facing text (never a raw exception).
  final String? message;
  final DateTime? expiresAt;
  final String? productId;

  bool get isSuccess => status == ApplePurchaseStatus.success;
}

/// Raised when the App Store cannot be reached or the product is not set up.
class AppleStoreUnavailableException implements Exception {
  const AppleStoreUnavailableException(this.message);

  final String message;

  @override
  String toString() => message;
}

typedef AppleApiLoader = Future<AppleSubscriptionApi> Function();

/// StoreKit 2 purchase handling. Entitlement is never decided locally: every
/// transaction's signed JWS goes to the backend, and a transaction is only
/// **finished** after the backend has accepted it, so an interrupted
/// activation is redelivered by StoreKit on the next launch.
class AppleIapService {
  AppleIapService({
    required this.gateway,
    required this.apiLoader,
    required this.accountToken,
    required this.onEntitlementChanged,
    this.restoreSettleDelay = const Duration(seconds: 2),
    this.purchaseTimeout = const Duration(minutes: 15),
  });

  final AppleStoreGateway gateway;
  final AppleApiLoader apiLoader;

  /// Returns the signed-in account's UUID (used as StoreKit appAccountToken).
  final Future<String?> Function() accountToken;

  /// Called after the backend changed the entitlement (refresh from server).
  final Future<void> Function() onEntitlementChanged;
  final Duration restoreSettleDelay;
  final Duration purchaseTimeout;

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  _ActivePurchase? _active;
  List<PurchaseDetails>? _restoreBuffer;

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// Starts listening for StoreKit transactions (renewals, ask-to-buy
  /// approvals and anything left unfinished from a previous run).
  void start() {
    _subscription ??= gateway.purchaseStream.listen(
      (updates) => unawaited(_onUpdates(updates)),
      onError: (Object _) {},
    );
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
  }

  Future<List<ProductDetails>> loadProducts(Set<String> productIds) async {
    if (productIds.isEmpty) return const [];
    if (!await gateway.isAvailable()) {
      throw const AppleStoreUnavailableException(
        'The App Store is not available right now. Please try again later.',
      );
    }
    final response = await gateway.queryProducts(productIds);
    if (response.error != null) {
      throw const AppleStoreUnavailableException(
        "Couldn't load subscription options from the App Store. "
        'Check your connection and try again.',
      );
    }
    return response.productDetails;
  }

  Future<ApplePurchaseResult> purchase(ProductDetails product) async {
    start();
    if (_active != null) {
      return const ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: 'Another purchase is already in progress.',
      );
    }

    final token = await accountToken();
    if (token == null || !_uuid.hasMatch(token)) {
      return const ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: 'Please sign in again before subscribing.',
      );
    }

    // Never let a user pay Apple while another provider's plan is active.
    try {
      final api = await apiLoader();
      final eligibility = await api.eligibility();
      if (!eligibility.eligible) {
        return ApplePurchaseResult(
          ApplePurchaseStatus.failed,
          message:
              eligibility.reason ??
              'Your plan is already active through another payment method.',
        );
      }
    } on Object catch (error) {
      return ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: describeError(error),
      );
    }

    final active = _ActivePurchase(product.id);
    _active = active;
    try {
      final started = await gateway.buy(product, accountToken: token);
      if (!started) {
        return const ApplePurchaseResult(
          ApplePurchaseStatus.failed,
          message: "The purchase couldn't be started. Please try again.",
        );
      }
      return await active.completer.future.timeout(
        purchaseTimeout,
        onTimeout: () => const ApplePurchaseResult(
          ApplePurchaseStatus.pending,
          message:
              'Your purchase is still being processed. We will update your '
              'plan as soon as Apple confirms it.',
        ),
      );
    } on PlatformException catch (error) {
      return ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: describeError(error),
      );
    } on Object catch (error) {
      return ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: describeError(error),
      );
    } finally {
      _active = null;
    }
  }

  /// "Restore Purchases": re-syncs with the App Store, then asks the backend to
  /// verify every transaction it finds.
  Future<ApplePurchaseResult> restore() async {
    start();
    _restoreBuffer = <PurchaseDetails>[];
    try {
      await gateway.restore();
      await Future<void>.delayed(restoreSettleDelay);
      final found = List<PurchaseDetails>.of(_restoreBuffer ?? const []);
      final signed = <String>{
        for (final d in found)
          if (d.verificationData.serverVerificationData.isNotEmpty)
            d.verificationData.serverVerificationData,
      }.toList();
      if (signed.isEmpty) {
        return const ApplePurchaseResult(
          ApplePurchaseStatus.failed,
          message: 'No purchases were found for this Apple ID.',
        );
      }

      final api = await apiLoader();
      final result = await api.restore(signed);
      if (result.restored > 0) {
        for (final details in found) {
          await _finish(details);
        }
      }
      await onEntitlementChanged();
      if (result.entitled) {
        return const ApplePurchaseResult(ApplePurchaseStatus.success);
      }
      return const ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: 'No active subscription was found for this Apple ID.',
      );
    } on Object catch (error) {
      return ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: describeError(error),
      );
    } finally {
      _restoreBuffer = null;
    }
  }

  Future<void> _onUpdates(List<PurchaseDetails> updates) async {
    for (final details in updates) {
      try {
        await _handle(details);
      } on Object {
        // One bad transaction must not stop the others.
      }
    }
  }

  Future<void> _handle(PurchaseDetails details) async {
    switch (details.status) {
      case PurchaseStatus.pending:
        _resolve(
          details.productID,
          const ApplePurchaseResult(
            ApplePurchaseStatus.pending,
            message:
                'Waiting for approval. Your plan activates automatically once '
                'the purchase is approved.',
          ),
        );
      case PurchaseStatus.canceled:
        await _finish(details);
        _resolve(
          details.productID,
          const ApplePurchaseResult(ApplePurchaseStatus.cancelled),
        );
      case PurchaseStatus.error:
        await _finish(details);
        final cancelled = (details.error?.code ?? '').contains('cancel');
        _resolve(
          details.productID,
          cancelled
              ? const ApplePurchaseResult(ApplePurchaseStatus.cancelled)
              : const ApplePurchaseResult(
                  ApplePurchaseStatus.failed,
                  message: 'The purchase could not be completed.',
                ),
        );
      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        final buffer = _restoreBuffer;
        if (buffer != null) {
          buffer.add(details);
          return;
        }
        await _verifyAndFinish(details);
    }
  }

  Future<void> _verifyAndFinish(PurchaseDetails details) async {
    final signed = details.verificationData.serverVerificationData;
    if (signed.isEmpty) {
      _resolve(
        details.productID,
        const ApplePurchaseResult(
          ApplePurchaseStatus.failed,
          message: "The purchase couldn't be verified. Please try again.",
        ),
      );
      return;
    }

    try {
      final api = await apiLoader();
      final result = await api.verify(signed);
      await _finish(details);
      await onEntitlementChanged();
      _resolve(
        details.productID,
        result.entitled
            ? ApplePurchaseResult(
                ApplePurchaseStatus.success,
                expiresAt: result.expiresAt,
                productId: details.productID,
              )
            : const ApplePurchaseResult(
                ApplePurchaseStatus.failed,
                message: 'This subscription is not active.',
              ),
      );
    } on Object catch (error) {
      final code = error is DioException ? ApiErrorParser.errorCode(error) : '';
      final permanent =
          code == AppleApiErrorCodes.ownedByOther ||
          code == AppleApiErrorCodes.accountMismatch ||
          code == AppleApiErrorCodes.rejected;
      if (permanent) {
        // Valid for someone else / not sellable here: clear it from the queue.
        await _finish(details);
        _resolve(
          details.productID,
          ApplePurchaseResult(
            ApplePurchaseStatus.failed,
            message: describeError(error),
          ),
        );
      } else {
        // Transient (offline, server error): leave the transaction unfinished
        // so StoreKit redelivers it and the plan activates later.
        _resolve(
          details.productID,
          const ApplePurchaseResult(
            ApplePurchaseStatus.pending,
            message:
                'Your purchase went through with Apple, but we could not '
                'activate it yet. Keep the app open with an internet '
                'connection, or tap Restore Purchases.',
          ),
        );
      }
    }
  }

  Future<void> _finish(PurchaseDetails details) async {
    if (details.pendingCompletePurchase) {
      await gateway.finish(details);
    }
  }

  void _resolve(String productId, ApplePurchaseResult result) {
    final active = _active;
    if (active != null &&
        active.productId == productId &&
        !active.completer.isCompleted) {
      active.completer.complete(result);
    }
  }

  /// Maps any error to text safe to show to the user.
  static String describeError(Object error) {
    if (error is AppleStoreUnavailableException) return error.message;
    if (error is DioException) {
      final code = ApiErrorParser.errorCode(error);
      switch (code) {
        case AppleApiErrorCodes.ownedByOther:
          return 'This Apple subscription is already linked to another '
              'Billing Baba account.';
        case AppleApiErrorCodes.accountMismatch:
          return 'This purchase was made for a different Billing Baba '
              'account. Sign in with that account to use it.';
        case AppleApiErrorCodes.rejected:
          return 'This subscription is not available for purchase.';
        case AppleApiErrorCodes.notConfigured:
          return 'Subscriptions are temporarily unavailable. Please try '
              'again later.';
      }
      switch (error.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return 'No internet connection. Check your connection and try '
              'again.';
        case DioExceptionType.badResponse:
        case DioExceptionType.badCertificate:
        case DioExceptionType.cancel:
        case DioExceptionType.unknown:
          break;
      }
      final message = ApiErrorParser.errorMessage(error);
      if (message != null && message.isNotEmpty) return message;
    }
    if (error is PlatformException) {
      return "The App Store couldn't complete the request. Please try again.";
    }
    return 'Something went wrong. Please try again.';
  }
}

class _ActivePurchase {
  _ActivePurchase(this.productId);

  final String productId;
  final Completer<ApplePurchaseResult> completer =
      Completer<ApplePurchaseResult>();
}
