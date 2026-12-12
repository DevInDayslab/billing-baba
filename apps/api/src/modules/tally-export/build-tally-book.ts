import { formatPaise, parseMoneyToPaise } from '../gst-reports/core/gst-money';
import { GST_STATE_NAMES } from './gst-state-names';
import type {
  TallyBook,
  TallyEntry,
  TallyInventoryLine,
  TallyLedger,
  TallyRange,
  TallySnapshot,
  TallyVoucher,
  TallyVoucherType,
} from './tally.types';

/** Ledgers the books need beyond the business's own parties and accounts. */
const SYSTEM_LEDGERS = {
  sales: { name: 'Sales', parent: 'Sales Accounts' },
  purchases: { name: 'Purchases', parent: 'Purchase Accounts' },
  outputCgst: {
    name: 'Output CGST',
    parent: 'Duties & Taxes',
    dutyHead: 'Central Tax',
  },
  outputSgst: {
    name: 'Output SGST',
    parent: 'Duties & Taxes',
    dutyHead: 'State Tax',
  },
  outputIgst: {
    name: 'Output IGST',
    parent: 'Duties & Taxes',
    dutyHead: 'Integrated Tax',
  },
  outputCess: {
    name: 'Output Cess',
    parent: 'Duties & Taxes',
    dutyHead: 'Cess',
  },
  inputCgst: {
    name: 'Input CGST',
    parent: 'Duties & Taxes',
    dutyHead: 'Central Tax',
  },
  inputSgst: {
    name: 'Input SGST',
    parent: 'Duties & Taxes',
    dutyHead: 'State Tax',
  },
  inputIgst: {
    name: 'Input IGST',
    parent: 'Duties & Taxes',
    dutyHead: 'Integrated Tax',
  },
  inputCess: { name: 'Input Cess', parent: 'Duties & Taxes', dutyHead: 'Cess' },
  tdsReceivable: { name: 'TDS Receivable', parent: 'Current Assets' },
  tdsPayable: { name: 'TDS Payable', parent: 'Duties & Taxes' },
  tcsReceivable: { name: 'TCS Receivable', parent: 'Current Assets' },
  tcsPayable: { name: 'TCS Payable', parent: 'Duties & Taxes' },
  roundOff: { name: 'Round Off', parent: 'Indirect Expenses' },
  otherCharges: { name: 'Other Charges', parent: 'Indirect Incomes' },
  discount: { name: 'Discount Allowed', parent: 'Indirect Expenses' },
  loyalty: { name: 'Loyalty Redeemed', parent: 'Indirect Expenses' },
  adjustments: {
    name: 'Cash & Bank Adjustments',
    parent: 'Indirect Expenses',
  },
  loanInterest: { name: 'Loan Interest', parent: 'Indirect Expenses' },
  loanCharges: { name: 'Loan Charges', parent: 'Indirect Expenses' },
  incomeReceivable: { name: 'Income Receivable', parent: 'Current Assets' },
  cash: { name: 'Cash', parent: 'Cash-in-Hand' },
  bank: { name: 'Bank', parent: 'Bank Accounts' },
} as const satisfies Record<
  string,
  { name: string; parent: string; dutyHead?: TallyLedger['dutyHead'] }
>;

type SystemKey = keyof typeof SYSTEM_LEDGERS;

/** Parents whose balances carry from one period into the next. */
const BALANCE_SHEET_PARENTS = new Set([
  'Sundry Debtors',
  'Sundry Creditors',
  'Cash-in-Hand',
  'Bank Accounts',
  'Duties & Taxes',
  'Current Assets',
  'Loans (Liability)',
]);

const ROUND_OFF_LIMIT = 100;

/**
 * Some columns use Postgres' `money` type, which reads as `$1,234.00`, so
 * the currency sign is dropped before parsing.
 */
const paise = (value: string | null | undefined) =>
  Number(parseMoneyToPaise(value?.replace(/[^0-9.-]/g, '')));

const rupees = (value: number) => `₹${formatPaise(BigInt(value))}`;

function someNames(names: string[]): string {
  const shown = names.slice(0, 5).join(', ');
  return names.length > 5 ? `${shown} and ${names.length - 5} more` : shown;
}

/** Tally treats names as case-insensitive, so clashes get a number. */
function uniqueName(wanted: string, taken: Set<string>): string {
  const base = wanted.trim().replace(/\s+/g, ' ') || 'Unnamed';
  let name = base;
  for (let n = 2; taken.has(name.toLowerCase()); n++) name = `${base} (${n})`;
  taken.add(name.toLowerCase());
  return name;
}

/** Registers each master once, under a name Tally will accept. */
function registry<T extends { name: string }>(taken: Set<string>) {
  const byKey = new Map<string, T>();
  return {
    byKey,
    get(key: string, make: () => T): T {
      let value = byKey.get(key);
      if (!value) {
        value = make();
        value.name = uniqueName(value.name, taken);
        byKey.set(key, value);
      }
      return value;
    },
  };
}

export function buildTallyBook(
  snapshot: TallySnapshot,
  range: TallyRange,
): TallyBook {
  const inRange = (date: string) =>
    (!range.from || date >= range.from) && (!range.to || date <= range.to);
  const beforeRange = (date: string) => !!range.from && date < range.from;

  // System names are kept free so that no party can take them.
  const reserved = new Set(
    Object.values(SYSTEM_LEDGERS).map((l) => l.name.toLowerCase()),
  );
  const ledgerNames = new Set<string>();
  const ledgers = registry<TallyLedger>(ledgerNames);
  const ownLedger = (key: string, make: () => TallyLedger) =>
    ledgers.get(key, () => {
      const ledger = make();
      if (reserved.has(ledger.name.trim().toLowerCase())) {
        ledgerNames.add(ledger.name.trim().toLowerCase());
      }
      return ledger;
    });

  const system = (key: SystemKey): string =>
    ledgers.byKey.get(key)?.name ??
    (() => {
      const spec = SYSTEM_LEDGERS[key];
      ledgerNames.delete(spec.name.toLowerCase());
      return ledgers.get(key, () => ({ ...spec, openingPaise: 0 })).name;
    })();

  // --- Cash, bank, party and loan ledgers -------------------------------

  const accountById = new Map(snapshot.accounts.map((a) => [a.id, a]));
  const cashAccount = snapshot.accounts.find(
    (a) => a.type === 'cash' && !a.deleted,
  );
  const firstBank = snapshot.accounts.find(
    (a) => a.type === 'bank' && !a.deleted,
  );

  const accountLedger = (account: TallySnapshot['accounts'][number]) =>
    ledgers.get(account.type === 'cash' ? 'cash' : account.id, () => ({
      name: account.type === 'cash' ? 'Cash' : account.name,
      parent: account.type === 'cash' ? 'Cash-in-Hand' : 'Bank Accounts',
      openingPaise: paise(account.openingBalance),
    })).name;
  for (const account of snapshot.accounts) {
    if (!account.deleted) accountLedger(account);
  }

  const money = (accountId: string | null, mode: string | null): string => {
    const account =
      (accountId ? accountById.get(accountId) : undefined) ??
      ((mode ?? 'cash') === 'cash' ? cashAccount : firstBank);
    if (account) return accountLedger(account);
    return system((mode ?? 'cash') === 'cash' ? 'cash' : 'bank');
  };

  const partyById = new Map(snapshot.parties.map((p) => [p.id, p]));
  const partyLedger = (id: string): string => {
    const party = partyById.get(id);
    return ownLedger(`party:${id}`, () => ({
      name: party?.name ?? 'Unknown party',
      parent:
        party?.type === 'supplier' ? 'Sundry Creditors' : 'Sundry Debtors',
      openingPaise: paise(party?.openingBalance),
      gstin: party?.gstin ?? undefined,
      state: party?.stateCode
        ? GST_STATE_NAMES[party.stateCode.padStart(2, '0')]
        : undefined,
      phone: party?.mobile ?? undefined,
      email: party?.email ?? undefined,
    })).name;
  };
  for (const party of snapshot.parties) {
    if (!party.deleted) partyLedger(party.id);
  }

  const loanById = new Map(snapshot.loans.map((l) => [l.id, l]));
  const loanLedger = (id: string): string => {
    const loan = loanById.get(id);
    return ownLedger(`loan:${id}`, () => ({
      name: loan?.name ?? 'Loan',
      parent: 'Loans (Liability)',
      openingPaise: 0 - paise(loan?.openingOutstanding),
    })).name;
  };
  for (const loan of snapshot.loans) loanLedger(loan.id);

  const categoryLedger = (
    kind: 'expense' | 'income',
    name: string,
    direct: boolean,
  ) =>
    ownLedger(`${kind}:${name.toLowerCase()}`, () => ({
      name,
      parent:
        kind === 'expense'
          ? `${direct ? 'Direct' : 'Indirect'} Expenses`
          : `${direct ? 'Direct' : 'Indirect'} Incomes`,
      openingPaise: 0,
    })).name;

  // --- Units and stock items --------------------------------------------

  const units = new Map<
    string,
    { symbol: string; name: string; decimals: number }
  >();
  const unitLookup = new Map<string, TallySnapshot['units'][number]>();
  for (const unit of snapshot.units) {
    unitLookup.set(unit.name.toLowerCase(), unit);
    unitLookup.set(unit.shortName.toLowerCase(), unit);
  }
  const unitSymbol = (raw: string): string => {
    const known = unitLookup.get(raw.trim().toLowerCase());
    const symbol = (known?.shortName ?? raw).trim() || 'nos';
    if (!units.has(symbol.toLowerCase())) {
      units.set(symbol.toLowerCase(), {
        symbol,
        name: known?.name ?? symbol,
        decimals: known?.decimals ?? 2,
      });
    }
    return units.get(symbol.toLowerCase())!.symbol;
  };

  const itemById = new Map(snapshot.items.map((i) => [i.id, i]));
  const itemNames = registry<TallyBook['stockItems'][number]>(new Set());
  const stockItem = (id: string) => {
    const item = itemById.get(id);
    return itemNames.get(id, () => ({
      name: item?.name ?? 'Unknown item',
      group: item?.categoryName?.trim() || null,
      unit: unitSymbol(item?.unit ?? 'nos'),
      hsn: item?.hsn?.trim() || null,
      taxRate: Number(item?.taxRate ?? 0),
      openingQuantity: 0,
      openingRatePaise: paise(item?.purchasePrice),
    }));
  };
  for (const item of snapshot.items) {
    if (!item.deleted) stockItem(item.id);
  }

  // --- Vouchers, over all dates so that openings can be worked out ------

  const all: TallyVoucher[] = [];
  const unitMismatches = new Set<string>();

  const add = (
    voucher: Partial<TallyVoucher> & {
      id: string;
      type: TallyVoucherType;
      date: string;
      entries: TallyEntry[];
    },
  ) => {
    const entries = voucher.entries.filter((e) => e.paise !== 0);
    const inventory = voucher.inventory ?? [];
    if (!entries.length && !inventory.length) return;
    all.push({
      number: null,
      reference: null,
      narration: null,
      party: null,
      ...voucher,
      entries,
      inventory,
    });
  };

  /** Debits `to` and credits `from`. */
  const move = (to: string, from: string, amount: number): TallyEntry[] => [
    { ledger: to, paise: amount },
    { ledger: from, paise: 0 - amount },
  ];

  for (const doc of snapshot.documents) {
    const output = doc.kind === 'sale' || doc.kind === 'sales_return';
    const partyDebit = doc.kind === 'sale' || doc.kind === 'purchase_return';
    const sign = partyDebit ? 1 : -1;
    const party = doc.partyId ? partyLedger(doc.partyId) : money(null, 'cash');
    const total = paise(doc.total);
    const goods = system(output ? 'sales' : 'purchases');

    const tax = { cgst: 0, sgst: 0, igst: 0, cess: 0 };
    const inventory: TallyInventoryLine[] = doc.lines.map((line) => {
      const item = stockItem(line.itemId);
      if (unitSymbol(line.unit).toLowerCase() !== item.unit.toLowerCase()) {
        unitMismatches.add(item.name);
      }
      const lineTax = {
        cgst: paise(line.cgst),
        sgst: paise(line.sgst),
        igst: paise(line.igst),
        cess: paise(line.cess),
      };
      tax.cgst += lineTax.cgst;
      tax.sgst += lineTax.sgst;
      tax.igst += lineTax.igst;
      tax.cess += lineTax.cess;
      const value =
        paise(line.lineTotal) -
        lineTax.cgst -
        lineTax.sgst -
        lineTax.igst -
        lineTax.cess;
      return {
        item: item.name,
        quantity: Number(line.quantity),
        unit: item.unit,
        ledger: goods,
        paise: 0 - sign * value,
      };
    });

    const entries: TallyEntry[] = [{ ledger: party, paise: sign * total }];
    const side = output ? 'output' : 'input';
    for (const [kind, key] of [
      ['cgst', 'Cgst'],
      ['sgst', 'Sgst'],
      ['igst', 'Igst'],
      ['cess', 'Cess'],
    ] as const) {
      if (tax[kind]) {
        entries.push({
          ledger: system(`${side}${key}`),
          paise: 0 - sign * tax[kind],
        });
      }
    }
    const tcs = paise(doc.tcs);
    if (tcs) {
      entries.push({
        ledger: system(output ? 'tcsPayable' : 'tcsReceivable'),
        paise: 0 - sign * tcs,
      });
    }

    const gap =
      0 -
      entries.reduce((sum, e) => sum + e.paise, 0) -
      inventory.reduce((sum, l) => sum + l.paise, 0);
    if (gap) {
      entries.push({
        ledger: system(
          Math.abs(gap) <= ROUND_OFF_LIMIT ? 'roundOff' : 'otherCharges',
        ),
        paise: gap,
      });
    }

    add({
      id: doc.id,
      type: {
        sale: 'Sales',
        purchase: 'Purchase',
        sales_return: 'Credit Note',
        purchase_return: 'Debit Note',
      }[doc.kind] as TallyVoucherType,
      date: doc.date,
      number: doc.number,
      reference: doc.reference,
      narration: doc.notes,
      party,
      entries,
      inventory,
    });
  }

  for (const payment of snapshot.payments) {
    const received = payment.direction === 'received';
    const party = partyLedger(payment.partyId);
    const account = money(payment.accountId, payment.mode);
    const cash = paise(payment.amount);
    const tds = paise(payment.tds);
    const common = {
      date: payment.date,
      reference: payment.reference,
      narration: payment.notes,
      party,
    };

    const entries: TallyEntry[] = [
      { ledger: account, paise: received ? cash : -cash },
      { ledger: party, paise: received ? -(cash + tds) : cash + tds },
    ];
    if (tds) {
      entries.push({
        ledger: system(received ? 'tdsReceivable' : 'tdsPayable'),
        paise: received ? tds : -tds,
      });
    }
    add({
      ...common,
      id: payment.id,
      type: received ? 'Receipt' : 'Payment',
      number: payment.reference,
      entries,
    });

    const discount = paise(payment.discount);
    if (discount && received) {
      add({
        ...common,
        id: `${payment.id}-discount`,
        type: 'Journal',
        entries: move(system('discount'), party, discount),
      });
    }
  }

  let partyExpenses = 0;
  for (const expense of snapshot.expenses) {
    // Recorded with its payment, above.
    if (expense.sourceType === 'payment_in_discount') continue;
    const amount = paise(expense.amount);
    const common = {
      id: expense.id,
      date: expense.date,
      reference: expense.reference,
      narration: expense.notes,
    };
    if (expense.sourceType === 'sale_loyalty_redemption' && expense.partyId) {
      add({
        ...common,
        type: 'Journal',
        entries: move(system('loyalty'), partyLedger(expense.partyId), amount),
      });
      continue;
    }
    if (expense.partyId && inRange(expense.date)) partyExpenses++;
    add({
      ...common,
      type: 'Payment',
      entries: move(
        categoryLedger('expense', expense.categoryName, expense.direct),
        money(expense.accountId, expense.mode),
        amount,
      ),
    });
  }

  for (const income of snapshot.otherIncomes) {
    const ledger = categoryLedger('income', income.categoryName, income.direct);
    const amount = paise(income.amount);
    add({
      id: income.id,
      type: income.mode ? 'Receipt' : 'Journal',
      date: income.date,
      narration: income.notes,
      entries: move(
        income.mode
          ? money(income.accountId, income.mode)
          : system('incomeReceivable'),
        ledger,
        amount,
      ),
    });
  }

  for (const transfer of snapshot.transfers) {
    add({
      id: transfer.id,
      type: 'Contra',
      date: transfer.date,
      narration: transfer.notes,
      entries: move(
        money(transfer.toId, 'bank_transfer'),
        money(transfer.fromId, 'bank_transfer'),
        paise(transfer.amount),
      ),
    });
  }

  for (const adjustment of snapshot.adjustments) {
    const up = adjustment.kind === 'increase';
    const account = money(adjustment.accountId, null);
    const other = system('adjustments');
    add({
      id: adjustment.id,
      type: up ? 'Receipt' : 'Payment',
      date: adjustment.date,
      narration: adjustment.notes,
      entries: move(
        up ? account : other,
        up ? other : account,
        paise(adjustment.amount),
      ),
    });
  }

  for (const deposit of snapshot.taxDeposits) {
    add({
      id: deposit.id,
      type: 'Payment',
      date: deposit.date,
      reference: deposit.reference,
      entries: move(
        system(deposit.kind === 'tds' ? 'tdsPayable' : 'tcsPayable'),
        money(deposit.accountId, 'bank_transfer'),
        paise(deposit.amount),
      ),
    });
  }

  for (const txn of snapshot.loanTransactions) {
    const loan = loanLedger(txn.loanId);
    const account = money(txn.accountId, 'bank_transfer');
    const principal = paise(txn.principal);
    const interest = paise(txn.interest);
    const common = { id: txn.id, date: txn.date, narration: txn.notes };
    if (txn.type === 'increase') {
      add({
        ...common,
        type: 'Receipt',
        entries: move(account, loan, principal),
      });
    } else if (txn.type === 'repayment') {
      const entries: TallyEntry[] = [
        { ledger: loan, paise: principal },
        { ledger: account, paise: -(principal + interest) },
      ];
      if (interest) {
        entries.push({ ledger: system('loanInterest'), paise: interest });
      }
      add({ ...common, type: 'Payment', entries });
    } else {
      add({
        ...common,
        type: 'Payment',
        entries: move(system('loanCharges'), account, paise(txn.charges)),
      });
    }
  }

  // --- Opening balances and stock ----------------------------------------

  const openedOn = new Map<string, string>();
  for (const account of snapshot.accounts) {
    const name = ledgers.byKey.get(
      account.type === 'cash' ? 'cash' : account.id,
    )?.name;
    if (name) openedOn.set(name, account.openingAsOf);
  }
  for (const loan of snapshot.loans) {
    openedOn.set(loanLedger(loan.id), loan.openingAsOf);
  }

  const ledgerByName = new Map(
    [...ledgers.byKey.values()].map((l) => [l.name, l]),
  );
  let dropsProfit = false;
  const beforeOpening = new Set<string>();
  for (const voucher of all) {
    for (const entry of voucher.entries) {
      const ledger = ledgerByName.get(entry.ledger)!;
      const since = openedOn.get(entry.ledger);
      if (since && voucher.date < since) {
        if (inRange(voucher.date)) beforeOpening.add(entry.ledger);
        continue;
      }
      if (!beforeRange(voucher.date)) continue;
      if (BALANCE_SHEET_PARENTS.has(ledger.parent)) {
        ledger.openingPaise += entry.paise;
      } else {
        dropsProfit = true;
      }
    }
    if (beforeRange(voucher.date) && voucher.inventory.length) {
      dropsProfit = true;
    }
  }

  let stockOutsideVouchers = 0;
  for (const movement of snapshot.stockMovements) {
    if (movement.type === 'opening' || beforeRange(movement.date)) {
      stockItem(movement.itemId).openingQuantity += Number(movement.quantity);
    } else if (
      (movement.type === 'adjustment' || movement.type === 'challan') &&
      inRange(movement.date)
    ) {
      stockOutsideVouchers++;
    }
  }

  // --- Things worth telling the person about -----------------------------

  const vouchers = all
    .filter((v) => inRange(v.date))
    .sort((a, b) => a.date.localeCompare(b.date));
  const warnings: string[] = [];

  const tallyBalance = new Map<string, number>();
  for (const voucher of all) {
    for (const e of voucher.entries) {
      tallyBalance.set(e.ledger, (tallyBalance.get(e.ledger) ?? 0) + e.paise);
    }
  }
  const appBalance = new Map<string, number>();
  for (const row of snapshot.partyLedger) {
    appBalance.set(
      row.partyId,
      (appBalance.get(row.partyId) ?? 0) + paise(row.debit) - paise(row.credit),
    );
  }
  const differing: string[] = [];
  for (const party of snapshot.parties) {
    const ledger = ledgers.byKey.get(`party:${party.id}`);
    if (!ledger) continue;
    const app = appBalance.get(party.id) ?? 0;
    const tally = tallyBalance.get(ledger.name) ?? 0;
    if (Math.abs(app - tally) > 1) {
      const opening = paise(party.openingBalance);
      differing.push(
        `${ledger.name} (app ${rupees(opening + app)}, Tally ${rupees(opening + tally)})`,
      );
    }
  }
  if (differing.length) {
    warnings.push(
      `${differing.length} party balance(s) will differ from the app: ${someNames(differing)}.`,
    );
  }
  if (partyExpenses) {
    warnings.push(
      `${partyExpenses} expense(s) name a party. Tally books them as expenses only, not against the party.`,
    );
  }
  if (unitMismatches.size) {
    warnings.push(
      `Billed in a unit other than the stock unit, so check quantities for: ${someNames([...unitMismatches])}.`,
    );
  }
  const soldWithoutHsn = new Set(
    vouchers
      .flatMap((v) => v.inventory.map((l) => l.item))
      .filter((name) =>
        [...itemNames.byKey.values()].some(
          (i) => i.name === name && !i.hsn && i.taxRate > 0,
        ),
      ),
  );
  if (soldWithoutHsn.size) {
    warnings.push(
      `${soldWithoutHsn.size} taxed item(s) have no HSN code: ${someNames([...soldWithoutHsn])}.`,
    );
  }
  if (stockOutsideVouchers) {
    warnings.push(
      `${stockOutsideVouchers} stock adjustment(s) or challan movement(s) are not in the file.`,
    );
  }
  if (snapshot.fixedAssetBills) {
    warnings.push(
      `${snapshot.fixedAssetBills} fixed asset entries are not in the file.`,
    );
  }
  if (beforeOpening.size) {
    warnings.push(
      `Entries dated before the opening balance date are in the file, so these balances may differ from the app: ${someNames([...beforeOpening])}.`,
    );
  }
  if (dropsProfit) {
    warnings.push(
      'Profit and loss from before the start date is not carried over, so Tally will show a difference in opening balances.',
    );
  }

  const stockItems = [...itemNames.byKey.values()].map((i) => ({
    ...i,
    openingQuantity: Math.max(0, Math.round(i.openingQuantity * 1000) / 1000),
  }));

  return {
    units: [...units.values()],
    stockGroups: [
      ...new Map(
        stockItems
          .filter((i) => i.group)
          .map((i) => [i.group!.toLowerCase(), i.group!]),
      ).values(),
    ],
    stockItems,
    ledgers: [...ledgers.byKey.values()],
    vouchers,
    warnings,
  };
}
