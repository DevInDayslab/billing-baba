import { z } from 'zod';
import { resolveReportPeriod } from '../../../shared/reporting/report-period';
import type { ToolContext, ToolDefinition } from '../tool-registry';
import { PERIOD_LABELS, rupees } from './format';

/** The slice of the existing services the read tools use (so tests can fake them). */
export interface ReadToolServices {
  dashboard: {
    getDashboard(
      businessId: string,
      accountId: string,
      query: { period: 'custom'; from: string; to: string },
    ): Promise<{
      sales: {
        total_amount: string;
        invoice_count: number;
        received_amount: string;
        balance_amount: string;
      };
      purchases: { total_amount: string; bill_count: number };
      finance: { cash_in: string; cash_out: string; expenses: string };
      overview: {
        total_receivable: string;
        receivable_party_count: number;
        total_payable: string;
        payable_party_count: number;
      };
      inventory: {
        low_stock_count: number;
        negative_stock_count: number;
        low_stock_items: {
          item_name: string;
          quantity: string;
          reorder_level: string;
        }[];
      };
    }>;
  };
  reports: {
    getProfitLoss(
      businessId: string,
      accountId: string,
      query: Record<string, unknown>,
    ): Promise<{
      net_profit: string;
      items: { particular: string; amount: string; is_header: boolean }[];
    }>;
    getPartyOutstanding(
      businessId: string,
      accountId: string,
      query: Record<string, unknown>,
    ): Promise<{
      data: {
        summary: { total_receivable: string; total_payable: string };
        rows: { party_name: string; balance: string; balance_type: string }[];
      };
    }>;
    getSalePurchaseByParty(
      businessId: string,
      accountId: string,
      query: Record<string, unknown>,
    ): Promise<{
      data: {
        rows: {
          party_name: string;
          sale_amount: string;
          purchase_amount: string;
        }[];
      };
    }>;
  };
}

const PERIODS = [
  'today',
  'yesterday',
  'this_week',
  'last_week',
  'this_month',
  'last_month',
  'this_year',
] as const;
const periodField = z
  .enum(PERIODS)
  .describe('Time period. Use today when the owner does not say.');

function range(period: (typeof PERIODS)[number], now: Date) {
  const r = resolveReportPeriod({ period, now });
  return {
    from: r.from.toISOString(),
    to: r.to.toISOString(),
    label: PERIOD_LABELS[period] ?? period,
  };
}

/**
 * Read-only business questions. Every number comes from the same services the
 * app and desktop reports use; each tool also returns a ready-made `display`
 * string (Indian digit grouping) that the model must repeat as-is.
 */
export function createReadTools(
  services: ReadToolServices,
  now: () => Date = () => new Date(),
): ToolDefinition[] {
  const businessSummary: ToolDefinition = {
    name: 'business_summary',
    description:
      'Overview of the business for a period: sales, purchases, customer and supplier outstanding, low-stock items. Use for "how was business today", "sales this month", "kitna sale hua". payments_received is only available for today.',
    kind: 'read',
    input: z.object({ period: periodField.default('today') }).strict(),
    run: async (ctx: ToolContext, args) => {
      const period = (args as { period: (typeof PERIODS)[number] }).period;
      const r = range(period, now());
      const d = await services.dashboard.getDashboard(
        ctx.businessId,
        ctx.accountId,
        {
          period: 'custom',
          from: r.from,
          to: r.to,
        },
      );
      return {
        period: r.label,
        sales: {
          total: rupees(d.sales.total_amount),
          invoices: d.sales.invoice_count,
        },
        purchases: {
          total: rupees(d.purchases.total_amount),
          bills: d.purchases.bill_count,
        },
        // The dashboard only tracks cash movement for today.
        payments_received:
          period === 'today' ? rupees(d.finance.cash_in) : null,
        payments_made: period === 'today' ? rupees(d.finance.cash_out) : null,
        customer_outstanding: {
          total: rupees(d.overview.total_receivable),
          customers: d.overview.receivable_party_count,
        },
        supplier_outstanding: {
          total: rupees(d.overview.total_payable),
          suppliers: d.overview.payable_party_count,
        },
        low_stock_items: d.inventory.low_stock_count,
        note: 'Outstanding and low stock are current totals, not limited to the period. Use the display strings exactly.',
      };
    },
  };

  const profit: ToolDefinition = {
    name: 'profit_summary',
    description:
      'Profit for a period from the profit and loss report. Use for "profit kitna hua".',
    kind: 'read',
    input: z.object({ period: periodField.default('today') }).strict(),
    run: async (ctx: ToolContext, args) => {
      const period = (args as { period: (typeof PERIODS)[number] }).period;
      const pl = await services.reports.getProfitLoss(
        ctx.businessId,
        ctx.accountId,
        { period, page: 1, limit: 20 },
      );
      return {
        period: PERIOD_LABELS[period] ?? period,
        net_profit: rupees(pl.net_profit),
        breakdown: pl.items
          .filter((i) => !i.is_header && Number(i.amount) !== 0)
          .slice(0, 8)
          .map((i) => ({ item: i.particular, amount: rupees(i.amount) })),
      };
    },
  };

  const outstanding: ToolDefinition = {
    name: 'outstanding',
    description:
      'Pending money. receivable = what customers owe you, payable = what you owe suppliers. Includes the parties with the largest balances.',
    kind: 'read',
    input: z.object({ kind: z.enum(['receivable', 'payable']) }).strict(),
    run: async (ctx: ToolContext, args) => {
      const { kind } = args as { kind: 'receivable' | 'payable' };
      const res = await services.reports.getPartyOutstanding(
        ctx.businessId,
        ctx.accountId,
        {
          page: 1,
          limit: 100,
          party_type: kind === 'receivable' ? 'customer' : 'supplier',
        },
      );
      const rows = res.data.rows
        .filter((r) => r.balance_type === kind && Number(r.balance) > 0)
        .sort((a, b) => Number(b.balance) - Number(a.balance));
      const total =
        kind === 'receivable'
          ? res.data.summary.total_receivable
          : res.data.summary.total_payable;
      return {
        kind,
        total: rupees(total),
        parties_with_balance: rows.length,
        largest: rows
          .slice(0, 5)
          .map((r) => ({ party: r.party_name, amount: rupees(r.balance) })),
      };
    },
  };

  const topCustomers: ToolDefinition = {
    name: 'top_customers',
    description: 'Customers who bought the most (by sales amount) in a period.',
    kind: 'read',
    input: z
      .object({
        period: periodField.default('this_month'),
        limit: z.number().int().min(1).max(10).default(5),
      })
      .strict(),
    run: async (ctx: ToolContext, args) => {
      const { period, limit } = args as {
        period: (typeof PERIODS)[number];
        limit: number;
      };
      const res = await services.reports.getSalePurchaseByParty(
        ctx.businessId,
        ctx.accountId,
        {
          period,
          page: 1,
          limit: 100,
        },
      );
      const rows = res.data.rows
        .filter((r) => Number(r.sale_amount) > 0)
        .sort((a, b) => Number(b.sale_amount) - Number(a.sale_amount))
        .slice(0, limit);
      return {
        period: PERIOD_LABELS[period] ?? period,
        customers: rows.map((r, i) => ({
          rank: i + 1,
          party: r.party_name,
          sales: rupees(r.sale_amount),
        })),
      };
    },
  };

  const lowStock: ToolDefinition = {
    name: 'low_stock',
    description:
      'Items that are at or below their reorder level, with current quantity.',
    kind: 'read',
    input: z.object({}).strict(),
    run: async (ctx: ToolContext) => {
      const r = range('today', now());
      const d = await services.dashboard.getDashboard(
        ctx.businessId,
        ctx.accountId,
        { period: 'custom', from: r.from, to: r.to },
      );
      return {
        low_stock_count: d.inventory.low_stock_count,
        negative_stock_count: d.inventory.negative_stock_count,
        items: d.inventory.low_stock_items.slice(0, 10).map((i) => ({
          item: i.item_name,
          quantity: i.quantity,
          reorder_level: i.reorder_level,
        })),
      };
    },
  };

  return [businessSummary, profit, outstanding, topCustomers, lowStock];
}
