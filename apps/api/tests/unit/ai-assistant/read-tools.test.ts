import { describe, expect, test } from 'bun:test';
import { rupees } from '../../../src/modules/ai-assistant/tools/format';
import {
  createReadTools,
  type ReadToolServices,
} from '../../../src/modules/ai-assistant/tools/read-tools';

const ctx = { accountId: 'acc1', businessId: 'biz1', role: 'owner' as const };
const NOW = new Date('2026-11-29T10:00:00Z');

describe('rupees', () => {
  test('Indian digit grouping', () => {
    expect(rupees('245000')).toBe('₹2,45,000');
    expect(rupees(42500)).toBe('₹42,500');
    expect(rupees('1234567.5')).toBe('₹12,34,567.50');
    expect(rupees('0')).toBe('₹0');
    expect(rupees('999.00')).toBe('₹999');
    expect(rupees('-1500')).toBe('-₹1,500');
    expect(rupees(null)).toBe('₹0');
    expect(rupees('x')).toBe('₹0');
  });
});

function fakeServices() {
  const calls: {
    fn: string;
    businessId: string;
    accountId: string;
    query: unknown;
  }[] = [];
  const services: ReadToolServices = {
    dashboard: {
      getDashboard: async (businessId, accountId, query) => {
        calls.push({ fn: 'dashboard', businessId, accountId, query });
        return {
          sales: {
            total_amount: '42500',
            invoice_count: 6,
            received_amount: '30000',
            balance_amount: '12500',
          },
          purchases: { total_amount: '12000', bill_count: 2 },
          finance: { cash_in: '31000', cash_out: '5000', expenses: '800' },
          overview: {
            total_receivable: '245000',
            receivable_party_count: 9,
            total_payable: '56000',
            payable_party_count: 3,
          },
          inventory: {
            low_stock_count: 8,
            negative_stock_count: 1,
            low_stock_items: [
              { item_name: 'Sugar', quantity: '3', reorder_level: '10' },
            ],
          },
        };
      },
    },
    reports: {
      getProfitLoss: async (businessId, accountId, query) => {
        calls.push({ fn: 'profit', businessId, accountId, query });
        return {
          net_profit: '8250',
          items: [
            { particular: 'Sales', amount: '42500', is_header: false },
            { particular: 'Header', amount: '0', is_header: true },
            { particular: 'Zero line', amount: '0', is_header: false },
          ],
        };
      },
      getPartyOutstanding: async (businessId, accountId, query) => {
        calls.push({ fn: 'outstanding', businessId, accountId, query });
        return {
          data: {
            summary: { total_receivable: '245000', total_payable: '56000' },
            rows: [
              {
                party_name: 'Small',
                balance: '500',
                balance_type: 'receivable',
              },
              {
                party_name: 'Big',
                balance: '90000',
                balance_type: 'receivable',
              },
              { party_name: 'Settled', balance: '0', balance_type: 'settled' },
              {
                party_name: 'Supplier',
                balance: '7000',
                balance_type: 'payable',
              },
            ],
          },
        };
      },
      getSalePurchaseByParty: async (businessId, accountId, query) => {
        calls.push({ fn: 'top', businessId, accountId, query });
        return {
          data: {
            rows: [
              { party_name: 'B', sale_amount: '2000', purchase_amount: '0' },
              { party_name: 'A', sale_amount: '9000', purchase_amount: '0' },
              { party_name: 'Zero', sale_amount: '0', purchase_amount: '500' },
            ],
          },
        };
      },
    },
  };
  return { services, calls };
}

const tool = (tools: ReturnType<typeof createReadTools>, name: string) => {
  const t = tools.find((x) => x.name === name);
  if (!t) throw new Error(`no tool ${name}`);
  return t;
};

describe('business_summary', () => {
  test('today: formatted numbers incl. payments received, scoped to the session business', async () => {
    const { services, calls } = fakeServices();
    const t = tool(
      createReadTools(services, () => NOW),
      'business_summary',
    );
    const r = (await t.run(ctx, t.input.parse({ period: 'today' }))) as Record<
      string,
      any
    >;
    expect(r.sales).toEqual({ total: '₹42,500', invoices: 6 });
    expect(r.purchases.total).toBe('₹12,000');
    expect(r.payments_received).toBe('₹31,000');
    expect(r.customer_outstanding.total).toBe('₹2,45,000');
    expect(r.low_stock_items).toBe(8);
    expect(calls[0]).toMatchObject({
      fn: 'dashboard',
      businessId: 'biz1',
      accountId: 'acc1',
    });
    expect((calls[0]?.query as { period: string }).period).toBe('custom');
  });

  test('other periods never claim payments received (the dashboard only tracks today)', async () => {
    const { services } = fakeServices();
    const t = tool(
      createReadTools(services, () => NOW),
      'business_summary',
    );
    const r = (await t.run(
      ctx,
      t.input.parse({ period: 'this_month' }),
    )) as Record<string, any>;
    expect(r.payments_received).toBeNull();
    expect(r.period).toBe('This month');
  });

  test('defaults to today and rejects unknown periods and extra arguments', () => {
    const t = tool(
      createReadTools(fakeServices().services, () => NOW),
      'business_summary',
    );
    expect(t.input.parse({})).toEqual({ period: 'today' });
    expect(t.input.safeParse({ period: 'next_year' }).success).toBe(false);
    expect(
      t.input.safeParse({ period: 'today', business_id: 'x' }).success,
    ).toBe(false);
  });
});

describe('other tools', () => {
  test('profit_summary formats profit and hides headers and zero lines', async () => {
    const t = tool(
      createReadTools(fakeServices().services, () => NOW),
      'profit_summary',
    );
    const r = (await t.run(ctx, t.input.parse({ period: 'today' }))) as Record<
      string,
      any
    >;
    expect(r.net_profit).toBe('₹8,250');
    expect(r.breakdown).toEqual([{ item: 'Sales', amount: '₹42,500' }]);
  });

  test('outstanding lists the biggest balances of the right kind first', async () => {
    const t = tool(
      createReadTools(fakeServices().services, () => NOW),
      'outstanding',
    );
    const r = (await t.run(
      ctx,
      t.input.parse({ kind: 'receivable' }),
    )) as Record<string, any>;
    expect(r.total).toBe('₹2,45,000');
    expect(r.largest.map((x: { party: string }) => x.party)).toEqual([
      'Big',
      'Small',
    ]);
    const p = (await t.run(ctx, t.input.parse({ kind: 'payable' }))) as Record<
      string,
      any
    >;
    expect(p.largest).toEqual([{ party: 'Supplier', amount: '₹7,000' }]);
  });

  test('top_customers ranks by sales and skips zero', async () => {
    const t = tool(
      createReadTools(fakeServices().services, () => NOW),
      'top_customers',
    );
    const r = (await t.run(ctx, t.input.parse({}))) as Record<string, any>;
    expect(r.customers).toEqual([
      { rank: 1, party: 'A', sales: '₹9,000' },
      { rank: 2, party: 'B', sales: '₹2,000' },
    ]);
  });

  test('low_stock returns counts and items', async () => {
    const t = tool(
      createReadTools(fakeServices().services, () => NOW),
      'low_stock',
    );
    const r = (await t.run(ctx, t.input.parse({}))) as Record<string, any>;
    expect(r.low_stock_count).toBe(8);
    expect(r.items).toEqual([
      { item: 'Sugar', quantity: '3', reorder_level: '10' },
    ]);
  });

  test('every tool is read-only and has a strict schema', () => {
    for (const t of createReadTools(fakeServices().services, () => NOW)) {
      expect(t.kind).toBe('read');
      expect(
        t.input.safeParse({
          account_id: 'x',
          period: 'today',
          kind: 'receivable',
        }).success,
      ).toBe(false);
    }
  });
});
