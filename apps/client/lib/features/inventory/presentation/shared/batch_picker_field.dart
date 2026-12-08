import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:flutter/material.dart';

/// Compact picker for the batch a sale line takes stock from.
///
/// "Auto" (reported as `null`) lets the sale take the earliest expiry first.
/// Choosing an expired batch shows an "Expired" flag but is never blocked.
class BatchPickerField extends StatelessWidget {
  const BatchPickerField({
    required this.batches,
    required this.batchNo,
    required this.expDate,
    required this.onPicked,
    this.today,
    super.key,
  });

  static const autoLabel = 'Auto (earliest expiry)';

  final List<StockBatch> batches;
  final String batchNo;
  final DateTime? expDate;
  final ValueChanged<StockBatch?> onPicked;

  /// Overridable for tests; defaults to now.
  final DateTime? today;

  bool get _expired =>
      classifyExpiry(
        expDate: expDate,
        today: today ?? DateTime.now(),
        warnDays: 0,
      ) ==
      ExpiryStatus.expired;

  String _label(StockBatch b) {
    final id = b.identity;
    final name = id.batchNo.isEmpty ? '(no batch no.)' : id.batchNo;
    final exp = id.expDate == null ? 'no expiry' : formatExpiry(id.expDate);
    return '$name · $exp · ${_qty(b.qtyRemaining)} left';
  }

  static String _qty(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final text = batchNo.isEmpty ? autoLabel : batchNo;
    return PopupMenuButton<int>(
      tooltip: 'Choose batch',
      enabled: batches.isNotEmpty,
      onSelected: (index) => onPicked(index < 0 ? null : batches[index]),
      itemBuilder: (context) => [
        const PopupMenuItem(value: -1, child: Text(autoLabel)),
        for (var i = 0; i < batches.length; i++)
          PopupMenuItem(value: i, child: Text(_label(batches[i]))),
      ],
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: batchNo.isEmpty
                    ? AppColors.textSecondary
                    : AppColors.textPrimary,
              ),
            ),
          ),
          if (_expired)
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Text(
                'Expired',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.error,
                ),
              ),
            ),
          const Icon(Icons.arrow_drop_down, size: 16),
        ],
      ),
    );
  }
}
