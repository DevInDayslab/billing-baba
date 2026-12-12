import { and, asc, eq, inArray, sql } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { ledgerEntries, payments } from '../../db/schema/accounting/tables';
import {
  accountAdjustments,
  accountTransfers,
  bankAccounts,
} from '../../db/schema/bank-accounts/tables';
import { businesses } from '../../db/schema/business/tables';
import { parties } from '../../db/schema/crm/tables';
import {
  categories,
  inventoryMovements,
  items,
  unitDefinitions,
} from '../../db/schema/inventory/tables';
import { loanAccounts, loanTransactions } from '../../db/schema/loans/tables';
import {
  incomeCategories,
  otherIncomes,
} from '../../db/schema/other-income/tables';
import {
  expenseCategories,
  expenses,
  purchaseDocumentLines,
  purchaseDocuments,
  purchaseFaBatches,
} from '../../db/schema/purchases/tables';
import {
  saleFaBatches,
  salesDocumentLines,
  salesDocuments,
} from '../../db/schema/sales/tables';
import { taxDeposits } from '../../db/schema/withholding/tables';
import {
  REVENUE_SALES_TYPES,
  SALES_RETURN_TYPE,
} from '../../shared/reporting/constants';
import { validLedgerEntrySql } from '../../shared/reporting/party-ledger';
import { todayIstDateKey } from '../bank-accounts/utils/ist-date';
import type { TallySnapshot } from './tally.types';

/** The calendar date in India, where the books are kept. */
const istDate = (value: Date) => todayIstDateKey(value);

function groupBy<T>(rows: T[], key: (row: T) => string): Map<string, T[]> {
  const groups = new Map<string, T[]>();
  for (const row of rows) {
    const group = groups.get(key(row));
    if (group) group.push(row);
    else groups.set(key(row), [row]);
  }
  return groups;
}

export class TallyExportRepository {
  constructor(private readonly db: Database) {}

  async getBusinessName(businessId: string): Promise<string> {
    const [row] = await this.db
      .select({ name: businesses.name })
      .from(businesses)
      .where(eq(businesses.id, businessId))
      .limit(1);
    return row?.name ?? 'Business';
  }

  async getSnapshot(businessId: string): Promise<TallySnapshot> {
    const db = this.db;
    /** Rows of `table` belonging to this business that are not deleted. */
    const live = (table: { businessId: any; isDeleted: any }) =>
      and(eq(table.businessId, businessId), eq(table.isDeleted, false));

    const [
      partyRows,
      accountRows,
      unitRows,
      itemRows,
      categoryRows,
      sales,
      salesLines,
      purchases,
      purchaseLines,
      paymentRows,
      expenseRows,
      expenseCategoryRows,
      incomeRows,
      incomeCategoryRows,
      transferRows,
      adjustmentRows,
      depositRows,
      loanRows,
      loanTransactionRows,
      stockRows,
      ledgerRows,
      purchaseAssets,
      saleAssets,
    ] = await Promise.all([
      db.select().from(parties).where(eq(parties.businessId, businessId)),
      db
        .select()
        .from(bankAccounts)
        .where(eq(bankAccounts.businessId, businessId)),
      db.select().from(unitDefinitions).where(live(unitDefinitions)),
      db.select().from(items).where(eq(items.businessId, businessId)),
      db.select().from(categories).where(eq(categories.businessId, businessId)),
      db
        .select()
        .from(salesDocuments)
        .where(
          and(
            live(salesDocuments),
            eq(salesDocuments.status, 'finalized'),
            inArray(salesDocuments.documentType, [
              ...REVENUE_SALES_TYPES,
              SALES_RETURN_TYPE,
            ]),
          ),
        ),
      db
        .select()
        .from(salesDocumentLines)
        .where(live(salesDocumentLines))
        .orderBy(asc(salesDocumentLines.sortOrder)),
      db
        .select()
        .from(purchaseDocuments)
        .where(
          and(
            live(purchaseDocuments),
            eq(purchaseDocuments.status, 'finalized'),
            inArray(purchaseDocuments.documentType, [
              'purchase_bill',
              'purchase_return',
            ]),
          ),
        ),
      db
        .select()
        .from(purchaseDocumentLines)
        .where(live(purchaseDocumentLines))
        .orderBy(asc(purchaseDocumentLines.sortOrder)),
      db.select().from(payments).where(live(payments)),
      db.select().from(expenses).where(live(expenses)),
      db
        .select()
        .from(expenseCategories)
        .where(eq(expenseCategories.businessId, businessId)),
      db.select().from(otherIncomes).where(live(otherIncomes)),
      db
        .select()
        .from(incomeCategories)
        .where(eq(incomeCategories.businessId, businessId)),
      db.select().from(accountTransfers).where(live(accountTransfers)),
      db.select().from(accountAdjustments).where(live(accountAdjustments)),
      db.select().from(taxDeposits).where(live(taxDeposits)),
      db.select().from(loanAccounts).where(live(loanAccounts)),
      db.select().from(loanTransactions).where(live(loanTransactions)),
      db
        .select()
        .from(inventoryMovements)
        .where(eq(inventoryMovements.businessId, businessId)),
      db
        .select({
          partyId: ledgerEntries.partyId,
          debit: sql<string>`COALESCE(SUM(${ledgerEntries.debit}::numeric), 0)`,
          credit: sql<string>`COALESCE(SUM(${ledgerEntries.credit}::numeric), 0)`,
        })
        .from(ledgerEntries)
        .where(
          and(eq(ledgerEntries.businessId, businessId), validLedgerEntrySql),
        )
        .groupBy(ledgerEntries.partyId),
      db
        .select({ id: purchaseFaBatches.id })
        .from(purchaseFaBatches)
        .where(live(purchaseFaBatches)),
      db
        .select({ id: saleFaBatches.id })
        .from(saleFaBatches)
        .where(live(saleFaBatches)),
    ]);

    const categoryNames = new Map(categoryRows.map((c) => [c.id, c.name]));
    const expenseCategoryById = new Map(
      expenseCategoryRows.map((c) => [c.id, c]),
    );
    const incomeCategoryById = new Map(
      incomeCategoryRows.map((c) => [c.id, c]),
    );
    const salesLinesByDocument = groupBy(salesLines, (l) => l.salesDocumentId);
    const purchaseLinesByDocument = groupBy(
      purchaseLines,
      (l) => l.purchaseDocumentId,
    );

    const lineOf = (
      line: (typeof salesLines)[number] | (typeof purchaseLines)[number],
    ) => ({
      itemId: line.itemId,
      quantity: line.quantity,
      unit: line.unit,
      lineTotal: line.lineTotal,
      cgst: line.cgstAmount,
      sgst: line.sgstAmount,
      igst: line.igstAmount,
      cess: line.cessAmount,
    });

    return {
      parties: partyRows.map((p) => ({
        id: p.id,
        name: p.name,
        type: p.partyType,
        openingBalance: p.openingBalance,
        gstin: p.gstin,
        stateCode: p.stateCode,
        mobile: p.mobile,
        email: p.email,
        deleted: p.isDeleted,
      })),
      accounts: accountRows.map((a) => ({
        id: a.id,
        type: a.type,
        name: a.displayName,
        openingBalance: a.openingBalance,
        openingAsOf: a.openingBalanceAsOf,
        deleted: a.isDeleted,
      })),
      units: unitRows.map((u) => ({
        name: u.name,
        shortName: u.shortName,
        decimals: u.decimalPlaces,
      })),
      items: itemRows.map((i) => ({
        id: i.id,
        name: i.name,
        categoryName: i.categoryId
          ? (categoryNames.get(i.categoryId) ?? null)
          : null,
        unit: i.baseUnit,
        hsn: i.hsnCode,
        taxRate: i.defaultTaxRate,
        purchasePrice: i.purchasePrice,
        deleted: i.isDeleted,
      })),
      documents: [
        ...sales.map((d) => ({
          id: d.id,
          kind:
            d.documentType === SALES_RETURN_TYPE
              ? ('sales_return' as const)
              : ('sale' as const),
          number: d.documentNumber,
          reference: d.originalDocumentNumber,
          partyId: d.partyId,
          date: istDate(d.documentDate),
          total: d.totalAmount,
          tcs: d.tcsAmount ?? '0',
          notes: d.notes,
          lines: (salesLinesByDocument.get(d.id) ?? []).map(lineOf),
        })),
        ...purchases.map((d) => ({
          id: d.id,
          kind:
            d.documentType === 'purchase_return'
              ? ('purchase_return' as const)
              : ('purchase' as const),
          number: d.documentNumber,
          reference: d.supplierInvoiceNumber ?? d.originalDocumentNumber,
          partyId: d.partyId,
          date: istDate(d.documentDate),
          total: d.totalAmount,
          tcs: d.tcsAmount ?? '0',
          notes: d.notes,
          lines: (purchaseLinesByDocument.get(d.id) ?? []).map(lineOf),
        })),
      ],
      payments: paymentRows.map((p) => ({
        id: p.id,
        partyId: p.partyId,
        direction: p.direction,
        amount: p.amount,
        discount: p.discountAmount,
        tds: p.tdsAmount ?? '0',
        mode: p.paymentMode,
        accountId: p.bankAccountId,
        date: istDate(p.paymentDate),
        reference: p.referenceNumber,
        notes: p.notes,
      })),
      expenses: expenseRows.map((e) => {
        const category = expenseCategoryById.get(e.categoryId);
        return {
          id: e.id,
          categoryName: category?.name ?? 'Expenses',
          direct: category?.categoryType === 'direct',
          partyId: e.partyId,
          amount: e.amount,
          mode: e.paymentMode,
          accountId: e.bankAccountId,
          date: e.expenseDate,
          sourceType: e.sourceReferenceType,
          reference: e.referenceNumber,
          notes: e.description ?? e.notes,
        };
      }),
      otherIncomes: incomeRows.map((i) => {
        const category = incomeCategoryById.get(i.categoryId);
        return {
          id: i.id,
          categoryName: category?.name ?? 'Other Income',
          direct: category?.categoryType === 'direct',
          amount: i.amount,
          mode: i.paymentMode,
          accountId: i.bankAccountId,
          date: i.incomeDate,
          notes: i.description ?? i.notes,
        };
      }),
      transfers: transferRows.map((t) => ({
        id: t.id,
        fromId: t.fromAccountId,
        toId: t.toAccountId,
        amount: t.amount,
        date: t.transferDate,
        notes: t.notes,
      })),
      adjustments: adjustmentRows.map((a) => ({
        id: a.id,
        accountId: a.bankAccountId,
        kind: a.kind,
        amount: a.amount,
        date: a.adjustmentDate,
        notes: a.notes,
      })),
      taxDeposits: depositRows.map((d) => ({
        id: d.id,
        kind: d.kind,
        amount: d.amount,
        accountId: d.bankAccountId,
        date: d.depositDate,
        reference: d.challanSerial,
      })),
      loans: loanRows.map((l) => ({
        id: l.id,
        name: l.name,
        openingOutstanding: l.openingOutstanding,
        openingAsOf: l.openingBalanceAsOf,
      })),
      loanTransactions: loanTransactionRows.map((t) => ({
        id: t.id,
        loanId: t.loanAccountId,
        type: t.transactionType,
        principal: t.principalAmount,
        interest: t.interestAmount,
        charges: t.chargesAmount,
        accountId: t.bankAccountId,
        date: t.transactionDate,
        notes: t.description,
      })),
      stockMovements: stockRows.map((m) => ({
        itemId: m.itemId,
        type: m.movementType,
        quantity: m.quantityDelta,
        date: istDate(m.createdAt),
      })),
      partyLedger: ledgerRows.flatMap((r) =>
        r.partyId
          ? [{ partyId: r.partyId, debit: r.debit, credit: r.credit }]
          : [],
      ),
      fixedAssetBills: purchaseAssets.length + saleAssets.length,
    };
  }
}
