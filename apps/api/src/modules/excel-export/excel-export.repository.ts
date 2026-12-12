import { and, asc, eq } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { payments } from '../../db/schema/accounting/tables';
import {
  accountMovements,
  bankAccounts,
} from '../../db/schema/bank-accounts/tables';
import { parties } from '../../db/schema/crm/tables';
import { items } from '../../db/schema/inventory/tables';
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
} from '../../db/schema/purchases/tables';
import {
  salesDocumentLines,
  salesDocuments,
} from '../../db/schema/sales/tables';
import { todayIstDateKey } from '../bank-accounts/utils/ist-date';
import type { ExcelData } from './build-sheets';

const istDate = (value: Date) => todayIstDateKey(value);

export class ExcelExportRepository {
  constructor(private readonly db: Database) {}

  async getData(businessId: string): Promise<ExcelData> {
    const db = this.db;
    const [
      partyRows,
      itemRows,
      accountRows,
      expenseCategoryRows,
      incomeCategoryRows,
      loanRows,
      salesRows,
      salesLineRows,
      purchaseRows,
      purchaseLineRows,
      paymentRows,
      expenseRows,
      incomeRows,
      movementRows,
      loanTransactionRows,
    ] = await Promise.all([
      db
        .select({ id: parties.id, name: parties.name })
        .from(parties)
        .where(eq(parties.businessId, businessId)),
      db
        .select({ id: items.id, name: items.name })
        .from(items)
        .where(eq(items.businessId, businessId)),
      db
        .select({ id: bankAccounts.id, name: bankAccounts.displayName })
        .from(bankAccounts)
        .where(eq(bankAccounts.businessId, businessId)),
      db
        .select({ id: expenseCategories.id, name: expenseCategories.name })
        .from(expenseCategories)
        .where(eq(expenseCategories.businessId, businessId)),
      db
        .select({ id: incomeCategories.id, name: incomeCategories.name })
        .from(incomeCategories)
        .where(eq(incomeCategories.businessId, businessId)),
      db
        .select({ id: loanAccounts.id, name: loanAccounts.name })
        .from(loanAccounts)
        .where(eq(loanAccounts.businessId, businessId)),
      db
        .select()
        .from(salesDocuments)
        .where(
          and(
            eq(salesDocuments.businessId, businessId),
            eq(salesDocuments.isDeleted, false),
          ),
        ),
      db
        .select()
        .from(salesDocumentLines)
        .where(
          and(
            eq(salesDocumentLines.businessId, businessId),
            eq(salesDocumentLines.isDeleted, false),
          ),
        )
        .orderBy(asc(salesDocumentLines.sortOrder)),
      db
        .select()
        .from(purchaseDocuments)
        .where(
          and(
            eq(purchaseDocuments.businessId, businessId),
            eq(purchaseDocuments.isDeleted, false),
          ),
        ),
      db
        .select()
        .from(purchaseDocumentLines)
        .where(
          and(
            eq(purchaseDocumentLines.businessId, businessId),
            eq(purchaseDocumentLines.isDeleted, false),
          ),
        )
        .orderBy(asc(purchaseDocumentLines.sortOrder)),
      db
        .select()
        .from(payments)
        .where(
          and(
            eq(payments.businessId, businessId),
            eq(payments.isDeleted, false),
          ),
        ),
      db
        .select()
        .from(expenses)
        .where(
          and(
            eq(expenses.businessId, businessId),
            eq(expenses.isDeleted, false),
          ),
        ),
      db
        .select()
        .from(otherIncomes)
        .where(
          and(
            eq(otherIncomes.businessId, businessId),
            eq(otherIncomes.isDeleted, false),
          ),
        ),
      db
        .select()
        .from(accountMovements)
        .where(
          and(
            eq(accountMovements.businessId, businessId),
            eq(accountMovements.isDeleted, false),
          ),
        )
        .orderBy(asc(accountMovements.occurredAt)),
      db
        .select()
        .from(loanTransactions)
        .where(
          and(
            eq(loanTransactions.businessId, businessId),
            eq(loanTransactions.isDeleted, false),
          ),
        ),
    ]);

    const names = (rows: { id: string; name: string }[]) =>
      new Map(rows.map((r) => [r.id, r.name]));
    const party = names(partyRows);
    const item = names(itemRows);
    const account = names(accountRows);
    const expenseCategory = names(expenseCategoryRows);
    const incomeCategory = names(incomeCategoryRows);
    const loan = names(loanRows);
    const partyName = (id: string | null) =>
      id ? (party.get(id) ?? null) : null;

    const documentOf = (
      d: (typeof salesRows)[number] | (typeof purchaseRows)[number],
    ) => ({
      id: d.id,
      type: d.documentType,
      number: d.documentNumber,
      date: istDate(d.documentDate),
      party: partyName(d.partyId),
      status: d.status,
      taxable: String(Number(d.totalAmount) - Number(d.taxAmount)),
      tax: d.taxAmount,
      total: d.totalAmount,
      notes: d.notes,
    });

    const lineOf = (
      l: (typeof salesLineRows)[number] | (typeof purchaseLineRows)[number],
      documentId: string,
    ) => ({
      documentId,
      item: item.get(l.itemId) ?? '',
      quantity: l.quantity,
      unit: l.unit,
      rate: l.unitPrice,
      discount: l.discountAmount,
      taxRate: l.taxRate,
      total: l.lineTotal,
    });

    return {
      salesDocuments: salesRows.map(documentOf),
      salesLines: salesLineRows.map((l) => lineOf(l, l.salesDocumentId)),
      purchaseDocuments: purchaseRows.map(documentOf),
      purchaseLines: purchaseLineRows.map((l) =>
        lineOf(l, l.purchaseDocumentId),
      ),
      payments: paymentRows.map((p) => ({
        direction: p.direction,
        date: istDate(p.paymentDate),
        reference: p.referenceNumber,
        party: partyName(p.partyId) ?? '',
        mode: p.paymentMode,
        account: p.bankAccountId
          ? (account.get(p.bankAccountId) ?? null)
          : null,
        amount: p.amount,
        discount: p.discountAmount,
        tds: p.tdsAmount ?? '0',
        notes: p.notes,
      })),
      expenses: expenseRows.map((e) => ({
        date: e.expenseDate,
        category: expenseCategory.get(e.categoryId) ?? '',
        party: partyName(e.partyId),
        amount: e.amount,
        tax: e.taxAmount,
        mode: e.paymentMode,
        reference: e.referenceNumber,
        notes: e.description ?? e.notes,
      })),
      otherIncomes: incomeRows.map((i) => ({
        date: i.incomeDate,
        category: incomeCategory.get(i.categoryId) ?? '',
        amount: i.amount,
        mode: i.paymentMode,
        reference: i.referenceNumber,
        notes: i.description ?? i.notes,
      })),
      movements: movementRows.map((m) => ({
        date: istDate(m.occurredAt),
        account: account.get(m.bankAccountId) ?? '',
        direction: m.direction,
        amount: m.amount,
        kind: m.movementType,
        description: m.description,
        reference: m.referenceNumber,
      })),
      loanTransactions: loanTransactionRows.map((t) => ({
        date: t.transactionDate,
        loan: loan.get(t.loanAccountId) ?? '',
        type: t.transactionType,
        principal: t.principalAmount,
        interest: t.interestAmount,
        charges: t.chargesAmount,
        notes: t.description,
      })),
    };
  }
}
