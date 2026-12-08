import 'dart:convert';

/// Pure batch/expiry ledger. No Flutter or database dependencies.
///
/// Batch quantities are a projection: receipts (+) and consumption (−) are
/// folded per batch identity, so edits, deletes and returns correct
/// themselves by recomputation.

const _epsilon = 0.0001;

DateTime? _dateOnly(DateTime? d) =>
    d == null ? null : DateTime(d.year, d.month, d.day);

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

class BatchIdentity {
  BatchIdentity({
    required this.itemId,
    required this.godownId,
    required this.batchNo,
    DateTime? expDate,
    DateTime? mfgDate,
  }) : expDate = _dateOnly(expDate),
       mfgDate = _dateOnly(mfgDate);

  final String itemId;
  final String godownId;
  final String batchNo;
  final DateTime? expDate;
  final DateTime? mfgDate;

  String get key =>
      '$itemId|$godownId|${batchNo.trim()}|'
      '${expDate == null ? '' : _isoDate(expDate!)}';
}

class BatchMovement {
  const BatchMovement({required this.batch, required this.qtyDelta});

  final BatchIdentity batch;
  final double qtyDelta;
}

class StockBatch {
  const StockBatch({required this.identity, required this.qtyRemaining});

  final BatchIdentity identity;
  final double qtyRemaining;

  String get key => identity.key;
}

/// Sums movements per batch key; drops batches with nothing (or less) left.
List<StockBatch> foldBatches(Iterable<BatchMovement> movements) {
  final identities = <String, BatchIdentity>{};
  final totals = <String, double>{};
  for (final m in movements) {
    final key = m.batch.key;
    final existing = identities[key];
    // Keep a mfg date if any movement for the batch carries one.
    if (existing == null ||
        (existing.mfgDate == null && m.batch.mfgDate != null)) {
      identities[key] = m.batch;
    }
    totals[key] = (totals[key] ?? 0) + m.qtyDelta;
  }
  return [
    for (final entry in totals.entries)
      if (entry.value > _epsilon)
        StockBatch(identity: identities[entry.key]!, qtyRemaining: entry.value),
  ];
}

/// A slice of a sale line's quantity taken from one batch.
class BatchAllocation {
  const BatchAllocation({
    required this.batchNo,
    required this.qty,
    this.expDate,
    this.mfgDate,
  });

  final String batchNo;
  final double qty;
  final DateTime? expDate;
  final DateTime? mfgDate;

  Map<String, dynamic> toJson() => {
    'batch_no': batchNo,
    'qty': qty,
    if (expDate != null) 'exp_date': _isoDate(expDate!),
    if (mfgDate != null) 'mfg_date': _isoDate(mfgDate!),
  };

  static BatchAllocation? _fromJson(Object? raw) {
    if (raw is! Map) return null;
    final qty = double.tryParse(raw['qty']?.toString() ?? '');
    if (qty == null) return null;
    return BatchAllocation(
      batchNo: raw['batch_no']?.toString() ?? '',
      qty: qty,
      expDate: _dateOnly(DateTime.tryParse(raw['exp_date']?.toString() ?? '')),
      mfgDate: _dateOnly(DateTime.tryParse(raw['mfg_date']?.toString() ?? '')),
    );
  }

  static List<BatchAllocation> listFromJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final entry in decoded) ?_fromJson(entry),
      ];
    } on Object {
      return const [];
    }
  }

  static String? listToJson(List<BatchAllocation> list) {
    if (list.isEmpty) return null;
    return jsonEncode([for (final a in list) a.toJson()]);
  }
}

/// Earliest expiry first (nulls last). A preferred batch number is consumed
/// first. Short stock allocates what exists; the remainder is left unassigned.
List<BatchAllocation> allocateFefo({
  required List<StockBatch> available,
  required String itemId,
  required String godownId,
  required double qty,
  String? preferredBatchNo,
}) {
  if (qty <= _epsilon) return const [];
  final preferred = preferredBatchNo?.trim() ?? '';

  int byExpiry(StockBatch a, StockBatch b) {
    final ae = a.identity.expDate;
    final be = b.identity.expDate;
    if (ae == null && be == null) {
      return a.identity.batchNo.compareTo(b.identity.batchNo);
    }
    if (ae == null) return 1;
    if (be == null) return -1;
    final c = ae.compareTo(be);
    return c != 0 ? c : a.identity.batchNo.compareTo(b.identity.batchNo);
  }

  final candidates = available
      .where(
        (b) =>
            b.identity.itemId == itemId &&
            b.identity.godownId == godownId &&
            b.qtyRemaining > _epsilon,
      )
      .toList();
  final first = preferred.isEmpty
      ? <StockBatch>[]
      : (candidates
            .where((b) => b.identity.batchNo.trim() == preferred)
            .toList()
          ..sort(byExpiry));
  final rest = candidates.where((b) => !first.contains(b)).toList()
    ..sort(byExpiry);

  final out = <BatchAllocation>[];
  var needed = qty;
  for (final batch in [...first, ...rest]) {
    if (needed <= _epsilon) break;
    final take = batch.qtyRemaining < needed ? batch.qtyRemaining : needed;
    out.add(
      BatchAllocation(
        batchNo: batch.identity.batchNo,
        qty: take,
        expDate: batch.identity.expDate,
        mfgDate: batch.identity.mfgDate,
      ),
    );
    needed -= take;
  }
  return out;
}

/// Parses `yyyy-MM-dd`, `dd/MM/yy` or `MM/yy` (last day of that month).
DateTime? parseExpiry(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;

  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(text);
  if (iso != null) {
    return _validDate(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
  }

  final dmy = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{2}|\d{4})$').firstMatch(text);
  if (dmy != null) {
    return _validDate(
      _fullYear(dmy.group(3)!),
      int.parse(dmy.group(2)!),
      int.parse(dmy.group(1)!),
    );
  }

  final my = RegExp(r'^(\d{1,2})/(\d{2}|\d{4})$').firstMatch(text);
  if (my != null) {
    final month = int.parse(my.group(1)!);
    final year = _fullYear(my.group(2)!);
    if (month < 1 || month > 12) return null;
    return DateTime(year, month + 1, 0);
  }
  return null;
}

int _fullYear(String raw) {
  final y = int.parse(raw);
  return raw.length == 2 ? 2000 + y : y;
}

DateTime? _validDate(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1) return null;
  final date = DateTime(y, m, d);
  if (date.year != y || date.month != m || date.day != d) return null;
  return date;
}

enum ExpiryStatus { expired, critical, warning, ok, none }

/// Whole days from [today] to [expDate]; negative once expired.
int? daysLeft(DateTime? expDate, DateTime today) {
  final exp = _dateOnly(expDate);
  if (exp == null) return null;
  final t = DateTime.utc(today.year, today.month, today.day);
  final e = DateTime.utc(exp.year, exp.month, exp.day);
  return e.difference(t).inDays;
}

/// True when [expDate] is before [today] (date-only). Newly entered expiry
/// dates must not be in the past; today itself is still allowed.
bool isPastExpiry(DateTime expDate, {DateTime? today}) {
  final days = daysLeft(expDate, today ?? DateTime.now());
  return days != null && days < 0;
}

/// Red threshold is fixed at 7 days; [warnDays] is the amber window.
ExpiryStatus classifyExpiry({
  required DateTime? expDate,
  required DateTime today,
  required int warnDays,
}) {
  final days = daysLeft(expDate, today);
  if (days == null) return ExpiryStatus.none;
  if (days < 0) return ExpiryStatus.expired;
  if (days <= 7) return ExpiryStatus.critical;
  if (days <= warnDays) return ExpiryStatus.warning;
  return ExpiryStatus.ok;
}

/// Display form of an expiry: `dd/mm/yyyy`, or `mm/yyyy` when the item
/// settings use the month/year format. [parseExpiry] reads both back.
String formatExpiry(DateTime? date, {bool monthYear = false}) {
  if (date == null) return '';
  final d = _dateOnly(date)!;
  final yyyy = d.year.toString().padLeft(4, '0');
  final mm = d.month.toString().padLeft(2, '0');
  if (monthYear) return '$mm/$yyyy';
  return '${d.day.toString().padLeft(2, '0')}/$mm/$yyyy';
}

/// One document line as the allocation planners see it.
class AllocationLine {
  const AllocationLine({
    required this.lineId,
    required this.itemId,
    required this.qty,
    this.batchNo = '',
    this.expDate,
  });

  final String lineId;
  final String itemId;
  final double qty;

  /// Batch the user named on the line (empty when none).
  final String batchNo;
  final DateTime? expDate;
}

/// Allocates each sale line from [available], earliest expiry first (or the
/// batch named on the line first). Stock is shared across lines, so two lines
/// of one item never take the same unit twice. Short stock is tolerated: the
/// line gets what exists and the rest stays unassigned.
Map<String, List<BatchAllocation>> planSaleAllocations({
  required List<AllocationLine> lines,
  required List<StockBatch> available,
  required String godownId,
}) {
  var pool = [...available];
  final plan = <String, List<BatchAllocation>>{};
  for (final line in lines) {
    final allocations = allocateFefo(
      available: pool,
      itemId: line.itemId,
      godownId: godownId,
      qty: line.qty,
      preferredBatchNo: line.batchNo,
    );
    plan[line.lineId] = allocations;
    if (allocations.isEmpty) continue;
    final taken = <String, double>{};
    for (final a in allocations) {
      final key = BatchIdentity(
        itemId: line.itemId,
        godownId: godownId,
        batchNo: a.batchNo,
        expDate: a.expDate,
      ).key;
      taken[key] = (taken[key] ?? 0) + a.qty;
    }
    pool = [
      for (final b in pool)
        StockBatch(
          identity: b.identity,
          qtyRemaining: b.qtyRemaining - (taken[b.key] ?? 0),
        ),
    ];
  }
  return plan;
}

/// Decides which batches a sales return puts stock back into: the batch named
/// on the line, otherwise the source invoice's allocations replayed in order.
Map<String, List<BatchAllocation>> planReturnAllocations({
  required List<AllocationLine> lines,
  required Map<String, List<BatchAllocation>> sourceByItem,
}) {
  final queues = {
    for (final entry in sourceByItem.entries)
      entry.key: [...entry.value.map((a) => (a, a.qty))],
  };
  final plan = <String, List<BatchAllocation>>{};
  for (final line in lines) {
    if (line.qty <= _epsilon) {
      plan[line.lineId] = const [];
      continue;
    }
    if (line.batchNo.trim().isNotEmpty || line.expDate != null) {
      plan[line.lineId] = [
        BatchAllocation(
          batchNo: line.batchNo.trim(),
          qty: line.qty,
          expDate: line.expDate,
        ),
      ];
      continue;
    }
    final out = <BatchAllocation>[];
    var needed = line.qty;
    final queue = queues[line.itemId] ?? const [];
    for (var i = 0; i < queue.length && needed > _epsilon; i++) {
      final (source, left) = queue[i];
      if (left <= _epsilon) continue;
      final take = left < needed ? left : needed;
      out.add(
        BatchAllocation(
          batchNo: source.batchNo,
          qty: take,
          expDate: source.expDate,
          mfgDate: source.mfgDate,
        ),
      );
      queue[i] = (source, left - take);
      needed -= take;
    }
    plan[line.lineId] = out;
  }
  return plan;
}
