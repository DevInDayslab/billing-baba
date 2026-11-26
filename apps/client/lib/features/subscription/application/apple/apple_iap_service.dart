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
/// **finished** after the backend has accepted it (or permanently refused it).
/// Anything left unfinished is retried by [syncPending] — on sign-in, when the
/// app resumes, before a new purchase and from "check status".
class AppleIapService {
  AppleIapService({
    required this.gateway,
    required this.apiLoader,
    required this.accountToken,
    required this.onEntitlementChanged,
    this.log,
    this.purchaseTimeout = const Duration(minutes: 2),
    this.planChangeGrace = const Duration(seconds: 5),
  });

  final AppleStoreGateway gateway;
  final AppleApiLoader apiLoader;

  /// Returns the signed-in account's UUID (used as StoreKit appAccountToken).
  final Future<String?> Function() accountToken;

  /// Called after the backend changed the entitlement (refresh from server).
  final Future<void> Function() onEntitlementChanged;

  /// Diagnostics sink (no tokens or personal data are passed to it).
  final void Function(String message)? log;

  /// How long to wait for activation after the Apple sheet closed.
  final Duration purchaseTimeout;

  /// How long to wait for the bought product before treating an update for a
  /// sibling product as a plan change that applies at the next renewal.
  final Duration planChangeGrace;

  static const _activationPendingMessage =
      'Your purchase went through with Apple, but we could not activate it '
      'yet. Keep the app open with an internet connection, or tap Restore '
      'Purchases.';
  static const _busyResult = ApplePurchaseResult(
    ApplePurchaseStatus.failed,
    message: 'Another purchase is already in progress.',
  );
  static const _signInResult = ApplePurchaseResult(
    ApplePurchaseStatus.failed,
    message: 'Please sign in again before subscribing.',
  );

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  _ActivePurchase? _active;
  var _busy = false;
  Future<List<ApplePurchaseResult>>? _syncing;
  final _processing = <String, Future<ApplePurchaseResult>>{};

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  /// Starts listening for StoreKit transactions (renewals, ask-to-buy
  /// approvals, purchases made outside the app).
  void start() {
    _subscription ??= gateway.purchaseStream.listen(
      (updates) => unawaited(_onUpdates(updates)),
      onError: (Object error) => log?.call('[IAP] stream error: $error'),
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
        'In-app purchases are turned off or unavailable on this device.',
      );
    }
    final response = await gateway.queryProducts(productIds);
    final error = response.error;
    if (error != null || response.notFoundIDs.isNotEmpty) {
      log?.call(
        '[IAP] product query: found=${response.productDetails.length} '
        'notFound=${response.notFoundIDs} '
        'error=${error == null ? 'none' : '${error.code} ${error.message}'}',
      );
    }
    if (error != null) {
      throw const AppleStoreUnavailableException(
        "Couldn't load subscription options from the App Store. "
        'Check your connection and try again.',
      );
    }
    if (response.productDetails.isEmpty) {
      throw const AppleStoreUnavailableException(
        'Subscriptions are not available from the App Store yet. Please try '
        'again later.',
      );
    }
    return response.productDetails;
  }

  /// Verifies every unfinished transaction. Safe to call at any time; does
  /// nothing while signed out, and concurrent calls share one run.
  Future<List<ApplePurchaseResult>> syncPending() {
    return _syncing ??= _syncPending().whenComplete(() {
      _syncing = null;
    });
  }

  Future<List<ApplePurchaseResult>> _syncPending() async {
    start();
    try {
      if (await accountToken() == null) return const [];
      final pending = await gateway.unfinished();
      return [for (final details in pending) await _process(details)];
    } on Object catch (error) {
      log?.call('[IAP] pending sync failed: ${error.runtimeType}');
      return const [];
    }
  }

  Future<ApplePurchaseResult> purchase(ProductDetails product) async {
    if (_busy) return _busyResult;
    _busy = true;
    try {
      return await _purchase(product);
    } finally {
      _active = null;
      _busy = false;
    }
  }

  Future<ApplePurchaseResult> _purchase(ProductDetails product) async {
    start();
    final token = await accountToken();
    if (token == null || !_uuid.hasMatch(token)) return _signInResult;

    // An earlier unfinished transaction for this product may already be paid
    // for (and StoreKit would refuse to sell it again): settle it first.
    final earlier = (await syncPending()).where(
      (r) => r.productId == product.id,
    );
    for (final result in earlier) {
      if (result.isSuccess) return result;
    }
    if (earlier.any((r) => r.status == ApplePurchaseStatus.pending)) {
      return const ApplePurchaseResult(
        ApplePurchaseStatus.pending,
        message: _activationPendingMessage,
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
        planChangeGrace,
        onTimeout: () async {
          // Switching duration inside the subscription group can report the
          // current product; the change applies at the next renewal.
          if (active.otherProductSucceeded) {
            return ApplePurchaseResult(
              ApplePurchaseStatus.success,
              productId: product.id,
              message: 'Your plan change applies at the next renewal.',
            );
          }
          return active.completer.future.timeout(
            purchaseTimeout,
            onTimeout: () => const ApplePurchaseResult(
              ApplePurchaseStatus.pending,
              message:
                  'Your purchase is still being processed. We will update your '
                  'plan as soon as Apple confirms it.',
            ),
          );
        },
      );
    } on PlatformException catch (error) {
      log?.call('[IAP] purchase error: ${error.code}');
      if (error.code.contains('cancel')) {
        return const ApplePurchaseResult(ApplePurchaseStatus.cancelled);
      }
      if (error.code.contains('duplicate_product')) {
        return const ApplePurchaseResult(
          ApplePurchaseStatus.pending,
          message: _activationPendingMessage,
        );
      }
      return ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: describeError(error),
      );
    } on Object catch (error) {
      return ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: describeError(error),
      );
    }
  }

  /// "Restore Purchases": reads what the Apple ID owns (syncing with the App
  /// Store if nothing is cached yet) and asks the backend to verify it.
  Future<ApplePurchaseResult> restore() async {
    if (_busy) return _busyResult;
    _busy = true;
    start();
    try {
      if (await accountToken() == null) return _signInResult;

      var owned = await gateway.currentEntitlements();
      var unfinished = await gateway.unfinished();
      if (owned.isEmpty && unfinished.isEmpty) {
        await gateway.sync();
        owned = await gateway.currentEntitlements();
        unfinished = await gateway.unfinished();
      }
      final signed = <String>{
        for (final d in [...owned, ...unfinished])
          if (d.verificationData.serverVerificationData.isNotEmpty)
            d.verificationData.serverVerificationData,
      }.take(50).toList();
      if (signed.isEmpty) {
        return const ApplePurchaseResult(
          ApplePurchaseStatus.failed,
          message: 'No purchases were found for this Apple ID.',
        );
      }

      final api = await apiLoader();
      final result = await api.restore(signed);
      // Clears anything the restore just activated from the pending queue.
      await syncPending();
      await _refreshEntitlement();
      if (result.entitled) {
        return const ApplePurchaseResult(ApplePurchaseStatus.success);
      }
      return const ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        message: 'No active subscription was found for this Apple ID.',
      );
    } on PlatformException catch (error) {
      log?.call('[IAP] restore error: ${error.code}');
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
      _busy = false;
    }
  }

  Future<void> _onUpdates(List<PurchaseDetails> updates) async {
    for (final details in updates) {
      try {
        await _handle(details);
      } on Object catch (error) {
        // One bad transaction must not stop the others.
        log?.call('[IAP] update failed: ${error.runtimeType}');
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
        _resolve(
          details.productID,
          const ApplePurchaseResult(ApplePurchaseStatus.cancelled),
        );
        await _finish(details);
      case PurchaseStatus.error:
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
        await _finish(details);
      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        final result = await _process(details);
        _resolve(details.productID, result);
    }
  }

  /// Verifies one transaction. The same transaction arriving from the stream
  /// and from [syncPending] at once is only sent to the backend once.
  Future<ApplePurchaseResult> _process(PurchaseDetails details) {
    final key = details.verificationData.serverVerificationData;
    // A block body: returning the removed future from whenComplete would make
    // this future wait on itself.
    return _processing[key] ??= _verifyAndFinish(details).whenComplete(() {
      _processing.remove(key);
    });
  }

  Future<ApplePurchaseResult> _verifyAndFinish(PurchaseDetails details) async {
    final signed = details.verificationData.serverVerificationData;
    if (signed.isEmpty) {
      return ApplePurchaseResult(
        ApplePurchaseStatus.failed,
        productId: details.productID,
        message: "The purchase couldn't be verified. Please try again.",
      );
    }

    final AppleVerifyResult result;
    try {
      final api = await apiLoader();
      result = await api.verify(signed);
    } on Object catch (error) {
      final code = error is DioException ? ApiErrorParser.errorCode(error) : '';
      final permanent =
          code == AppleApiErrorCodes.ownedByOther ||
          code == AppleApiErrorCodes.accountMismatch ||
          code == AppleApiErrorCodes.rejected;
      log?.call('[IAP] verify failed code=$code permanent=$permanent');
      if (permanent) {
        // Valid for someone else / not sellable here: clear it from the queue
        // (its owner can still use Restore Purchases).
        await _finish(details);
        return ApplePurchaseResult(
          ApplePurchaseStatus.failed,
          productId: details.productID,
          message: describeError(error),
        );
      }
      // Transient (offline, server error): leave it unfinished for a retry.
      return ApplePurchaseResult(
        ApplePurchaseStatus.pending,
        productId: details.productID,
        message: _activationPendingMessage,
      );
    }

    // The backend has recorded it: failures below must not undo that.
    await _finish(details);
    await _refreshEntitlement();
    return result.entitled
        ? ApplePurchaseResult(
            ApplePurchaseStatus.success,
            expiresAt: result.expiresAt,
            productId: details.productID,
          )
        : ApplePurchaseResult(
            ApplePurchaseStatus.failed,
            productId: details.productID,
            message: 'This subscription is not active.',
          );
  }

  Future<void> _refreshEntitlement() async {
    try {
      await onEntitlementChanged();
    } on Object catch (error) {
      log?.call('[IAP] entitlement refresh failed: ${error.runtimeType}');
    }
  }

  Future<void> _finish(PurchaseDetails details) async {
    if (!details.pendingCompletePurchase) return;
    try {
      await gateway.finish(details);
    } on Object catch (error) {
      // Redelivered later; verification is idempotent on the server.
      log?.call('[IAP] finish failed: ${error.runtimeType}');
    }
  }

  void _resolve(String productId, ApplePurchaseResult result) {
    final active = _active;
    if (active == null || active.completer.isCompleted) return;
    if (active.productId == productId) {
      active.completer.complete(result);
    } else if (result.isSuccess) {
      active.otherProductSucceeded = true;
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
  bool otherProductSucceeded = false;
}
