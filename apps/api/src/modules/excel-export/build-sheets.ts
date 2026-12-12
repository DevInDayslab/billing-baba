/** Turns a business's transactions into Excel sheets for a period. */

export const EXCEL_SHEET_TYPES = [
  'sales',
  'sale_returns',
  'estimates',
  'sale_orders',
  'delivery_challans',
  'payments_in',
  'purchases',
  'purchase_returns',
  'purchase_orders',
  'payments_out',
  'expenses',
  'other_income',
  'bank_cash',
  'loans',
] as const;

export type ExcelSheetType = (typeof EXCEL_SHEET_TYPES)[number];

type Document = {
  id: string;
  type: string;
  number: string | null;
  date: string;
  party: string | null;
  status: string;
  taxable: string;
  tax: string;
  total: string;
  notes: string | null;
};

type Line = {
  documentId: string;
  item: string;
  quantity: string;
  unit: string;
  rate: string;
  discount: string;
  taxRate: string;
  total: string;
};

export type ExcelData = {
  salesDocuments: Document[];
  salesLines: Line[];
  purchaseDocuments: Document[];
  purchaseLines: Line[];
  payments: {
    direction: 'received' | 'paid';
    date: string;
    reference: string | null;
    party: string;
    mode: string;
    account: string | null;
    amount: string;
    discount: string;
    tds: string;
    notes: string | null;
  }[];
  expenses: {
    date: string;
    category: string;
    party: string | null;
    amount: string;
    tax: string;
    mode: string | null;
    reference: string | null;
    notes: string | null;
  }[];
  otherIncomes: {
    date: string;
    category: string;
    amount: string;
    mode: string | null;
    reference: string | null;
    notes: string | null;
  }[];
  movements: {
    date: string;
    account: string;
    direction: 'deposit' | 'withdrawal';
    amount: string;
    kind: string;
    description: string;
    reference: string | null;
  }[];
  loanTransactions: {
    date: string;
    loan: string;
    type: string;
    principal: string;
    interest: string;
    charges: string;
    notes: string | null;
  }[];
};

export type ExcelRange = { from: string | null; to: string | null };

export type ExcelColumn = {
  header: string;
  type: 'text' | 'number' | 'currency' | 'date';
};

export type ExcelSheet = {
  name: string;
  columns: ExcelColumn[];
  rows: (string | number | null)[][];
};

const text = (header: string): ExcelColumn => ({ header, type: 'text' });
const num = (header: string): ExcelColumn => ({ header, type: 'number' });
const money = (header: string): ExcelColumn => ({ header, type: 'currency' });
const date = (header: string): ExcelColumn => ({ header, type: 'date' });

/** Postgres' `money` columns read as `$1,234.00`. */
const n = (value: string | null | undefined) =>
  Number((value ?? '0').replace(/[^0-9.-]/g, '')) || 0;

type Source = 'sales' | 'purchases';

const DOCUMENT_SHEETS: Partial<
  Record<
    ExcelSheetType,
    { source: Source; types: string[]; name: string; items?: string }
  >
> = {
  sales: {
    source: 'sales',
    types: ['tax_invoice', 'bill_of_supply', 'normal_invoice', 'pos'],
    name: 'Sales',
    items: 'Sale Items',
  },
  sale_returns: {
    source: 'sales',
    types: ['sales_return'],
    name: 'Sale Returns',
    items: 'Sale Return Items',
  },
  estimates: { source: 'sales', types: ['estimate'], name: 'Estimates' },
  sale_orders: { source: 'sales', types: ['sale_order'], name: 'Sale Orders' },
  delivery_challans: {
    source: 'sales',
    types: ['delivery_challan'],
    name: 'Delivery Challans',
  },
  purchases: {
    source: 'purchases',
    types: ['purchase_bill'],
    name: 'Purchases',
    items: 'Purchase Items',
  },
  purchase_returns: {
    source: 'purchases',
    types: ['purchase_return'],
    name: 'Purchase Returns',
    items: 'Purchase Return Items',
  },
  purchase_orders: {
    source: 'purchases',
    types: ['purchase_order'],
    name: 'Purchase Orders',
  },
};

export function buildSheets(
  data: ExcelData,
  types: readonly ExcelSheetType[],
  range: ExcelRange,
): ExcelSheet[] {
  const inPeriod = <T extends { date: string }>(rows: T[]) =>
    rows
      .filter(
        (r) =>
          (!range.from || r.date >= range.from) &&
          (!range.to || r.date <= range.to),
      )
      .sort((a, b) => a.date.localeCompare(b.date));

  const documentSheets = (
    spec: NonNullable<(typeof DOCUMENT_SHEETS)[ExcelSheetType]>,
  ): ExcelSheet[] => {
    const sales = spec.source === 'sales';
    const documents = inPeriod(
      (sales ? data.salesDocuments : data.purchaseDocuments).filter((d) =>
        spec.types.includes(d.type),
      ),
    );
    const sheets: ExcelSheet[] = [
      {
        name: spec.name,
        columns: [
          date('Date'),
          text('Number'),
          text('Party'),
          text('Status'),
          money('Taxable'),
          money('Tax'),
          money('Total'),
          text('Notes'),
        ],
        rows: documents.map((d) => [
          d.date,
          d.number ?? '',
          d.party ?? '',
          d.status,
          n(d.taxable),
          n(d.tax),
          n(d.total),
          d.notes ?? '',
        ]),
      },
    ];
    if (!spec.items) return sheets;

    const lines = new Map<string, Line[]>();
    for (const line of sales ? data.salesLines : data.purchaseLines) {
      const group = lines.get(line.documentId);
      if (group) group.push(line);
      else lines.set(line.documentId, [line]);
    }
    sheets.push({
      name: spec.items,
      columns: [
        date('Date'),
        text('Number'),
        text('Party'),
        text('Item'),
        num('Quantity'),
        text('Unit'),
        money('Rate'),
        money('Discount'),
        num('Tax %'),
        money('Amount'),
      ],
      rows: documents.flatMap((d) =>
        (lines.get(d.id) ?? []).map((l) => [
          d.date,
          d.number ?? '',
          d.party ?? '',
          l.item,
          n(l.quantity),
          l.unit,
          n(l.rate),
          n(l.discount),
          n(l.taxRate),
          n(l.total),
        ]),
      ),
    });
    return sheets;
  };

  const paymentSheet = (direction: 'received' | 'paid'): ExcelSheet => ({
    name: direction === 'received' ? 'Payments In' : 'Payments Out',
    columns: [
      date('Date'),
      text('Reference'),
      text('Party'),
      text('Mode'),
      text('Account'),
      money('Amount'),
      money('Discount'),
      money('TDS'),
      text('Notes'),
    ],
    rows: inPeriod(data.payments.filter((p) => p.direction === direction)).map(
      (p) => [
        p.date,
        p.reference ?? '',
        p.party,
        p.mode,
        p.account ?? '',
        n(p.amount),
        n(p.discount),
        n(p.tds),
        p.notes ?? '',
      ],
    ),
  });

  return types.flatMap((type): ExcelSheet[] => {
    const spec = DOCUMENT_SHEETS[type];
    if (spec) return documentSheets(spec);

    switch (type) {
      case 'payments_in':
        return [paymentSheet('received')];
      case 'payments_out':
        return [paymentSheet('paid')];
      case 'expenses':
        return [
          {
            name: 'Expenses',
            columns: [
              date('Date'),
              text('Category'),
              text('Party'),
              money('Amount'),
              money('Tax'),
              text('Mode'),
              text('Reference'),
              text('Notes'),
            ],
            rows: inPeriod(data.expenses).map((e) => [
              e.date,
              e.category,
              e.party ?? '',
              n(e.amount),
              n(e.tax),
              e.mode ?? '',
              e.reference ?? '',
              e.notes ?? '',
            ]),
          },
        ];
      case 'other_income':
        return [
          {
            name: 'Other Income',
            columns: [
              date('Date'),
              text('Category'),
              money('Amount'),
              text('Mode'),
              text('Reference'),
              text('Notes'),
            ],
            rows: inPeriod(data.otherIncomes).map((i) => [
              i.date,
              i.category,
              n(i.amount),
              i.mode ?? '',
              i.reference ?? '',
              i.notes ?? '',
            ]),
          },
        ];
      case 'bank_cash':
        return [
          {
            name: 'Bank and Cash',
            columns: [
              date('Date'),
              text('Account'),
              text('Type'),
              money('Money In'),
              money('Money Out'),
              text('Description'),
              text('Reference'),
            ],
            rows: inPeriod(data.movements).map((m) => [
              m.date,
              m.account,
              m.kind.replaceAll('_', ' '),
              m.direction === 'deposit' ? n(m.amount) : null,
              m.direction === 'withdrawal' ? n(m.amount) : null,
              m.description,
              m.reference ?? '',
            ]),
          },
        ];
      case 'loans':
        return [
          {
            name: 'Loans',
            columns: [
              date('Date'),
              text('Loan'),
              text('Type'),
              money('Principal'),
              money('Interest'),
              money('Charges'),
              text('Notes'),
            ],
            rows: inPeriod(data.loanTransactions).map((t) => [
              t.date,
              t.loan,
              t.type,
              n(t.principal),
              n(t.interest),
              n(t.charges),
              t.notes ?? '',
            ]),
          },
        ];
      default:
        return [];
    }
  });
}
