import 'dart:convert';

import 'package:billing_baba/core/constants/storage_keys.dart';
import 'package:billing_baba/core/providers/storage_service_provider.dart';
import 'package:billing_baba/core/services/storage_service.dart';
import 'package:billing_baba/features/sales/models/requests/sales_requests.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A payment saved on this device whose create the server has not confirmed.
class PendingPayment {
  const PendingPayment({
    required this.request,
    required this.queuedAt,
    this.attempts = 0,
    this.lastError,
  });

  factory PendingPayment.fromJson(Map<String, dynamic> json) {
    return PendingPayment(
      request: CreatePaymentRequest.fromJson(
        Map<String, dynamic>.from(json['request'] as Map),
      ),
      queuedAt:
          DateTime.tryParse(json['queued_at'] as String? ?? '') ??
          DateTime.now().toUtc(),
      attempts: (json['attempts'] as num?)?.toInt() ?? 0,
      lastError: json['last_error'] as String?,
    );
  }

  /// Always carries a client id ([CreatePaymentRequest.id]).
  final CreatePaymentRequest request;
  final DateTime queuedAt;
  final int attempts;
  final String? lastError;

  String get id => request.id!;

  PendingPayment failedAttempt(String error) => PendingPayment(
    request: request,
    queuedAt: queuedAt,
    attempts: attempts + 1,
    lastError: error,
  );

  Map<String, dynamic> toJson() => {
    'request': request.toJson(),
    'queued_at': queuedAt.toUtc().toIso8601String(),
    'attempts': attempts,
    if (lastError != null) 'last_error': lastError,
  };
}

/// Durable, per-business queue of payments created offline.
///
/// Previously a failed create was retried once, in memory; if that retry also
/// failed (or the app closed) the local ledger copy was orphaned forever. Each
/// entry stays here until the server confirms it, so the payment is retried on
/// every party-ledger sync, and reconciliation knows not to drop its copy.
class PendingPaymentOutbox {
  PendingPaymentOutbox(this._storage);

  final StorageService _storage;

  List<PendingPayment> list(String businessId) {
    final raw = _storage.read(StorageKeys.pendingPaymentsFor(businessId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded)
          if (entry is Map)
            PendingPayment.fromJson(Map<String, dynamic>.from(entry)),
      ];
    } on Object catch (error) {
      debugPrint('[PendingPaymentOutbox] unreadable queue: $error');
      return const [];
    }
  }

  Set<String> ids(String businessId) => {
    for (final entry in list(businessId)) entry.id,
  };

  Future<void> add(String businessId, CreatePaymentRequest request) {
    assert(request.id != null, 'Pending payments need a client id');
    final entries = [
      for (final entry in list(businessId))
        if (entry.id != request.id) entry,
      PendingPayment(request: request, queuedAt: DateTime.now().toUtc()),
    ];
    return _save(businessId, entries);
  }

  Future<void> replace(String businessId, PendingPayment updated) {
    final entries = [
      for (final entry in list(businessId))
        entry.id == updated.id ? updated : entry,
    ];
    return _save(businessId, entries);
  }

  Future<void> remove(String businessId, String paymentId) {
    final entries = [
      for (final entry in list(businessId))
        if (entry.id != paymentId) entry,
    ];
    return _save(businessId, entries);
  }

  Future<void> _save(String businessId, List<PendingPayment> entries) {
    final key = StorageKeys.pendingPaymentsFor(businessId);
    if (entries.isEmpty) return _storage.remove(key);
    return _storage.write(
      key,
      jsonEncode([for (final entry in entries) entry.toJson()]),
    );
  }
}

final pendingPaymentOutboxProvider = FutureProvider<PendingPaymentOutbox>((
  ref,
) async {
  final storage = await ref.watch(storageServiceProvider.future);
  return PendingPaymentOutbox(storage);
});
