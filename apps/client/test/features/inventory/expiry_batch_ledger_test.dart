import 'package:billing_baba/features/inventory/domain/expiry_batch_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

BatchIdentity id({
  String item = 'i1',
  String godown = 'g1',
  String batch = 'B1',
  DateTime? exp,
}) => BatchIdentity(
  itemId: item,
  godownId: godown,
  batchNo: batch,
  expDate: exp,
);

void main() {
  group('foldBatches', () {
    test('sums receipts and subtracts consumption per batch key', () {
      final a = id(exp: DateTime(2027, 1, 31));
      final result = foldBatches([
        BatchMovement(batch: a, qtyDelta: 10),
        BatchMovement(batch: a, qtyDelta: -4),
      ]);
      expect(result, hasLength(1));
      expect(result.single.qtyRemaining, 6);
    });

    test('drops sold-out and oversold batches', () {
      final a = id(batch: 'A');
      final b = id(batch: 'B');
      final result = foldBatches([
        BatchMovement(batch: a, qtyDelta: 5),
        BatchMovement(batch: a, qtyDelta: -5),
        BatchMovement(batch: b, qtyDelta: 2),
        BatchMovement(batch: b, qtyDelta: -3),
      ]);
      expect(result, isEmpty);
    });

    test('keeps same batch number in two godowns separate', () {
      final result = foldBatches([
        BatchMovement(batch: id(godown: 'g1'), qtyDelta: 3),
        BatchMovement(batch: id(godown: 'g2'), qtyDelta: 7),
      ]);
      expect(result.map((b) => b.qtyRemaining).toList()..sort(), [3, 7]);
    });

    test('same batch number with different expiry is a different batch', () {
      final result = foldBatches([
        BatchMovement(batch: id(exp: DateTime(2027, 1, 1)), qtyDelta: 3),
        BatchMovement(batch: id(exp: DateTime(2027, 2, 1)), qtyDelta: 3),
      ]);
      expect(result, hasLength(2));
    });
  });

  group('allocateFefo', () {
    final early = StockBatch(
      identity: id(batch: 'A', exp: DateTime(2027, 1, 31)),
      qtyRemaining: 5,
    );
    final late = StockBatch(
      identity: id(batch: 'B', exp: DateTime(2027, 6, 30)),
      qtyRemaining: 10,
    );
    final noExp = StockBatch(
      identity: id(batch: 'N'),
      qtyRemaining: 100,
    );

    test('takes earliest expiry first, nulls last', () {
      final out = allocateFefo(
        available: [noExp, late, early],
        itemId: 'i1',
        godownId: 'g1',
        qty: 8,
      );
      expect(out.map((a) => a.batchNo), ['A', 'B']);
      expect(out.map((a) => a.qty), [5, 3]);
    });

    test('preferred batch is consumed first, rest by FEFO', () {
      final out = allocateFefo(
        available: [early, late],
        itemId: 'i1',
        godownId: 'g1',
        qty: 12,
        preferredBatchNo: 'B',
      );
      expect(out.map((a) => a.batchNo), ['B', 'A']);
      expect(out.map((a) => a.qty), [10, 2]);
    });

    test('short stock allocates what exists and does not throw', () {
      final out = allocateFefo(
        available: [early, late],
        itemId: 'i1',
        godownId: 'g1',
        qty: 20,
      );
      expect(out.fold<double>(0, (s, a) => s + a.qty), 15);
    });

    test('ignores other items and godowns', () {
      final other = StockBatch(
        identity: id(item: 'i2', batch: 'X', exp: DateTime(2026, 1, 1)),
        qtyRemaining: 50,
      );
      final out = allocateFefo(
        available: [other, early],
        itemId: 'i1',
        godownId: 'g1',
        qty: 2,
      );
      expect(out.single.batchNo, 'A');
    });

    test('non-positive quantity allocates nothing', () {
      expect(
        allocateFefo(
          available: [early],
          itemId: 'i1',
          godownId: 'g1',
          qty: 0,
        ),
        isEmpty,
      );
    });
  });

  group('parseExpiry', () {
    test('mm/yy is the last day of the month', () {
      expect(parseExpiry('02/27'), DateTime(2027, 2, 28));
      expect(parseExpiry('02/28'), DateTime(2028, 2, 29));
      expect(parseExpiry('12/26'), DateTime(2026, 12, 31));
    });

    test('accepts iso and dd/mm/yy', () {
      expect(parseExpiry('2027-03-15'), DateTime(2027, 3, 15));
      expect(parseExpiry('15/03/27'), DateTime(2027, 3, 15));
    });

    test('invalid returns null', () {
      expect(parseExpiry(''), isNull);
      expect(parseExpiry('13/27'), isNull);
      expect(parseExpiry('abc'), isNull);
    });
  });

  group('classifyExpiry', () {
    final today = DateTime(2026, 12, 7, 15, 30);
    ExpiryStatus c(DateTime? d) =>
        classifyExpiry(expDate: d, today: today, warnDays: 30);

    test('boundaries', () {
      expect(c(DateTime(2026, 12, 6)), ExpiryStatus.expired);
      expect(c(DateTime(2026, 12, 7)), ExpiryStatus.critical);
      expect(c(DateTime(2026, 12, 14)), ExpiryStatus.critical);
      expect(c(DateTime(2026, 12, 15)), ExpiryStatus.warning);
      expect(c(DateTime(2027, 1, 6)), ExpiryStatus.warning);
      expect(c(DateTime(2027, 1, 7)), ExpiryStatus.ok);
      expect(c(null), ExpiryStatus.none);
    });

    test('daysLeft is date-only and negative when expired', () {
      expect(daysLeft(DateTime(2026, 12, 7), today), 0);
      expect(daysLeft(DateTime(2026, 12, 12), today), 5);
      expect(daysLeft(DateTime(2026, 12, 4), today), -3);
      expect(daysLeft(null, today), isNull);
    });
  });

  group('BatchAllocation json', () {
    test('round trips', () {
      final list = [
        BatchAllocation(
          batchNo: 'A',
          expDate: DateTime(2027, 1, 31),
          mfgDate: DateTime(2026, 1, 1),
          qty: 2.5,
        ),
        const BatchAllocation(batchNo: '', qty: 1),
      ];
      final back = BatchAllocation.listFromJson(
        BatchAllocation.listToJson(list),
      );
      expect(back, hasLength(2));
      expect(back[0].batchNo, 'A');
      expect(back[0].expDate, DateTime(2027, 1, 31));
      expect(back[0].mfgDate, DateTime(2026, 1, 1));
      expect(back[0].qty, 2.5);
      expect(back[1].expDate, isNull);
    });

    test('bad input yields empty list and empty list encodes to null', () {
      expect(BatchAllocation.listFromJson(null), isEmpty);
      expect(BatchAllocation.listFromJson(''), isEmpty);
      expect(BatchAllocation.listFromJson('garbage'), isEmpty);
      expect(BatchAllocation.listFromJson('{"a":1}'), isEmpty);
      expect(BatchAllocation.listToJson(const []), isNull);
    });
  });

  group('formatExpiry', () {
    test('defaults to dd/mm/yyyy; month/year setting shows mm/yyyy', () {
      expect(formatExpiry(DateTime(2027, 2, 28)), '28/02/2027');
      expect(formatExpiry(DateTime(2027, 2, 15)), '15/02/2027');
      expect(formatExpiry(DateTime(2027, 2, 28), monthYear: true), '02/2027');
      expect(formatExpiry(null), '');
    });

    test('round trips through parseExpiry', () {
      for (final d in [
        DateTime(2027, 2, 28),
        DateTime(2027, 2, 15),
        DateTime(2030, 12, 31),
      ]) {
        expect(parseExpiry(formatExpiry(d)), d);
      }
      expect(
        parseExpiry(formatExpiry(DateTime(2027, 2, 28), monthYear: true)),
        DateTime(2027, 2, 28),
      );
    });
  });

  group('planSaleAllocations', () {
    final a = StockBatch(
      identity: id(batch: 'A', exp: DateTime(2027, 1, 31)),
      qtyRemaining: 5,
    );
    final b = StockBatch(
      identity: id(batch: 'B', exp: DateTime(2027, 6, 30)),
      qtyRemaining: 10,
    );

    test('two lines of the same item do not double-allocate a batch', () {
      final plan = planSaleAllocations(
        lines: const [
          AllocationLine(lineId: 'l1', itemId: 'i1', qty: 4),
          AllocationLine(lineId: 'l2', itemId: 'i1', qty: 4),
        ],
        available: [a, b],
        godownId: 'g1',
      );
      expect(plan['l1']!.map((x) => '${x.batchNo}:${x.qty}'), ['A:4.0']);
      expect(
        plan['l2']!.map((x) => '${x.batchNo}:${x.qty}'),
        ['A:1.0', 'B:3.0'],
      );
    });

    test('a named batch is honoured and stock shortfall is tolerated', () {
      final plan = planSaleAllocations(
        lines: const [
          AllocationLine(lineId: 'l1', itemId: 'i1', qty: 12, batchNo: 'B'),
          AllocationLine(lineId: 'l2', itemId: 'i1', qty: 20),
        ],
        available: [a, b],
        godownId: 'g1',
      );
      expect(plan['l1']!.fold<double>(0, (s, x) => s + x.qty), 12);
      expect(plan['l1']!.first.batchNo, 'B');
      // 15 in total existed; l1 took 12, l2 can only get the last 3.
      expect(plan['l2']!.fold<double>(0, (s, x) => s + x.qty), 3);
    });

    test('lines for items with no batches get an empty plan entry', () {
      final plan = planSaleAllocations(
        lines: const [AllocationLine(lineId: 'l1', itemId: 'other', qty: 2)],
        available: [a],
        godownId: 'g1',
      );
      expect(plan['l1'], isEmpty);
    });
  });

  group('planReturnAllocations', () {
    final src = [
      BatchAllocation(batchNo: 'A', qty: 3, expDate: DateTime(2027, 1, 31)),
      BatchAllocation(batchNo: 'B', qty: 4, expDate: DateTime(2027, 6, 30)),
    ];

    test('a batch named on the line gets the whole return', () {
      final plan = planReturnAllocations(
        lines: [
          AllocationLine(
            lineId: 'l1',
            itemId: 'i1',
            qty: 2,
            batchNo: 'B',
            expDate: DateTime(2027, 6, 30),
          ),
        ],
        sourceByItem: const {},
      );
      expect(plan['l1']!.single.batchNo, 'B');
      expect(plan['l1']!.single.qty, 2);
      expect(plan['l1']!.single.expDate, DateTime(2027, 6, 30));
    });

    test('otherwise it replays the source invoice allocations in order', () {
      final plan = planReturnAllocations(
        lines: const [AllocationLine(lineId: 'l1', itemId: 'i1', qty: 5)],
        sourceByItem: {'i1': src},
      );
      expect(plan['l1']!.map((x) => '${x.batchNo}:${x.qty}'), [
        'A:3.0',
        'B:2.0',
      ]);
    });

    test('returning more than was sold only restores what was allocated', () {
      final plan = planReturnAllocations(
        lines: const [AllocationLine(lineId: 'l1', itemId: 'i1', qty: 50)],
        sourceByItem: {'i1': src},
      );
      expect(plan['l1']!.fold<double>(0, (s, x) => s + x.qty), 7);
    });

    test('no batch and no source means nothing to restore', () {
      final plan = planReturnAllocations(
        lines: const [AllocationLine(lineId: 'l1', itemId: 'i1', qty: 2)],
        sourceByItem: const {},
      );
      expect(plan['l1'], isEmpty);
    });
  });

  group('isPastExpiry', () {
    final today = DateTime(2026, 12, 7, 15);
    test('only dates before today are rejected; today is allowed', () {
      expect(isPastExpiry(DateTime(2026, 12, 6), today: today), isTrue);
      expect(isPastExpiry(DateTime(2026, 12, 7), today: today), isFalse);
      expect(isPastExpiry(DateTime(2027, 1, 1), today: today), isFalse);
    });
  });
}
