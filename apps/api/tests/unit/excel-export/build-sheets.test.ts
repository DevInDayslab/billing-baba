import { describe, expect, test } from 'bun:test';
import {
  buildSheets,
  type ExcelData,
} from '../../../src/modules/excel-export/build-sheets';

const data = (part: Partial<ExcelData> = {}): ExcelData => ({
  salesDocuments: [],
  salesLines: [],
  purchaseDocuments: [],
  purchaseLines: [],
  payments: [],
  expenses: [],
  otherIncomes: [],
  movements: [],
  loanTransactions: [],
  ...part,
});

const invoice = {
  id: 'd1',
  type: 'tax_invoice',
  number: 'INV-1',
  date: '2026-05-10',
  party: 'Asha',
  status: 'finalized',
  taxable: '100',
  tax: '18',
  total: '118',
  notes: null,
};

const line = {
  documentId: 'd1',
  item: 'Soap',
  quantity: '2',
  unit: 'pcs',
  rate: '50',
  discount: '0',
  taxRate: '18',
  total: '118',
};

const all = { from: null, to: null };

describe('buildSheets', () => {
  test('sales come with a sheet of their items', () => {
    const sheets = buildSheets(
      data({ salesDocuments: [invoice], salesLines: [line] }),
      ['sales'],
      all,
    );

    expect(sheets.map((s) => s.name)).toEqual(['Sales', 'Sale Items']);
    expect(sheets[0]?.rows).toEqual([
      ['2026-05-10', 'INV-1', 'Asha', 'finalized', 100, 18, 118, ''],
    ]);
    expect(sheets[1]?.rows).toEqual([
      ['2026-05-10', 'INV-1', 'Asha', 'Soap', 2, 'pcs', 50, 0, 18, 118],
    ]);
  });

  test('each document type only takes its own documents', () => {
    const sheets = buildSheets(
      data({
        salesDocuments: [invoice, { ...invoice, id: 'e1', type: 'estimate' }],
      }),
      ['estimates'],
      all,
    );

    expect(sheets.map((s) => s.name)).toEqual(['Estimates']);
    expect(sheets[0]?.rows).toHaveLength(1);
  });

  test('keeps only the dates in the period, ends included', () => {
    const on = (id: string, date: string) => ({ ...invoice, id, date });
    const sheets = buildSheets(
      data({
        salesDocuments: [
          on('a', '2026-04-30'),
          on('b', '2026-05-01'),
          on('c', '2026-05-31'),
          on('d', '2026-06-01'),
        ],
      }),
      ['sales'],
      { from: '2026-05-01', to: '2026-05-31' },
    );

    expect(sheets[0]?.rows.map((r) => r[0])).toEqual([
      '2026-05-01',
      '2026-05-31',
    ]);
  });

  test('bank and cash shows money in and out in separate columns', () => {
    const movement = {
      date: '2026-05-10',
      account: 'Cash',
      direction: 'deposit' as const,
      amount: '10',
      kind: 'payment_in',
      description: 'From Asha',
      reference: null,
    };
    const sheets = buildSheets(
      data({
        movements: [movement, { ...movement, direction: 'withdrawal' }],
      }),
      ['bank_cash'],
      all,
    );

    expect(sheets[0]?.rows.map((r) => [r[3], r[4]])).toEqual([
      [10, null],
      [null, 10],
    ]);
  });
});
