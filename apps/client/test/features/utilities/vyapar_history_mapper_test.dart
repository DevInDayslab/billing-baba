import 'dart:io';

import 'package:billing_baba/features/purchases/purchase_constants.dart';
import 'package:billing_baba/features/sales/sales_constants.dart';
import 'package:billing_baba/features/utilities/application/vyapar_history_mapper.dart';
import 'package:billing_baba/features/utilities/data/vyapar_backup_reader.dart';
import 'package:billing_baba/features/utilities/data/vyapar_history.dart';
import 'package:flutter_test/flutter_test.dart';

VyaparDocument _doc(
  VyaparDocumentKind kind, {
  String party = 'Ravi',
  double paid = 0,
  List<VyaparDocumentLine>? lines,
}) {
  return VyaparDocument(
    kind: kind,
    partyName: party,
    date: DateTime(2026, 4, 1),
    number: '7',
    lines:
        lines ??
        const [
          VyaparDocumentLine(
            itemName: 'Rice',
            quantity: 10,
            unitPrice: 100,
            discountAmount: 100,
            taxPercent: 5,
          ),
        ],
    total: 945,
    paidAmount: paid,
    paymentMode: 'cash',
  );
}

void main() {
  test('sale keeps price, discount and tax, totalling as Vyapar', () {
    final d = _doc(VyaparDocumentKind.sale);
    final draft = VyaparHistoryMapper.salesDraft(d, partyId: 'p1', index: 0);
    expect(draft.documentType, SalesDocumentType.taxInvoice);
    expect(draft.requestedDocumentNumber, '7');
    expect(draft.items.single.discountPercent, closeTo(10, 1e-9));
    expect(VyaparHistoryMapper.appTotal(d), closeTo(945, 0.01));
  });

  test('purchase carries the discounted price with tax, same total', () {
    final d = _doc(VyaparDocumentKind.purchase);
    final draft = VyaparHistoryMapper.purchaseDraft(d, partyId: 'p', index: 0);
    expect(draft.documentType, PurchaseDocumentType.purchaseBill);
    expect(draft.supplierInvoiceNumber, '7');
    expect(VyaparHistoryMapper.appTotal(d), closeTo(945, 0.01));
  });

  test('opening balance + imported effects = balance today', () {
    final docs = [
      _doc(VyaparDocumentKind.sale, paid: 145), // +800
      _doc(VyaparDocumentKind.saleReturn), // -945
      _doc(VyaparDocumentKind.purchase, party: 'Sup'), // -945
    ];
    final payments = [
      VyaparPayment(
        isReceived: true,
        partyName: 'Ravi',
        date: DateTime(2026, 4, 2),
        amount: 300,
        paymentMode: 'upi',
      ),
    ];
    final opening = VyaparHistoryMapper.openingBalances(
      balanceToday: {'Ravi': 1000, 'Sup': -2000},
      documents: docs,
      payments: payments,
    );
    expect(opening['Ravi'], closeTo(1000 - 800 + 945 + 300, 0.01));
    expect(opening['Sup'], closeTo(-2000 + 945, 0.01));
  });

  test('opening stock takes back what bills moved, never below zero', () {
    final stock = VyaparHistoryMapper.openingStock(
      stockToday: {'Rice': 5, 'Dal': 1},
      documents: [
        _doc(VyaparDocumentKind.purchase), // +10 Rice
        _doc(
          VyaparDocumentKind.sale,
          lines: const [
            VyaparDocumentLine(
              itemName: 'Dal',
              quantity: 4,
              unitPrice: 1,
              discountAmount: 0,
              taxPercent: 0,
            ),
          ],
        ),
      ],
    );
    expect(stock['Rice'], 0);
    expect(stock['Dal'], 5);
  });

  final sample = Directory('../../integration_samples/vyapar');
  final files = sample.existsSync()
      ? sample.listSync().whereType<File>().toList()
      : const <File>[];
  test(
    'app totals match Vyapar on the real sample',
    () async {
      final real = await VyaparBackupReader.read(files.first.readAsBytesSync());
      final off = [
        for (final d in real.documents)
          if ((VyaparHistoryMapper.appTotal(d) - d.total).abs() > 1)
            '${d.kind.name} ${d.number}: app ${VyaparHistoryMapper.appTotal(d)}'
                ' vs ${d.total}',
      ];
      // Sale 9 in the sample has a line of 118 but a bill total of 15 in
      // Vyapar itself; everything else must match.
      expect(off, ['sale 9: app 118.0 vs 15.0']);
    },
    skip: files.isEmpty ? 'Vyapar sample not on this machine' : false,
  );

  test(
    'on the real sample, openings + imported bills = Vyapar today',
    () async {
      final real = await VyaparBackupReader.read(files.first.readAsBytesSync());
      final wound = VyaparHistoryMapper.withHistory(real);
      final today = {for (final p in real.parties) p.name: p.balance};
      for (final p in wound.parties) {
        var replay = p.balance;
        for (final d in real.documents.where((d) => d.partyName == p.name)) {
          replay += VyaparHistoryMapper.balanceEffect(d);
        }
        for (final x in real.payments.where((x) => x.partyName == p.name)) {
          replay += VyaparHistoryMapper.paymentEffect(x);
        }
        expect(replay, closeTo(today[p.name]!, 0.01), reason: p.name);
      }
      // Switched-off items that bills use come across.
      expect(wound.items.map((i) => i.name), containsAll(['COKE', 'creme']));
      final first = VyaparHistoryMapper.openingDate(real)!;
      expect(real.documents.every((d) => d.date.isAfter(first)), isTrue);
    },
    skip: files.isEmpty ? 'Vyapar sample not on this machine' : false,
  );
}
