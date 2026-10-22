import 'package:billing_baba/core/theme/app_theme.dart';
import 'package:billing_baba/features/reports/models/report_models.dart';
import 'package:billing_baba/features/reports/utils/report_formatters.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Ledger-style table for mobile party statement (matches desktop columns).
class MobilePartyStatementTransactionsTable extends StatelessWidget {
  const MobilePartyStatementTransactionsTable({
    required this.entries,
    super.key,
  });

  final List<ReportPartyStatementEntry> entries;

  static final _dateFormat = DateFormat('dd/MM/yyyy');

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _TableHeader(),
        const Divider(height: 1, color: Color(0xFFE8ECF1)),
        for (var i = 0; i < entries.length; i++) ...[
          _TableRow(
            entry: entries[i],
            zebra: i.isOdd,
          ),
          if (i < entries.length - 1)
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
        ],
      ],
    );
  }
}

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: AppColors.textSecondary,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: const [
          Expanded(flex: 22, child: Text('Date', style: style)),
          Expanded(flex: 18, child: Text('Type', style: style)),
          Expanded(flex: 20, child: Text('Ref no.', style: style)),
          Expanded(
            flex: 20,
            child: Text('Total', style: style, textAlign: TextAlign.right),
          ),
          Expanded(
            flex: 20,
            child: Text('Balance', style: style, textAlign: TextAlign.right),
          ),
        ],
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({
    required this.entry,
    required this.zebra,
  });

  final ReportPartyStatementEntry entry;
  final bool zebra;

  @override
  Widget build(BuildContext context) {
    final balanceColor = entry.balance > 0
        ? const Color(0xFFC62828)
        : entry.balance < 0
        ? const Color(0xFF2E7D32)
        : AppColors.textPrimary;

    final rowStyle = TextStyle(
      fontSize: 12,
      color: AppColors.textPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return ColoredBox(
      color: zebra ? const Color(0xFFFAFAFA) : Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm + 2,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 22,
              child: Text(
                MobilePartyStatementTransactionsTable._dateFormat.format(
                  entry.date,
                ),
                style: rowStyle,
              ),
            ),
            Expanded(
              flex: 18,
              child: Text(_formatType(entry.type), style: rowStyle),
            ),
            Expanded(
              flex: 20,
              child: Text(
                entry.refNo.isEmpty ? '-' : entry.refNo,
                style: rowStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              flex: 20,
              child: Text(
                formatReportCurrencyCompact(entry.total),
                style: rowStyle.copyWith(
                  color: const Color(0xFF2E7D32),
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.right,
              ),
            ),
            Expanded(
              flex: 20,
              child: Text(
                formatReportCurrencyCompact(entry.balance),
                style: rowStyle.copyWith(
                  color: balanceColor,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatType(String type) {
    if (type.isEmpty) return type;
    if (type.length == 1) return type.toUpperCase();
    return '${type[0].toUpperCase()}${type.substring(1)}';
  }
}
