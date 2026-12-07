import 'package:billing_baba/core/database/app_database_provider.dart';
import 'package:billing_baba/features/business/application/business_service.dart';
import 'package:billing_baba/features/inventory/data/expiring_stock_loader.dart';
import 'package:billing_baba/features/inventory/domain/expiring_stock.dart';
import 'package:billing_baba/features/settings/application/expiry_tracking_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Every batch with an expiry date (no window cut-off); the report filters it.
final expiringStockReportProvider =
    FutureProvider.autoDispose<List<ExpiringStockRow>>((ref) async {
      final businessId = ref.watch(currentBusinessProvider)?.id;
      if (businessId == null) return const [];
      return ExpiringStockLoader(ref.watch(appDatabaseProvider)).load(
        businessId: businessId,
        warnDays: 36500,
      );
    });

class ExpiringReportFilterNotifier extends Notifier<ExpiringReportFilter> {
  @override
  ExpiringReportFilter build() => ExpiringReportFilter.withinWarnWindow;

  // A method (not a setter) so callers read as an intent: select(filter).
  // ignore: use_setters_to_change_properties
  void select(ExpiringReportFilter filter) => state = filter;
}

final expiringReportFilterProvider =
    NotifierProvider<ExpiringReportFilterNotifier, ExpiringReportFilter>(
      ExpiringReportFilterNotifier.new,
    );

/// Warn window used by the report's "within warning window" filter.
final expiringReportWarnDaysProvider = Provider<int>(
  (ref) => ref.watch(expiryTrackingValueProvider).warnDays,
);
