import { and, count, desc, eq, gte, isNotNull, type SQL } from 'drizzle-orm';
import type { Database } from '../../db/client';
import { payments } from '../../db/schema/accounting/tables';
import { users } from '../../db/schema';
import { parties } from '../../db/schema/crm/tables';
import { loanTransactions } from '../../db/schema/loans/tables';
import { otherIncomes } from '../../db/schema/other-income/tables';
import { expenses, purchaseDocuments } from '../../db/schema/purchases/tables';
import { salesDocuments } from '../../db/schema/sales/tables';
import {
  daysRemaining,
  RECYCLE_BIN_ENTITY_TYPES,
  recycleBinRetentionCutoff,
  type RecycleBinEntityType,
} from './recycle-bin.constants';
import type { RecycleBinItemRecord } from './recycle-bin.types';

export class RecycleBinRepository {
  constructor(private readonly db: Database) {}

  async hasBusinessMembership(
    businessId: string,
    accountId: string,
  ): Promise<boolean> {
    const [membership] = await this.db
      .select({ id: users.id })
      .from(users)
      .where(
        and(
          eq(users.businessId, businessId),
          eq(users.accountId, accountId),
          eq(users.isActive, true),
          eq(users.isDeleted, false),
        ),
      )
      .limit(1);

    return Boolean(membership);
  }

  async list(
    businessId: string,
    params: {
      page: number;
      limit: number;
      entityType?: RecycleBinEntityType;
    },
  ): Promise<{ rows: RecycleBinItemRecord[]; total: number }> {
    const cutoff = recycleBinRetentionCutoff();
    const offset = (params.page - 1) * params.limit;
    // Each type only needs to supply the rows that can land on this page.
    const take = offset + params.limit;

    const types: readonly RecycleBinEntityType[] = params.entityType
      ? [params.entityType]
      : RECYCLE_BIN_ENTITY_TYPES;

    const perType = await Promise.all(
      types.map(async (entityType) => ({
        rows: await this.listForType(businessId, entityType, cutoff, take),
        total: await this.countForType(businessId, entityType, cutoff),
      })),
    );

    const collected = perType
      .flatMap((entry) => entry.rows)
      .sort(
        (a, b) =>
          new Date(b.deleted_at).getTime() - new Date(a.deleted_at).getTime(),
      );

    return {
      rows: collected.slice(offset, offset + params.limit),
      total: perType.reduce((sum, entry) => sum + entry.total, 0),
    };
  }

  private async countForType(
    businessId: string,
    entityType: RecycleBinEntityType,
    cutoff: Date,
  ): Promise<number> {
    const tables = {
      sales_document: salesDocuments,
      purchase_document: purchaseDocuments,
      payment: payments,
      expense: expenses,
      other_income: otherIncomes,
      loan_transaction: loanTransactions,
    } as const;
    const table = tables[entityType];
    const conditions: SQL[] = [
      eq(table.businessId, businessId),
      eq(table.isDeleted, true),
      isNotNull(table.deletedAt),
      gte(table.deletedAt, cutoff),
    ];
    const [row] = await this.db
      .select({ value: count() })
      .from(table)
      .where(and(...conditions));
    return Number(row?.value ?? 0);
  }

  private async listForType(
    businessId: string,
    entityType: RecycleBinEntityType,
    cutoff: Date,
    take: number,
  ): Promise<RecycleBinItemRecord[]> {
    switch (entityType) {
      case 'sales_document':
        return this.listSalesDocuments(businessId, cutoff, take);
      case 'purchase_document':
        return this.listPurchaseDocuments(businessId, cutoff, take);
      case 'payment':
        return this.listPayments(businessId, cutoff, take);
      case 'expense':
        return this.listExpenses(businessId, cutoff, take);
      case 'other_income':
        return this.listOtherIncomes(businessId, cutoff, take);
      case 'loan_transaction':
        return this.listLoanTransactions(businessId, cutoff, take);
      default:
        return [];
    }
  }

  private async listSalesDocuments(
    businessId: string,
    cutoff: Date,
    take: number,
  ): Promise<RecycleBinItemRecord[]> {
    const rows = await this.db
      .select({
        id: salesDocuments.id,
        documentType: salesDocuments.documentType,
        documentNumber: salesDocuments.documentNumber,
        totalAmount: salesDocuments.totalAmount,
        documentDate: salesDocuments.documentDate,
        deletedAt: salesDocuments.deletedAt,
        partyName: parties.name,
      })
      .from(salesDocuments)
      .leftJoin(parties, eq(salesDocuments.partyId, parties.id))
      .where(
        and(
          eq(salesDocuments.businessId, businessId),
          eq(salesDocuments.isDeleted, true),
          isNotNull(salesDocuments.deletedAt),
          gte(salesDocuments.deletedAt, cutoff),
        ),
      )
      .orderBy(desc(salesDocuments.deletedAt))
      .limit(take);

    return rows
      .filter((row) => row.deletedAt)
      .map((row) => ({
        entity_type: 'sales_document' as const,
        subtype: row.documentType,
        entity_id: row.id,
        label: row.documentNumber ?? row.documentType,
        party_name: row.partyName,
        amount: row.totalAmount,
        transaction_date: row.documentDate.toISOString().slice(0, 10),
        deleted_at: row.deletedAt!.toISOString(),
        days_remaining: daysRemaining(row.deletedAt!),
      }));
  }

  private async listPurchaseDocuments(
    businessId: string,
    cutoff: Date,
    take: number,
  ): Promise<RecycleBinItemRecord[]> {
    const rows = await this.db
      .select({
        id: purchaseDocuments.id,
        documentType: purchaseDocuments.documentType,
        documentNumber: purchaseDocuments.documentNumber,
        totalAmount: purchaseDocuments.totalAmount,
        documentDate: purchaseDocuments.documentDate,
        deletedAt: purchaseDocuments.deletedAt,
        partyName: parties.name,
      })
      .from(purchaseDocuments)
      .leftJoin(parties, eq(purchaseDocuments.partyId, parties.id))
      .where(
        and(
          eq(purchaseDocuments.businessId, businessId),
          eq(purchaseDocuments.isDeleted, true),
          isNotNull(purchaseDocuments.deletedAt),
          gte(purchaseDocuments.deletedAt, cutoff),
        ),
      )
      .orderBy(desc(purchaseDocuments.deletedAt))
      .limit(take);

    return rows
      .filter((row) => row.deletedAt)
      .map((row) => ({
        entity_type: 'purchase_document' as const,
        subtype: row.documentType,
        entity_id: row.id,
        label: row.documentNumber ?? row.documentType,
        party_name: row.partyName,
        amount: row.totalAmount,
        transaction_date: row.documentDate.toISOString().slice(0, 10),
        deleted_at: row.deletedAt!.toISOString(),
        days_remaining: daysRemaining(row.deletedAt!),
      }));
  }

  private async listPayments(
    businessId: string,
    cutoff: Date,
    take: number,
  ): Promise<RecycleBinItemRecord[]> {
    const rows = await this.db
      .select({
        id: payments.id,
        amount: payments.amount,
        paymentDate: payments.paymentDate,
        deletedAt: payments.deletedAt,
        referenceNumber: payments.referenceNumber,
        direction: payments.direction,
        partyName: parties.name,
      })
      .from(payments)
      .leftJoin(parties, eq(payments.partyId, parties.id))
      .where(
        and(
          eq(payments.businessId, businessId),
          eq(payments.isDeleted, true),
          isNotNull(payments.deletedAt),
          gte(payments.deletedAt, cutoff),
        ),
      )
      .orderBy(desc(payments.deletedAt))
      .limit(take);

    return rows
      .filter((row) => row.deletedAt)
      .map((row) => ({
        entity_type: 'payment' as const,
        subtype: row.direction,
        entity_id: row.id,
        label:
          row.referenceNumber ??
          (row.direction === 'received' ? 'Payment In' : 'Payment Out'),
        party_name: row.partyName,
        amount: row.amount,
        transaction_date: row.paymentDate.toISOString().slice(0, 10),
        deleted_at: row.deletedAt!.toISOString(),
        days_remaining: daysRemaining(row.deletedAt!),
      }));
  }

  private async listExpenses(
    businessId: string,
    cutoff: Date,
    take: number,
  ): Promise<RecycleBinItemRecord[]> {
    const rows = await this.db
      .select({
        id: expenses.id,
        amount: expenses.amount,
        expenseDate: expenses.expenseDate,
        deletedAt: expenses.deletedAt,
        description: expenses.description,
        partyName: parties.name,
      })
      .from(expenses)
      .leftJoin(parties, eq(expenses.partyId, parties.id))
      .where(
        and(
          eq(expenses.businessId, businessId),
          eq(expenses.isDeleted, true),
          isNotNull(expenses.deletedAt),
          gte(expenses.deletedAt, cutoff),
        ),
      )
      .orderBy(desc(expenses.deletedAt))
      .limit(take);

    return rows
      .filter((row) => row.deletedAt)
      .map((row) => ({
        entity_type: 'expense' as const,
        subtype: null,
        entity_id: row.id,
        label: row.description ?? 'Expense',
        party_name: row.partyName,
        amount: row.amount,
        transaction_date: row.expenseDate,
        deleted_at: row.deletedAt!.toISOString(),
        days_remaining: daysRemaining(row.deletedAt!),
      }));
  }

  private async listOtherIncomes(
    businessId: string,
    cutoff: Date,
    take: number,
  ): Promise<RecycleBinItemRecord[]> {
    const rows = await this.db
      .select({
        id: otherIncomes.id,
        amount: otherIncomes.amount,
        incomeDate: otherIncomes.incomeDate,
        deletedAt: otherIncomes.deletedAt,
        description: otherIncomes.description,
      })
      .from(otherIncomes)
      .where(
        and(
          eq(otherIncomes.businessId, businessId),
          eq(otherIncomes.isDeleted, true),
          isNotNull(otherIncomes.deletedAt),
          gte(otherIncomes.deletedAt, cutoff),
        ),
      )
      .orderBy(desc(otherIncomes.deletedAt))
      .limit(take);

    return rows
      .filter((row) => row.deletedAt)
      .map((row) => ({
        entity_type: 'other_income' as const,
        subtype: null,
        entity_id: row.id,
        label: row.description ?? 'Other Income',
        party_name: null,
        amount: row.amount,
        transaction_date: row.incomeDate,
        deleted_at: row.deletedAt!.toISOString(),
        days_remaining: daysRemaining(row.deletedAt!),
      }));
  }

  private async listLoanTransactions(
    businessId: string,
    cutoff: Date,
    take: number,
  ): Promise<RecycleBinItemRecord[]> {
    const rows = await this.db
      .select({
        id: loanTransactions.id,
        principalAmount: loanTransactions.principalAmount,
        transactionDate: loanTransactions.transactionDate,
        deletedAt: loanTransactions.deletedAt,
        transactionType: loanTransactions.transactionType,
        description: loanTransactions.description,
      })
      .from(loanTransactions)
      .where(
        and(
          eq(loanTransactions.businessId, businessId),
          eq(loanTransactions.isDeleted, true),
          isNotNull(loanTransactions.deletedAt),
          gte(loanTransactions.deletedAt, cutoff),
        ),
      )
      .orderBy(desc(loanTransactions.deletedAt))
      .limit(take);

    return rows
      .filter((row) => row.deletedAt)
      .map((row) => ({
        entity_type: 'loan_transaction' as const,
        subtype: row.transactionType,
        entity_id: row.id,
        label: row.description ?? row.transactionType,
        party_name: null,
        amount: row.principalAmount,
        transaction_date: String(row.transactionDate).slice(0, 10),
        deleted_at: row.deletedAt!.toISOString(),
        days_remaining: daysRemaining(row.deletedAt!),
      }));
  }
}
