import type { TallySnapshot } from '../../../src/modules/tally-export/tally.types';

export function snapshot(part: Partial<TallySnapshot> = {}): TallySnapshot {
  return {
    parties: [],
    accounts: [],
    units: [{ name: 'Piece', shortName: 'pcs', decimals: 0 }],
    items: [],
    documents: [],
    payments: [],
    expenses: [],
    otherIncomes: [],
    transfers: [],
    adjustments: [],
    taxDeposits: [],
    loans: [],
    loanTransactions: [],
    stockMovements: [],
    partyLedger: [],
    fixedAssetBills: 0,
    ...part,
  };
}

export const party = (
  part: Partial<TallySnapshot['parties'][number]> = {},
): TallySnapshot['parties'][number] => ({
  id: 'p1',
  name: 'Asha Traders',
  type: 'customer',
  openingBalance: '0',
  gstin: null,
  stateCode: null,
  mobile: null,
  email: null,
  deleted: false,
  ...part,
});

export const item = (
  part: Partial<TallySnapshot['items'][number]> = {},
): TallySnapshot['items'][number] => ({
  id: 'i1',
  name: 'Soap',
  categoryName: 'Toiletries',
  unit: 'piece',
  hsn: '3401',
  taxRate: '18',
  purchasePrice: '40',
  deleted: false,
  ...part,
});

export const cash = {
  id: 'cash',
  type: 'cash' as const,
  name: 'Cash in hand',
  openingBalance: '500',
  openingAsOf: '2026-04-01',
  deleted: false,
};

export const bank = {
  id: 'bank',
  type: 'bank' as const,
  name: 'HDFC',
  openingBalance: '1000',
  openingAsOf: '2026-04-01',
  deleted: false,
};

export const sale = (
  part: Partial<TallySnapshot['documents'][number]> = {},
): TallySnapshot['documents'][number] => ({
  id: 'd1',
  kind: 'sale',
  number: 'INV-1',
  reference: null,
  partyId: 'p1',
  date: '2026-05-10',
  total: '118.00',
  tcs: '0',
  notes: null,
  lines: [
    {
      itemId: 'i1',
      quantity: '2',
      unit: 'pcs',
      lineTotal: '118.00',
      cgst: '9.00',
      sgst: '9.00',
      igst: '0',
      cess: '0',
    },
  ],
  ...part,
});

export const receipt = (
  part: Partial<TallySnapshot['payments'][number]> = {},
): TallySnapshot['payments'][number] => ({
  id: 'r1',
  partyId: 'p1',
  direction: 'received',
  amount: '100',
  discount: '0',
  tds: '0',
  mode: 'cash',
  accountId: 'cash',
  date: '2026-05-11',
  reference: null,
  notes: null,
  ...part,
});
