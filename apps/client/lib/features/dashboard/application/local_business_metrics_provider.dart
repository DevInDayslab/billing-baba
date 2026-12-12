import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/core/providers/async_provider_guard.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/dashboard/application/local_business_metrics_service.dart';
import 'package:billing_baba/features/parties/application/party_ledger_service.dart';
import 'package:billing_baba/features/parties/application/party_service.dart';
import 'package:billing_baba/features/purchases/application/purchase_service.dart';
import 'package:billing_baba/features/sales/application/sales_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Business id reader that stays safe after its provider is disposed.
///
/// A query that started before the provider rebuilt (business switched,
/// dependency refreshed) may still ask for the id afterwards. Reading through
/// the dead `ref` throws, so once unmounted this answers with the last id it
/// saw.
String Function() safeBusinessIdReader({
  required bool Function() isMounted,
  required String Function() read,
  required String initial,
}) {
  var lastKnown = initial;
  return () {
    if (isMounted()) lastKnown = read();
    return lastKnown;
  };
}

final localBusinessMetricsServiceProvider =
    FutureProvider<LocalBusinessMetricsService>((ref) async {
      // Survives after [reportsServiceProvider] finishes so [businessIdReader]
      // can safely read the current business id during report queries.
      ref.keepAlive();

      final db = ref.watch(appDatabaseProvider);
      ref.watch(currentBusinessProvider);
      final partyService = await ref.watch(partyServiceProvider.future);
      if (!ref.mounted) throw const AsyncProviderStaleBuild();
      final partyLedgerService = await ref.watch(
        partyLedgerServiceProvider.future,
      );
      if (!ref.mounted) throw const AsyncProviderStaleBuild();
      return LocalBusinessMetricsService(
        db: db,
        businessIdReader: safeBusinessIdReader(
          isMounted: () => ref.mounted,
          read: () => ref.read(currentBusinessProvider)?.id ?? '',
          initial: ref.read(currentBusinessProvider)?.id ?? '',
        ),
        partyLedgerService: partyLedgerService,
        partyService: partyService,
        syncPartyPaymentLedger: () async {
          if (!ref.mounted) return false;
          final salesService = await ref.read(salesServiceProvider.future);
          if (!ref.mounted) return false;
          final received = await salesService
              .syncReceivedPaymentsForPartyLedger();
          if (!ref.mounted) return false;
          final purchaseService = await ref.read(
            purchaseServiceProvider.future,
          );
          if (!ref.mounted) return received;
          final paid = await purchaseService.syncPaidPaymentsForPartyLedger();
          return received && paid;
        },
      );
    });
