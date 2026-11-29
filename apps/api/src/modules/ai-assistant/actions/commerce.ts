import { and, desc, eq, gte, sql } from 'drizzle-orm';
import type { Database } from '../../../db/client';
import { businesses } from '../../../db/schema/business/tables';
import { salesDocuments } from '../../../db/schema/sales/tables';
import { AppError } from '../../../shared/errors/app-error';
import { PaymentService } from '../../accounting/payment.service';
import { AuthRepository } from '../../auth/auth.repository';
import { ItemService } from '../../inventory/item.service';
import { PartyService } from '../../parties/party.service';
import { ReportsService } from '../../reports/reports.service';
import { SalesDocumentService } from '../../sales/sales-document.service';
import type { ToolContext } from '../tool-registry';
import type {
  CommercePorts,
  ConvertPayload,
  DocumentPayload,
  ItemHit,
  PartyHit,
  PartyPayload,
  PaymentPayload,
} from './types';

/** Real adapters: every write goes through the same services the app uses. */
export function createCommercePorts(db: Database): CommercePorts {
  const parties = new PartyService();
  const items = new ItemService();
  const sales = new SalesDocumentService();
  const payments = new PaymentService();
  const reports = new ReportsService();
  const auth = new AuthRepository(db);

  // The owner's user row in this business (stored as created_by on documents).
  const userIdCache = new Map<string, string | undefined>();
  async function userId(ctx: ToolContext): Promise<string | undefined> {
    const key = `${ctx.accountId}:${ctx.businessId}`;
    if (!userIdCache.has(key)) {
      const memberships = await auth.findMembershipsByAccountId(ctx.accountId);
      userIdCache.set(
        key,
        memberships.find((m) => m.businessId === ctx.businessId)?.userId,
      );
    }
    return userIdCache.get(key);
  }

  const toParty = (p: {
    id: string;
    name: string;
    mobile: string | null;
    state_code: string | null;
    party_type: string;
  }): PartyHit => ({
    id: p.id,
    name: p.name,
    mobile: p.mobile,
    stateCode: p.state_code,
    type: p.party_type,
  });
  const toItem = (i: Record<string, unknown>): ItemHit => ({
    id: String(i.id),
    name: String(i.name),
    unit: String(i.base_unit ?? 'piece'),
    salePrice: String(i.sale_price ?? '0'),
    taxRate: String(i.default_tax_rate ?? '0'),
    stock: i.quantity != null ? String(i.quantity) : null,
  });

  return {
    async searchParties(ctx, query) {
      const res = await parties.listParties(
        ctx.businessId,
        ctx.accountId,
        { page: 1, limit: 8, q: query } as never,
        'owner',
      );
      return res.data.map(toParty);
    },

    async searchItems(ctx, query) {
      const res = await items.listItems(ctx.businessId, ctx.accountId, {
        page: 1,
        limit: 8,
        q: query,
        sort: 'name',
        order: 'asc',
      } as never);
      return (res.data as unknown as Record<string, unknown>[]).map(toItem);
    },

    async getBusiness(ctx) {
      const [b] = await db
        .select({
          name: businesses.name,
          gstin: businesses.gstin,
          stateCode: businesses.stateCode,
        })
        .from(businesses)
        .where(eq(businesses.id, ctx.businessId))
        .limit(1);
      if (!b) throw new AppError('NOT_FOUND', 'Business not found', 404);
      return { name: b.name, gstin: b.gstin, stateCode: b.stateCode };
    },

    async getParty(ctx, partyId) {
      try {
        return toParty(
          await parties.getParty(ctx.businessId, ctx.accountId, partyId),
        );
      } catch {
        return null;
      }
    },

    async getItem(ctx, itemId) {
      try {
        return toItem(
          (await items.getItem(
            ctx.businessId,
            ctx.accountId,
            itemId,
          )) as unknown as Record<string, unknown>,
        );
      } catch {
        return null;
      }
    },

    async findQuotation(ctx, q) {
      const res = await sales.listDocuments(ctx.businessId, ctx.accountId, {
        page: 1,
        limit: 5,
        document_type: 'estimate',
        q,
        sort: 'document_date',
        order: 'desc',
      } as never);
      const out = [];
      for (const d of res.data) {
        let partyName = 'Walk-in customer';
        if (d.party_id) {
          try {
            partyName = (
              await parties.getParty(ctx.businessId, ctx.accountId, d.party_id)
            ).name;
          } catch {
            /* keep the default */
          }
        }
        out.push({
          id: d.id,
          number: d.document_number ?? '',
          partyName,
          partyStateCode: d.party_state_code,
          status: d.status,
          total: String(d.total_amount),
        });
      }
      return out;
    },

    async getPartyBalance(ctx, partyId) {
      const res = await reports.getPartyOutstanding(
        ctx.businessId,
        ctx.accountId,
        {
          page: 1,
          limit: 1,
          party_id: partyId,
        } as never,
      );
      const row = (
        res.data as {
          rows: {
            balance: string;
            balance_type: 'receivable' | 'payable' | 'settled';
          }[];
        }
      ).rows[0];
      return row
        ? { balance: row.balance, kind: row.balance_type }
        : { balance: '0', kind: 'settled' as const };
    },

    async listPartyDocuments(ctx, partyId, limit) {
      const res = await sales.listDocuments(ctx.businessId, ctx.accountId, {
        page: 1,
        limit,
        party_id: partyId,
        status: 'finalized',
        sort: 'document_date',
        order: 'desc',
      } as never);
      return res.data.map((d) => ({
        number: d.document_number ?? '',
        type: d.document_type,
        date: String(d.document_date).slice(0, 10),
        total: String(d.total_amount),
        paid: String(d.paid_amount),
      }));
    },

    async listUnpaidInvoices(ctx, partyId) {
      const res = await sales.listDocuments(ctx.businessId, ctx.accountId, {
        page: 1,
        limit: 100,
        party_id: partyId,
        status: 'finalized',
        sort: 'document_date',
        order: 'asc',
      } as never);
      const invoiceTypes = new Set([
        'tax_invoice',
        'bill_of_supply',
        'normal_invoice',
        'pos',
      ]);
      return res.data
        .filter((d) => invoiceTypes.has(d.document_type))
        .map((d) => ({
          id: d.id,
          number: d.document_number ?? '',
          due: (Number(d.total_amount) - Number(d.paid_amount)).toFixed(2),
        }))
        .filter((d) => Number(d.due) > 0);
    },

    async recordPayment(ctx, p: PaymentPayload) {
      const created = await payments.createPayment(
        ctx.businessId,
        ctx.accountId,
        await userId(ctx),
        {
          party_id: p.partyId,
          direction: 'received',
          amount: p.amount,
          payment_mode: p.mode,
          source: 'manual',
          notes: 'Recorded via WhatsApp',
          allocations: p.allocations.map((a) => ({
            sales_document_id: a.documentId,
            allocated_amount: a.amount,
          })),
        } as never,
      );
      return { id: created.id };
    },

    async findDocument(ctx, number) {
      const res = await sales.listDocuments(ctx.businessId, ctx.accountId, {
        page: 1,
        limit: 6,
        q: number,
        sort: 'document_date',
        order: 'desc',
      } as never);
      const out = [];
      for (const d of res.data) {
        if (d.status !== 'finalized' && d.status !== 'converted') continue;
        let partyName = 'Walk-in customer';
        if (d.party_id) {
          try {
            partyName = (
              await parties.getParty(ctx.businessId, ctx.accountId, d.party_id)
            ).name;
          } catch {
            /* keep the default */
          }
        }
        out.push({
          id: d.id,
          number: d.document_number ?? '',
          type: d.document_type,
          partyName,
          total: String(d.total_amount),
        });
      }
      return out;
    },

    async findRecentSimilar(ctx, { partyId, total, type }) {
      const since = new Date(Date.now() - 15 * 60_000);
      const [row] = await db
        .select({ number: salesDocuments.documentNumber })
        .from(salesDocuments)
        .where(
          and(
            eq(salesDocuments.businessId, ctx.businessId),
            eq(salesDocuments.isDeleted, false),
            eq(salesDocuments.documentType, type as never),
            partyId ? eq(salesDocuments.partyId, partyId) : sql`true`,
            sql`${salesDocuments.totalAmount}::numeric = ${total}::numeric`,
            gte(salesDocuments.createdAt, since),
          ),
        )
        .orderBy(desc(salesDocuments.createdAt))
        .limit(1);
      return row?.number ? { number: row.number } : null;
    },

    async createParty(ctx, p: PartyPayload) {
      const created = await parties.createParty(
        ctx.businessId,
        ctx.accountId,
        await userId(ctx),
        {
          name: p.name,
          mobile: p.mobile,
          party_type: p.partyType,
          gstin: p.gstin ?? undefined,
          party_status: 'regular',
        } as never,
        'owner',
      );
      return { id: created.id, name: created.name };
    },

    /**
     * create → add lines → finalize, exactly as the app does. If anything fails
     * the draft is removed so no half-made invoice is left behind.
     */
    async createDocument(ctx, doc: DocumentPayload) {
      const uid = await userId(ctx);
      const draft = await sales.createDocument(
        ctx.businessId,
        ctx.accountId,
        uid,
        {
          document_type: doc.documentType,
          document_series: doc.series,
          party_id: doc.partyId,
          is_gst_formal: doc.isGstFormal,
          party_state_code: doc.partyStateCode,
          notes: doc.validityDays ? `Valid for ${doc.validityDays} days` : null,
        } as never,
      );
      try {
        let order = 0;
        for (const line of doc.lines) {
          await sales.addLine(ctx.businessId, ctx.accountId, uid, draft.id, {
            item_id: line.itemId,
            quantity: line.quantity,
            unit: line.unit,
            unit_price: line.unitPrice,
            discount_amount: '0',
            tax_type: 'none',
            tax_rate: line.taxRate,
            sort_order: order++,
          } as never);
        }
        const finalized = await sales.finalizeDocument(
          ctx.businessId,
          ctx.accountId,
          uid,
          draft.id,
          {} as never,
        );
        const full = await sales.getDocument(
          ctx.businessId,
          ctx.accountId,
          draft.id,
        );
        return {
          id: draft.id,
          number: finalized.document_number ?? full.document_number ?? '',
          total: String(full.total_amount),
        };
      } catch (error) {
        await sales
          .deleteDocument(ctx.businessId, ctx.accountId, uid, draft.id)
          .catch(() => {});
        throw error;
      }
    },

    async convertQuotation(ctx, conv: ConvertPayload) {
      const uid = await userId(ctx);
      const draft = await sales.convertDocument(
        ctx.businessId,
        ctx.accountId,
        uid,
        conv.documentId,
        {
          target_type: conv.targetType,
          apply_gst: conv.isGstFormal,
        } as never,
      );
      try {
        const finalized = await sales.finalizeDocument(
          ctx.businessId,
          ctx.accountId,
          uid,
          draft.id,
          {} as never,
        );
        const full = await sales.getDocument(
          ctx.businessId,
          ctx.accountId,
          draft.id,
        );
        return {
          id: draft.id,
          number: finalized.document_number ?? full.document_number ?? '',
          total: String(full.total_amount),
        };
      } catch (error) {
        await sales
          .deleteDocument(ctx.businessId, ctx.accountId, uid, draft.id)
          .catch(() => {});
        throw error;
      }
    },
  };
}
