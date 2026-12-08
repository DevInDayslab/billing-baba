import 'package:billing_baba/features/parties/models/delete_status_dto.dart';

/// Domain model for party delete eligibility.
class DeleteStatusResponse {
  const DeleteStatusResponse({
    required this.canDelete,
    this.references,
  });

  factory DeleteStatusResponse.fromDto(DeleteStatusDto dto) {
    return DeleteStatusResponse(
      canDelete: dto.canDelete,
      references: dto.references == null
          ? null
          : PartyDeleteReferences.fromDto(dto.references!),
    );
  }

  final bool canDelete;
  final PartyDeleteReferences? references;
}

class PartyDeleteReferences {
  const PartyDeleteReferences({
    required this.sales,
    required this.purchases,
    required this.payments,
    required this.salesReturns,
    required this.purchaseReturns,
    this.openingBalance = 0,
    this.outstandingBalance = 0,
  });

  factory PartyDeleteReferences.fromDto(PartyDeleteReferencesDto dto) {
    return PartyDeleteReferences(
      sales: dto.sales,
      purchases: dto.purchases,
      payments: dto.payments,
      salesReturns: dto.salesReturns,
      purchaseReturns: dto.purchaseReturns,
      openingBalance: dto.openingBalance,
      outstandingBalance: dto.outstandingBalance,
    );
  }

  final int sales;
  final int purchases;
  final int payments;
  final int salesReturns;
  final int purchaseReturns;
  final int openingBalance;
  final int outstandingBalance;

  /// Linked record lines to show in the inactive dialog (counts > 0 only).
  List<PartyDeleteReferenceLine> get visibleLines {
    final lines = <PartyDeleteReferenceLine>[
      if (sales > 0) PartyDeleteReferenceLine(label: 'Sales', count: sales),
      if (purchases > 0)
        PartyDeleteReferenceLine(label: 'Purchases', count: purchases),
      if (payments > 0)
        PartyDeleteReferenceLine(label: 'Payments', count: payments),
      if (salesReturns > 0)
        PartyDeleteReferenceLine(label: 'Sales Returns', count: salesReturns),
      if (purchaseReturns > 0)
        PartyDeleteReferenceLine(
          label: 'Purchase Returns',
          count: purchaseReturns,
        ),
      if (openingBalance > 0)
        const PartyDeleteReferenceLine(label: 'Opening balance', count: 1),
      if (outstandingBalance > 0)
        const PartyDeleteReferenceLine(label: 'Outstanding balance', count: 1),
    ];
    return lines;
  }
}

class PartyDeleteReferenceLine {
  const PartyDeleteReferenceLine({
    required this.label,
    required this.count,
  });

  final String label;
  final int count;
}
