import { describe, expect, test } from 'bun:test';
import { buildTallyBook } from '../../../src/modules/tally-export/build-tally-book';
import type { TallyBook } from '../../../src/modules/tally-export/tally.types';
import { bank, cash, item, party, receipt, sale, snapshot } from './snapshot';

const all = { from: null, to: null };

const entries = (book: TallyBook, id: string) => {
  const voucher = book.vouchers.find((v) => v.id === id);
  return Object.fromEntries(
    (voucher?.entries ?? []).map((e) => [e.ledger, e.paise]),
  );
};

const ledger = (book: TallyBook, name: string) =>
  book.ledgers.find((l) => l.name === name);

const balances = (book: TallyBook) =>
  book.vouchers.map(
    (v) =>
      v.entries.reduce((sum, e) => sum + e.paise, 0) +
      v.inventory.reduce((sum, l) => sum + l.paise, 0),
  );

const base = { parties: [party()], items: [item()], accounts: [cash, bank] };

describe('buildTallyBook sales and purchases', () => {
  test('a sale debits the party and credits items and taxes', () => {
    const book = buildTallyBook(
      snapshot({ ...base, documents: [sale()] }),
      all,
    );

    const voucher = book.vouchers[0];
    expect(voucher?.type).toBe('Sales');
    expect(voucher?.party).toBe('Asha Traders');
    expect(entries(book, 'd1')).toEqual({
      'Asha Traders': 11800,
      'Output CGST': -900,
      'Output SGST': -900,
    });
    expect(voucher?.inventory).toEqual([
      {
        item: 'Soap',
        quantity: 2,
        unit: 'pcs',
        ledger: 'Sales',
        paise: -10000,
      },
    ]);
    expect(balances(book)).toEqual([0]);
  });

  test('a rounded total goes to Round Off so the voucher balances', () => {
    const book = buildTallyBook(
      snapshot({ ...base, documents: [sale({ total: '118.40' })] }),
      all,
    );

    expect(entries(book, 'd1')['Round Off']).toBe(-40);
    expect(balances(book)).toEqual([0]);
  });

  test('a large gap from extra charges goes to its own ledger', () => {
    const book = buildTallyBook(
      snapshot({ ...base, documents: [sale({ total: '168.00' })] }),
      all,
    );

    expect(entries(book, 'd1')['Other Charges']).toBe(-5000);
  });

  test('a purchase return is a debit note against input tax', () => {
    const book = buildTallyBook(
      snapshot({
        ...base,
        documents: [sale({ kind: 'purchase_return' })],
      }),
      all,
    );

    expect(book.vouchers[0]?.type).toBe('Debit Note');
    expect(entries(book, 'd1')).toEqual({
      'Asha Traders': 11800,
      'Input CGST': -900,
      'Input SGST': -900,
    });
    expect(book.vouchers[0]?.inventory[0]?.ledger).toBe('Purchases');
    expect(balances(book)).toEqual([0]);
  });

  test('a walk-in sale with no party is taken as cash', () => {
    const book = buildTallyBook(
      snapshot({ ...base, documents: [sale({ partyId: null })] }),
      all,
    );

    expect(entries(book, 'd1').Cash).toBe(11800);
  });
});

describe('buildTallyBook money', () => {
  test('a receipt with discount and TDS settles the whole amount', () => {
    const book = buildTallyBook(
      snapshot({
        ...base,
        payments: [receipt({ discount: '10', tds: '5' })],
      }),
      all,
    );

    expect(entries(book, 'r1')).toEqual({
      Cash: 10000,
      'TDS Receivable': 500,
      'Asha Traders': -10500,
    });
    expect(entries(book, 'r1-discount')).toEqual({
      'Discount Allowed': 1000,
      'Asha Traders': -1000,
    });
    expect(balances(book)).toEqual([0, 0]);
  });

  test('reads a discount the database returns as currency text', () => {
    const book = buildTallyBook(
      snapshot({
        ...base,
        payments: [receipt({ discount: '$1,010.50' })],
      }),
      all,
    );

    expect(entries(book, 'r1-discount')['Discount Allowed']).toBe(101050);
  });

  test('money moved between accounts is a contra', () => {
    const book = buildTallyBook(
      snapshot({
        ...base,
        transfers: [
          {
            id: 't1',
            fromId: 'cash',
            toId: 'bank',
            amount: '50',
            date: '2026-05-12',
            notes: null,
          },
        ],
      }),
      all,
    );

    expect(book.vouchers[0]?.type).toBe('Contra');
    expect(entries(book, 't1')).toEqual({ HDFC: 5000, Cash: -5000 });
  });

  test('a loan repayment splits principal and interest', () => {
    const book = buildTallyBook(
      snapshot({
        ...base,
        loans: [
          {
            id: 'l1',
            name: 'Shop loan',
            openingOutstanding: '900',
            openingAsOf: '2026-04-01',
          },
        ],
        loanTransactions: [
          {
            id: 'lt1',
            loanId: 'l1',
            type: 'repayment',
            principal: '100',
            interest: '9',
            charges: '0',
            accountId: 'bank',
            date: '2026-05-12',
            notes: null,
          },
        ],
      }),
      all,
    );

    expect(entries(book, 'lt1')).toEqual({
      'Shop loan': 10000,
      'Loan Interest': 900,
      HDFC: -10900,
    });
    expect(ledger(book, 'Shop loan')?.openingPaise).toBe(-90000);
  });
});

describe('buildTallyBook period', () => {
  test('earlier entries become opening balances and stock', () => {
    const book = buildTallyBook(
      snapshot({
        parties: [party({ openingBalance: '20' })],
        items: [item()],
        accounts: [cash],
        documents: [sale()],
        payments: [receipt()],
        stockMovements: [
          { itemId: 'i1', type: 'opening', quantity: '10', date: '2026-09-01' },
          { itemId: 'i1', type: 'sale', quantity: '-2', date: '2026-05-10' },
          { itemId: 'i1', type: 'sale', quantity: '-3', date: '2026-07-01' },
        ],
      }),
      { from: '2026-06-01', to: '2026-06-30' },
    );

    expect(book.vouchers).toEqual([]);
    // 20 opening + 118 sale - 100 receipt
    expect(ledger(book, 'Asha Traders')?.openingPaise).toBe(3800);
    // 500 opening + 100 receipt
    expect(ledger(book, 'Cash')?.openingPaise).toBe(60000);
    expect(book.stockItems[0]?.openingQuantity).toBe(8);
    expect(book.stockItems[0]?.openingRatePaise).toBe(4000);
  });
});

describe('buildTallyBook names and warnings', () => {
  test('two parties with one name stay two ledgers', () => {
    const book = buildTallyBook(
      snapshot({
        parties: [party(), party({ id: 'p2', name: 'asha traders' })],
      }),
      all,
    );

    expect(book.ledgers.map((l) => l.name)).toEqual([
      'Asha Traders',
      'asha traders (2)',
    ]);
  });

  test('a party named Cash does not merge with the cash ledger', () => {
    const book = buildTallyBook(
      snapshot({ accounts: [cash], parties: [party({ name: 'Cash' })] }),
      all,
    );

    expect(ledger(book, 'Cash')?.parent).toBe('Cash-in-Hand');
    expect(ledger(book, 'Cash (2)')?.parent).toBe('Sundry Debtors');
  });

  test('names a party whose balance differs from the app', () => {
    const book = buildTallyBook(
      snapshot({
        ...base,
        documents: [sale()],
        partyLedger: [{ partyId: 'p1', debit: '150', credit: '0' }],
      }),
      all,
    );

    expect(book.warnings.join(' ')).toContain('Asha Traders');
  });

  test('stays quiet when balances agree', () => {
    const book = buildTallyBook(
      snapshot({
        ...base,
        documents: [sale()],
        partyLedger: [{ partyId: 'p1', debit: '118', credit: '0' }],
      }),
      all,
    );

    expect(book.warnings).toEqual([]);
  });

  test('flags a billed unit that differs from the stock unit', () => {
    const doc = sale();
    const book = buildTallyBook(
      snapshot({
        ...base,
        documents: [{ ...doc, lines: [{ ...doc.lines[0]!, unit: 'box' }] }],
      }),
      all,
    );

    expect(book.vouchers[0]?.inventory[0]?.unit).toBe('pcs');
    expect(book.warnings.join(' ')).toContain('Soap');
  });
});
