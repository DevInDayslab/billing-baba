/** What the books are built from. Money is decimal text, dates `YYYY-MM-DD`. */
export type TallySnapshot = {
  parties: {
    id: string;
    name: string;
    type: 'customer' | 'supplier' | 'both';
    openingBalance: string;
    gstin: string | null;
    stateCode: string | null;
    mobile: string | null;
    email: string | null;
    deleted: boolean;
  }[];
  /** Cash and bank accounts. */
  accounts: {
    id: string;
    type: 'cash' | 'bank';
    name: string;
    openingBalance: string;
    openingAsOf: string;
    deleted: boolean;
  }[];
  units: { name: string; shortName: string; decimals: number }[];
  items: {
    id: string;
    name: string;
    categoryName: string | null;
    unit: string;
    hsn: string | null;
    taxRate: string | null;
    purchasePrice: string;
    deleted: boolean;
  }[];
  /** Finalized invoices, bills and returns only. */
  documents: {
    id: string;
    kind: 'sale' | 'purchase' | 'sales_return' | 'purchase_return';
    number: string | null;
    reference: string | null;
    partyId: string | null;
    date: string;
    total: string;
    tcs: string;
    notes: string | null;
    lines: {
      itemId: string;
      quantity: string;
      unit: string;
      lineTotal: string;
      cgst: string;
      sgst: string;
      igst: string;
      cess: string;
    }[];
  }[];
  payments: {
    id: string;
    partyId: string;
    direction: 'received' | 'paid';
    amount: string;
    discount: string;
    tds: string;
    mode: string;
    accountId: string | null;
    date: string;
    reference: string | null;
    notes: string | null;
  }[];
  expenses: {
    id: string;
    categoryName: string;
    direct: boolean;
    partyId: string | null;
    amount: string;
    mode: string | null;
    accountId: string | null;
    date: string;
    sourceType: string | null;
    reference: string | null;
    notes: string | null;
  }[];
  otherIncomes: {
    id: string;
    categoryName: string;
    direct: boolean;
    amount: string;
    mode: string | null;
    accountId: string | null;
    date: string;
    notes: string | null;
  }[];
  transfers: {
    id: string;
    fromId: string;
    toId: string;
    amount: string;
    date: string;
    notes: string | null;
  }[];
  adjustments: {
    id: string;
    accountId: string;
    kind: 'increase' | 'decrease';
    amount: string;
    date: string;
    notes: string | null;
  }[];
  taxDeposits: {
    id: string;
    kind: 'tds' | 'tcs';
    amount: string;
    accountId: string | null;
    date: string;
    reference: string | null;
  }[];
  loans: {
    id: string;
    name: string;
    openingOutstanding: string;
    openingAsOf: string;
  }[];
  loanTransactions: {
    id: string;
    loanId: string;
    type: 'increase' | 'repayment' | 'charges';
    principal: string;
    interest: string;
    charges: string;
    accountId: string;
    date: string;
    notes: string | null;
  }[];
  stockMovements: {
    itemId: string;
    type: string;
    quantity: string;
    date: string;
  }[];
  /** The app's own party ledger, to cross-check balances. */
  partyLedger: { partyId: string; debit: string; credit: string }[];
  fixedAssetBills: number;
};

/** Both ends inclusive; null means open-ended. */
export type TallyRange = { from: string | null; to: string | null };

export type TallyVoucherType =
  | 'Sales'
  | 'Purchase'
  | 'Credit Note'
  | 'Debit Note'
  | 'Receipt'
  | 'Payment'
  | 'Contra'
  | 'Journal';

/** `paise` is positive for a debit and negative for a credit. */
export type TallyEntry = { ledger: string; paise: number };

export type TallyInventoryLine = {
  item: string;
  quantity: number;
  unit: string;
  ledger: string;
  paise: number;
};

export type TallyVoucher = {
  id: string;
  type: TallyVoucherType;
  date: string;
  number: string | null;
  reference: string | null;
  narration: string | null;
  party: string | null;
  entries: TallyEntry[];
  inventory: TallyInventoryLine[];
};

export type TallyLedger = {
  name: string;
  parent: string;
  openingPaise: number;
  gstin?: string;
  state?: string;
  phone?: string;
  email?: string;
  dutyHead?: 'Central Tax' | 'State Tax' | 'Integrated Tax' | 'Cess';
};

export type TallyStockItem = {
  name: string;
  group: string | null;
  unit: string;
  hsn: string | null;
  taxRate: number;
  openingQuantity: number;
  openingRatePaise: number;
};

export type TallyBook = {
  units: { symbol: string; name: string; decimals: number }[];
  stockGroups: string[];
  stockItems: TallyStockItem[];
  ledgers: TallyLedger[];
  vouchers: TallyVoucher[];
  warnings: string[];
};
