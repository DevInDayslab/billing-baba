import { beforeEach, describe, expect, test } from 'bun:test';
import {
  ConfirmationService,
  parseDecision,
} from '../../../src/modules/ai-assistant/actions/confirmation';
import type {
  CommercePorts,
  ConvertPayload,
  DocumentPayload,
  ItemPayload,
  PartyPayload,
  PaymentPayload,
  PendingAction,
  PendingActionStore,
  PurchasePayload,
} from '../../../src/modules/ai-assistant/actions/types';
import {
  type ToolContext,
  ToolRegistry,
} from '../../../src/modules/ai-assistant/tool-registry';
import { createWriteTools } from '../../../src/modules/ai-assistant/tools/write-tools';

const ctx: ToolContext = {
  accountId: 'acc1',
  businessId: 'biz1',
  role: 'owner',
  phoneE164: '+919811111111',
};
const T0 = new Date('2026-11-29T10:00:00Z');

class MemStore implements PendingActionStore {
  actions: PendingAction[] = [];
  now = T0;
  async create(input: Omit<PendingAction, 'id' | 'status' | 'result'>) {
    for (const a of this.actions)
      if (a.phoneE164 === input.phoneE164 && a.status === 'pending')
        a.status = 'cancelled';
    const a: PendingAction = {
      ...input,
      id: `a${this.actions.length + 1}`,
      status: 'pending',
    };
    this.actions.push(a);
    return a;
  }
  async findLatestPending(phone: string, now: Date) {
    return (
      [...this.actions]
        .reverse()
        .find(
          (a) =>
            a.phoneE164 === phone &&
            a.status === 'pending' &&
            a.expiresAt > now,
        ) ?? null
    );
  }
  async claim(id: string) {
    const a = this.actions.find((x) => x.id === id);
    if (!a || a.status !== 'pending') return false;
    a.status = 'executing';
    return true;
  }
  async complete(id: string, result: Record<string, unknown>) {
    const a = this.actions.find((x) => x.id === id)!;
    a.status = 'done';
    a.result = result;
  }
  async fail(id: string) {
    this.actions.find((x) => x.id === id)!.status = 'failed';
  }
  async cancel(id: string) {
    this.actions.find((x) => x.id === id)!.status = 'cancelled';
  }
}

class FakePorts implements CommercePorts {
  gstin: string | null = '23ABCDE1234F1Z5';
  stateCode: string | null = '23';
  partyState: string | null = '23';
  recent: { number: string } | null = null;
  quotations: {
    id: string;
    number: string;
    partyName: string;
    partyStateCode: string | null;
    status: string;
    total: string;
  }[] = [];
  created: {
    parties: PartyPayload[];
    docs: DocumentPayload[];
    conversions: ConvertPayload[];
  } = { parties: [], docs: [], conversions: [] };
  failCreate: string | null = null;
  existingMobile: string | null = null;

  async searchParties(_c: ToolContext, q: string) {
    const all = [
      {
        id: 'p-sharma',
        name: 'Sharma Traders',
        mobile: '9811111111',
        stateCode: this.partyState,
        type: 'customer',
      },
      {
        id: 'p-verma',
        name: 'Verma Kirana',
        mobile: '9833333333',
        stateCode: '27',
        type: 'customer',
      },
      {
        id: 'p-supp',
        name: 'Mehta Supplies',
        mobile: '9844444444',
        stateCode: '23',
        type: 'supplier',
      },
    ];
    if (this.existingMobile && q === this.existingMobile)
      return [
        {
          id: 'p-x',
          name: 'Existing Person',
          mobile: this.existingMobile,
          stateCode: null,
          type: 'customer',
        },
      ];
    return all.filter(
      (p) =>
        p.name.toLowerCase().includes(q.toLowerCase()) ||
        (p.mobile ?? '').includes(q),
    );
  }
  async searchItems(_c: ToolContext, q: string) {
    return [
      {
        id: 'i-rice',
        name: 'Basmati Rice',
        unit: 'kg',
        salePrice: '90',
        purchasePrice: '70',
        taxRate: '18',
        stock: '250',
      },
    ].filter((i) => i.name.toLowerCase().includes(q.toLowerCase()));
  }
  async getBusiness() {
    return {
      name: 'Sharma Store',
      gstin: this.gstin,
      stateCode: this.stateCode,
    };
  }
  async getParty(_c: ToolContext, id: string) {
    return (await this.searchParties(_c, '')).find((p) => p.id === id) ?? null;
  }
  async getItem(_c: ToolContext, id: string) {
    return (await this.searchItems(_c, '')).find((i) => i.id === id) ?? null;
  }
  async findQuotation(_c: ToolContext, q: string) {
    return this.quotations.filter((x) =>
      x.number.toLowerCase().includes(q.toLowerCase()),
    );
  }
  docs: {
    id: string;
    number: string;
    type: string;
    partyName: string;
    total: string;
  }[] = [];
  detail:
    | import('../../../src/modules/ai-assistant/actions/types').DocumentDetail
    | null = null;
  cancelled: string[] = [];
  failCancel = false;
  async getDocumentDetail(_c: ToolContext, n: string) {
    return this.detail && this.detail.number.toLowerCase() === n.toLowerCase()
      ? this.detail
      : null;
  }
  async cancelDocument(_c: ToolContext, id: string) {
    if (this.failCancel) throw new Error('cannot cancel');
    this.cancelled.push(id);
  }
  async findDocument(_c: ToolContext, n: string) {
    return this.docs.filter((d) =>
      d.number.toLowerCase().includes(n.toLowerCase()),
    );
  }
  balance: { balance: string; kind: 'receivable' | 'payable' | 'settled' } = {
    balance: '90000',
    kind: 'receivable',
  };
  async getPartyBalance() {
    return this.balance;
  }
  async listPartyDocuments() {
    return [
      {
        number: 'INV-124',
        type: 'tax_invoice',
        date: '2026-11-28',
        total: '1062',
        paid: '500',
      },
    ];
  }
  bills: { id: string; number: string; due: string }[] = [];
  purchasesCreated: PurchasePayload[] = [];
  itemsCreated: ItemPayload[] = [];
  searched: unknown[] = [];
  docRows: {
    number: string;
    type: string;
    partyName: string;
    date: string;
    total: string;
    paid: string;
  }[] = [];
  count = 0;
  async listUnpaidBills() {
    return this.bills;
  }
  async createPurchaseBill(_c: ToolContext, b: PurchasePayload) {
    if (this.failCreate) throw new Error(this.failCreate);
    this.purchasesCreated.push(b);
    return { id: 'pb-1', number: 'PB-7', total: b.total };
  }
  async createItem(_c: ToolContext, i: ItemPayload) {
    this.itemsCreated.push(i);
    return { id: 'item-9', name: i.name };
  }
  async searchDocuments(_c: ToolContext, f: unknown) {
    this.searched.push(f);
    return this.docRows;
  }
  async countDocuments() {
    return this.count;
  }
  unpaid: { id: string; number: string; due: string }[] = [];
  payments: PaymentPayload[] = [];
  async listUnpaidInvoices() {
    return this.unpaid;
  }
  async recordPayment(_c: ToolContext, p: PaymentPayload) {
    if (this.failCreate) throw new Error(this.failCreate);
    this.payments.push(p);
    return { id: 'pay-1' };
  }
  async findRecentSimilar() {
    return this.recent;
  }
  async createParty(_c: ToolContext, p: PartyPayload) {
    if (this.failCreate) throw new Error(this.failCreate);
    this.created.parties.push(p);
    return { id: 'new-party', name: p.name };
  }
  async createDocument(_c: ToolContext, d: DocumentPayload) {
    if (this.failCreate) throw new Error(this.failCreate);
    this.created.docs.push(d);
    return {
      id: 'doc-1',
      number: d.series === 'EST' ? 'EST-5' : 'INV-124',
      total: d.total,
    };
  }
  async convertQuotation(_c: ToolContext, c: ConvertPayload) {
    this.created.conversions.push(c);
    return { id: 'doc-2', number: 'INV-125', total: c.total };
  }
}

let store: MemStore;
let ports: FakePorts;
let registry: ToolRegistry;
const run = (name: string, args: unknown, c: ToolContext = ctx) =>
  registry.execute(name, args, c);

beforeEach(() => {
  store = new MemStore();
  ports = new FakePorts();
  registry = new ToolRegistry(
    createWriteTools({ ports, store, now: () => T0 }),
    { isLicensed: async () => true },
  );
});

describe('search tools', () => {
  test('return ids the prepare tools need', async () => {
    const parties = (await run('search_parties', { query: 'sharma' })) as {
      ok: true;
      result: { parties: { id: string }[] };
    };
    expect(parties.result.parties[0]?.id).toBe('p-sharma');
    const items = (await run('search_items', { query: 'rice' })) as {
      ok: true;
      result: { items: { sale_price: string }[] };
    };
    expect(items.result.items[0]?.sale_price).toBe('₹90');
  });
});

describe('propose_sale_invoice', () => {
  test('GST business, same state: CGST+SGST on top, series INV, saved only as a pending action', async () => {
    const r = await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 10 }],
    });
    expect(r.ok).toBe(true);
    const a = store.actions[0]!;
    const d = a.payload as DocumentPayload;
    expect(a.kind).toBe('create_sale_invoice');
    expect(a.status).toBe('pending');
    expect(d).toMatchObject({
      documentType: 'tax_invoice',
      series: 'INV',
      isGstFormal: true,
      partyId: 'p-sharma',
      total: '1062.00',
    });
    expect(a.previewText).toContain('Sales invoice for Sharma Traders');
    expect(a.previewText).toContain('1. Basmati Rice - 10 kg x ₹90 = ₹900');
    expect(a.previewText).toContain('GST: ₹162');
    expect(a.previewText).toContain('Total: ₹1,062');
    expect(a.previewText).toContain('unpaid');
    expect(ports.created.docs).toHaveLength(0); // nothing created yet
    expect(a.expiresAt.getTime() - T0.getTime()).toBe(10 * 60_000);
  });

  test('different state uses IGST with the same total', async () => {
    ports.partyState = '27';
    const r = await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 10 }],
    });
    expect(r.ok).toBe(true);
    expect((store.actions[0]!.payload as DocumentPayload).total).toBe(
      '1062.00',
    );
  });

  test('business without GSTIN: bill of supply, no tax', async () => {
    ports.gstin = null;
    await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 10 }],
    });
    const d = store.actions[0]!.payload as DocumentPayload;
    expect(d).toMatchObject({
      documentType: 'bill_of_supply',
      isGstFormal: false,
      total: '900.00',
    });
    expect(store.actions[0]!.previewText).not.toContain('GST:');
  });

  test('a stated rate overrides the catalogue price', async () => {
    await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 2, rate: 100 }],
    });
    expect(
      (store.actions[0]!.payload as DocumentPayload).lines[0]?.unitPrice,
    ).toBe('100.00');
  });

  test('unknown party or item is sent back to the model, nothing is stored', async () => {
    const a = await run('propose_sale_invoice', {
      party_id: 'nope',
      lines: [{ item_id: 'i-rice', quantity: 1 }],
    });
    expect(!a.ok && a.error.code).toBe('NEEDS_INFO');
    const b = await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'nope', quantity: 1 }],
    });
    expect(!b.ok && b.error.code).toBe('NEEDS_INFO');
    expect(store.actions).toHaveLength(0);
  });

  test('rejects zero/negative/huge quantities, extra fields and a missing phone', async () => {
    for (const q of [0, -1, 5_000_000]) {
      expect(
        (
          await run('propose_sale_invoice', {
            party_id: 'p-sharma',
            lines: [{ item_id: 'i-rice', quantity: q }],
          })
        ).ok,
      ).toBe(false);
    }
    expect(
      (
        await run('propose_sale_invoice', {
          party_id: 'p-sharma',
          business_id: 'x',
          lines: [{ item_id: 'i-rice', quantity: 1 }],
        })
      ).ok,
    ).toBe(false);
    const noPhone = await run(
      'propose_sale_invoice',
      { party_id: 'p-sharma', lines: [{ item_id: 'i-rice', quantity: 1 }] },
      { ...ctx, phoneE164: undefined },
    );
    expect(noPhone.ok).toBe(false);
    expect(store.actions).toHaveLength(0);
  });

  test('warns about a likely duplicate', async () => {
    ports.recent = { number: 'INV-120' };
    await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 10 }],
    });
    expect(store.actions[0]!.previewText).toContain('INV-120');
  });

  test('a new prepared action replaces the earlier pending one', async () => {
    await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 1 }],
    });
    await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 2 }],
    });
    expect(store.actions.map((a) => a.status)).toEqual([
      'cancelled',
      'pending',
    ]);
  });
});

describe('other prepare tools', () => {
  test('quotation: EST series, 15 days by default, custom validity honoured', async () => {
    await run('propose_quotation', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 5 }],
    });
    expect(store.actions[0]!.payload).toMatchObject({
      documentType: 'estimate',
      series: 'EST',
      validityDays: 15,
    });
    expect(store.actions[0]!.previewText).toContain('Valid for: 15 days');
    await run('propose_quotation', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 5 }],
      validity_days: 30,
    });
    expect((store.actions[1]!.payload as DocumentPayload).validityDays).toBe(
      30,
    );
  });

  test('party: valid mobile accepted, invalid and duplicate refused', async () => {
    await run('propose_create_party', {
      name: 'Rohit Sharma',
      mobile: '+91 98765 43210',
    });
    expect(store.actions[0]!.payload).toMatchObject({
      name: 'Rohit Sharma',
      mobile: '9876543210',
      partyType: 'customer',
    });
    expect(
      (await run('propose_create_party', { name: 'Rohit', mobile: '12345' }))
        .ok,
    ).toBe(false);
    ports.existingMobile = '9812345678';
    const dup = await run('propose_create_party', {
      name: 'Someone',
      mobile: '9812345678',
    });
    expect(!dup.ok && dup.error.message).toContain('already exists');
  });

  test('convert: exact number, only open quotations, ambiguity is reported', async () => {
    ports.quotations = [
      {
        id: 'q1',
        number: 'EST-12',
        partyName: 'Gupta Ji',
        partyStateCode: '23',
        status: 'finalized',
        total: '1000',
      },
      {
        id: 'q2',
        number: 'EST-13',
        partyName: 'Gupta Ji',
        partyStateCode: '23',
        status: 'converted',
        total: '500',
      },
    ];
    expect(
      (await run('propose_convert_quotation', { quotation_number: 'EST-12' }))
        .ok,
    ).toBe(true);
    expect(store.actions[0]!.payload).toMatchObject({
      documentId: 'q1',
      targetType: 'tax_invoice',
    });
    const used = await run('propose_convert_quotation', {
      quotation_number: 'EST-13',
    });
    expect(!used.ok && used.error.message).toContain('converted');
    const many = await run('propose_convert_quotation', {
      quotation_number: 'EST',
    });
    expect(!many.ok && many.error.message).toContain('Several');
    const none = await run('propose_convert_quotation', {
      quotation_number: 'ZZ-1',
    });
    expect(!none.ok && none.error.message).toContain('No quotation');
  });
});

describe('propose_record_payment', () => {
  beforeEach(() => {
    ports.unpaid = [
      { id: 'd1', number: 'INV-120', due: '2000.00' },
      { id: 'd2', number: 'INV-123', due: '4000.00' },
    ];
  });

  test('settles the oldest invoices first and says which', async () => {
    const r = await run('propose_record_payment', {
      party_id: 'p-sharma',
      amount: 5000,
      mode: 'upi',
    });
    expect(r.ok).toBe(true);
    const a = store.actions[0]!;
    const p = a.payload as PaymentPayload;
    expect(a.kind).toBe('record_payment');
    expect(p.allocations).toEqual([
      { documentId: 'd1', number: 'INV-120', amount: '2000.00' },
      { documentId: 'd2', number: 'INV-123', amount: '3000.00' },
    ]);
    expect(a.previewText).toContain('From: Sharma Traders');
    expect(a.previewText).toContain('Amount: ₹5,000');
    expect(a.previewText).toContain('Mode: UPI');
    expect(a.previewText).toContain('INV-120 ₹2,000, INV-123 ₹3,000');
    expect(ports.payments).toHaveLength(0); // nothing recorded yet
  });

  test('an amount larger than what is due keeps the rest on account', async () => {
    await run('propose_record_payment', {
      party_id: 'p-sharma',
      amount: 7000,
      mode: 'cash',
    });
    const a = store.actions[0]!;
    expect((a.payload as PaymentPayload).allocations).toHaveLength(2);
    expect(a.previewText).toContain('Kept on account: ₹1,000');
  });

  test('a customer with no unpaid invoices: asks first (quotation? advance?), then keeps on account only when told', async () => {
    ports.unpaid = [];
    const first = await run('propose_record_payment', {
      party_id: 'p-sharma',
      amount: 500,
      mode: 'cash',
    });
    expect(!first.ok && first.error.message).toContain('convert');
    expect(store.actions).toHaveLength(0);
    await run('propose_record_payment', {
      party_id: 'p-sharma',
      amount: 500,
      mode: 'cash',
      keep_on_account: true,
    });
    expect(store.actions[0]!.previewText).toContain('kept on account');
  });

  test('suppliers, unknown parties, bad modes and bad amounts are refused', async () => {
    const sup = await run('propose_record_payment', {
      party_id: 'p-supp',
      amount: 100,
      mode: 'cash',
    });
    expect(!sup.ok && sup.error.message).toContain('supplier');
    expect(
      (
        await run('propose_record_payment', {
          party_id: 'nope',
          amount: 100,
          mode: 'cash',
        })
      ).ok,
    ).toBe(false);
    expect(
      (
        await run('propose_record_payment', {
          party_id: 'p-sharma',
          amount: 100,
          mode: 'bitcoin',
        })
      ).ok,
    ).toBe(false);
    for (const amount of [0, -5]) {
      expect(
        (
          await run('propose_record_payment', {
            party_id: 'p-sharma',
            amount,
            mode: 'cash',
          })
        ).ok,
      ).toBe(false);
    }
    expect(store.actions).toHaveLength(0);
  });

  test('confirming records it once, with the allocations, and reports them', async () => {
    const svc = new ConfirmationService(store, ports, () => T0);
    await run('propose_record_payment', {
      party_id: 'p-sharma',
      amount: 5000,
      mode: 'upi',
    });
    const r = await svc.handle('+919811111111', 'confirm');
    expect(r?.kind).toBe('done');
    expect(r?.reply).toContain(
      'Payment of ₹5,000 recorded from Sharma Traders (UPI)',
    );
    expect(r?.reply).toContain('Applied to INV-120, INV-123');
    expect(ports.payments).toHaveLength(1);
    expect(await svc.handle('+919811111111', 'confirm')).toBeNull();
    expect(ports.payments).toHaveLength(1);
  });

  test('a failure is reported and nothing is claimed as recorded', async () => {
    const svc = new ConfirmationService(store, ports, () => T0);
    await run('propose_record_payment', {
      party_id: 'p-sharma',
      amount: 100,
      mode: 'cash',
    });
    ports.failCreate = 'Allocation exceeds invoice balance';
    const r = await svc.handle('+919811111111', '1');
    expect(r?.kind).toBe('failed');
    expect(r?.reply).toContain('Nothing was saved');
  });
});

describe('purchase bills', () => {
  test('uses the supplier, the saved purchase price and GST', async () => {
    const r = await run('propose_purchase_bill', {
      party_id: 'p-supp',
      lines: [{ item_id: 'i-rice', quantity: 100 }],
    });
    expect(r.ok).toBe(true);
    const a = store.actions[0]!;
    const p = a.payload as PurchasePayload;
    expect(a.kind).toBe('create_purchase_bill');
    expect(p).toMatchObject({
      partyId: 'p-supp',
      isGstFormal: true,
      total: '8260.00',
    });
    expect(p.lines[0]?.unitPrice).toBe('70.00');
    expect(a.previewText).toContain('Purchase bill from Mehta Supplies');
    expect(a.previewText).toContain('1. Basmati Rice - 100 kg x ₹70 = ₹7,000');
    expect(a.previewText).toContain('GST: ₹1,260');
    expect(ports.purchasesCreated).toHaveLength(0);
  });

  test('a customer is not accepted as the supplier; a stated rate wins', async () => {
    const c = await run('propose_purchase_bill', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 1 }],
    });
    expect(!c.ok && c.error.message).toContain('is a customer');
    await run('propose_purchase_bill', {
      party_id: 'p-supp',
      lines: [{ item_id: 'i-rice', quantity: 10, rate: 65 }],
      supplier_invoice_number: 'S-88',
    });
    expect(
      (store.actions[0]!.payload as PurchasePayload).lines[0]?.unitPrice,
    ).toBe('65.00');
    expect(store.actions[0]!.previewText).toContain(
      'Supplier invoice no: S-88',
    );
  });

  test('confirming creates it once and reports the number', async () => {
    const svc = new ConfirmationService(store, ports, () => T0);
    await run('propose_purchase_bill', {
      party_id: 'p-supp',
      lines: [{ item_id: 'i-rice', quantity: 10 }],
    });
    const r = await svc.handle('+919811111111', 'yes');
    expect(r?.reply).toContain(
      'Purchase bill PB-7 created from Mehta Supplies',
    );
    expect(ports.purchasesCreated).toHaveLength(1);
    expect(await svc.handle('+919811111111', 'yes')).toBeNull();
  });
});

describe('payments to suppliers', () => {
  beforeEach(() => {
    ports.bills = [
      { id: 'b1', number: 'PB-3', due: '3000.00' },
      { id: 'b2', number: 'PB-5', due: '4000.00' },
    ];
  });

  test('settles the oldest purchase bills first', async () => {
    const r = await run('propose_record_payment', {
      party_id: 'p-supp',
      amount: 5000,
      mode: 'bank_transfer',
      direction: 'paid',
    });
    expect(r.ok).toBe(true);
    const p = store.actions[0]!.payload as PaymentPayload;
    expect(p.direction).toBe('paid');
    expect(p.allocations).toEqual([
      { documentId: 'b1', number: 'PB-3', amount: '3000.00' },
      { documentId: 'b2', number: 'PB-5', amount: '2000.00' },
    ]);
    expect(store.actions[0]!.previewText).toContain('Payment made');
    expect(store.actions[0]!.previewText).toContain('To: Mehta Supplies');
    expect(store.actions[0]!.previewText).toContain('Mode: Bank transfer');
  });

  test('the direction must match the party type', async () => {
    const a = await run('propose_record_payment', {
      party_id: 'p-sharma',
      amount: 100,
      mode: 'cash',
      direction: 'paid',
    });
    expect(!a.ok && a.error.message).toContain('is a customer');
    const b = await run('propose_record_payment', {
      party_id: 'p-supp',
      amount: 100,
      mode: 'cash',
    });
    expect(!b.ok && b.error.message).toContain('is a supplier');
  });

  test('confirming says paid to the supplier and records the direction', async () => {
    const svc = new ConfirmationService(store, ports, () => T0);
    await run('propose_record_payment', {
      party_id: 'p-supp',
      amount: 3000,
      mode: 'cash',
      direction: 'paid',
    });
    const r = await svc.handle('+919811111111', '1');
    expect(r?.reply).toContain(
      'Payment of ₹3,000 made to Mehta Supplies (Cash)',
    );
    expect(ports.payments[0]?.direction).toBe('paid');
  });
});

describe('delivery challan and new items', () => {
  test('challan: no tax, series DC, no payment line', async () => {
    const r = await run('propose_delivery_challan', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 10 }],
    });
    expect(r.ok).toBe(true);
    const d = store.actions[0]!.payload as DocumentPayload;
    expect(d).toMatchObject({
      documentType: 'delivery_challan',
      series: 'DC',
      isGstFormal: false,
      total: '900.00',
    });
    expect(store.actions[0]!.previewText).toContain(
      'Delivery challan for Sharma Traders',
    );
    expect(store.actions[0]!.previewText).not.toContain('GST:');
    expect(store.actions[0]!.previewText).toContain('not a bill');
    const svc = new ConfirmationService(store, ports, () => T0);
    expect((await svc.handle('+919811111111', 'confirm'))?.reply).toContain(
      'Delivery challan',
    );
  });

  test('new item: needs name, unit and price; refuses a duplicate name', async () => {
    const ok = await run('propose_create_item', {
      name: 'Toor Dal',
      unit: 'KG',
      sale_price: 120,
      purchase_price: 100,
      tax_rate: 5,
      reorder_level: 20,
      opening_quantity: 50,
    });
    expect(ok.ok).toBe(true);
    expect(store.actions[0]!.payload).toMatchObject({
      name: 'Toor Dal',
      unit: 'kg',
      salePrice: '120.00',
      purchasePrice: '100.00',
      taxRate: '5',
      reorderLevel: '20',
      openingQuantity: '50',
    });
    expect(store.actions[0]!.previewText).toContain('Opening stock: 50 kg');
    const dup = await run('propose_create_item', {
      name: 'basmati rice',
      unit: 'kg',
      sale_price: 90,
    });
    expect(!dup.ok && dup.error.message).toContain('already exists');
    expect(
      (
        await run('propose_create_item', {
          name: 'XY',
          unit: 'kg',
          sale_price: -1,
        })
      ).ok,
    ).toBe(false);
    const svc = new ConfirmationService(store, ports, () => T0);
    expect((await svc.handle('+919811111111', 'yes'))?.reply).toContain(
      'Item added: Toor Dal',
    );
    expect(ports.itemsCreated).toHaveLength(1);
  });
});

describe('document search and counts', () => {
  beforeEach(() => {
    ports.docRows = [
      {
        number: 'INV-3',
        type: 'tax_invoice',
        partyName: 'Sharma Traders',
        date: '2026-11-28',
        total: '1000',
        paid: '1000',
      },
      {
        number: 'INV-4',
        type: 'tax_invoice',
        partyName: 'Verma Kirana',
        date: '2026-11-29',
        total: '500',
        paid: '0',
      },
      {
        number: 'INV-5',
        type: 'tax_invoice',
        partyName: 'Verma Kirana',
        date: '2026-11-29',
        total: '9000',
        paid: '4000',
      },
    ];
  });
  const result = (r: unknown) =>
    (
      r as {
        result: { count: number; documents: { number: string; due: string }[] };
      }
    ).result;

  test('status, amount and period filters', async () => {
    expect(
      result(await run('find_documents', { status: 'unpaid' })).documents.map(
        (d) => d.number,
      ),
    ).toEqual(['INV-4', 'INV-5']);
    expect(
      result(await run('find_documents', { status: 'paid' })).documents.map(
        (d) => d.number,
      ),
    ).toEqual(['INV-3']);
    expect(
      result(await run('find_documents', { min_amount: 600 })).documents.map(
        (d) => d.number,
      ),
    ).toEqual(['INV-3', 'INV-5']);
    expect(
      result(
        await run('find_documents', { status: 'unpaid', max_amount: 600 }),
      ).documents.map((d) => d.number),
    ).toEqual(['INV-4']);
    const first = result(
      await run('find_documents', {
        period: 'last_week',
        type: 'tax_invoice',
        party_id: 'p-verma',
      }),
    );
    expect(first.count).toBe(3);
    const f = ports.searched.at(-1) as {
      partyId?: string;
      type?: string;
      from?: string;
      to?: string;
    };
    expect(f).toMatchObject({ partyId: 'p-verma', type: 'tax_invoice' });
    expect(f.from && f.to && f.from < f.to).toBe(true);
  });

  test('formats money and due, rejects unknown filters', async () => {
    const d = result(await run('find_documents', { number: 'INV-5' }))
      .documents[2];
    expect(d?.due).toBe('₹5,000');
    expect((await run('find_documents', { type: 'sandwich' })).ok).toBe(false);
    expect((await run('find_documents', { limit: 100 })).ok).toBe(false);
  });

  test('count_documents returns the count for a period', async () => {
    ports.count = 6;
    const r = (await run('count_documents', {
      type: 'estimate',
      period: 'last_week',
    })) as {
      ok: true;
      result: { count: number; type: string; period: string };
    };
    expect(r.result).toEqual({
      type: 'estimate',
      period: 'last week',
      count: 6,
    });
    expect((await run('count_documents', { type: 'nonsense' })).ok).toBe(false);
  });
});

describe('party lookups', () => {
  test('party_balance explains who owes whom, in formatted money', async () => {
    const r = (await run('party_balance', { party_id: 'p-sharma' })) as {
      ok: true;
      result: Record<string, string>;
    };
    expect(r.result).toMatchObject({
      party: 'Sharma Traders',
      balance: '₹90,000',
      meaning: 'the party owes you',
    });
    ports.balance = { balance: '0', kind: 'settled' };
    const s = (await run('party_balance', { party_id: 'p-sharma' })) as {
      ok: true;
      result: Record<string, string>;
    };
    expect(s.result.meaning).toBe('nothing pending');
    expect((await run('party_balance', { party_id: 'nope' })).ok).toBe(false);
  });

  test('recent_documents lists totals, paid and due', async () => {
    const r = (await run('recent_documents', { party_id: 'p-sharma' })) as {
      ok: true;
      result: { documents: Record<string, string>[] };
    };
    expect(r.result.documents[0]).toMatchObject({
      number: 'INV-124',
      type: 'tax invoice',
      total: '₹1,062',
      paid: '₹500',
      due: '₹562',
    });
    expect(
      (await run('recent_documents', { party_id: 'p-sharma', limit: 50 })).ok,
    ).toBe(false);
  });
});

describe('send_document_pdf', () => {
  const sent: {
    phone: string;
    doc: { id: string; type: string; number: string; caption: string };
  }[] = [];
  let ok = true;
  function reg() {
    sent.length = 0;
    return new ToolRegistry(
      createWriteTools({
        ports,
        store,
        sendDocument: async (phone, doc) => {
          sent.push({ phone, doc });
          return ok;
        },
      }),
      { isLicensed: async () => true },
    );
  }
  beforeEach(() => {
    ok = true;
    ports.docs = [
      {
        id: 'd1',
        number: 'INV-124',
        type: 'tax_invoice',
        partyName: 'Sharma Traders',
        total: '1062',
      },
      {
        id: 'd2',
        number: 'INV-1240',
        type: 'tax_invoice',
        partyName: 'Verma',
        total: '500',
      },
    ];
  });

  test('sends the PDF of the exact document to the owner’s own number', async () => {
    const r = await reg().execute(
      'send_document_pdf',
      { document_number: 'INV-124' },
      ctx,
    );
    expect(r.ok).toBe(true);
    expect(sent).toHaveLength(1);
    expect(sent[0]).toMatchObject({
      phone: '+919811111111',
      doc: { id: 'd1', type: 'tax_invoice', number: 'INV-124' },
    });
    expect(sent[0]?.doc.caption).toBe('INV-124 - Sharma Traders - ₹1,062');
  });

  test('unknown, ambiguous and failed sends are reported, never claimed as sent', async () => {
    const none = await reg().execute(
      'send_document_pdf',
      { document_number: 'ZZ-1' },
      ctx,
    );
    expect(!none.ok && none.error.message).toContain('No document');
    const many = await reg().execute(
      'send_document_pdf',
      { document_number: 'INV' },
      ctx,
    );
    expect(!many.ok && many.error.message).toContain('Several');
    ok = false;
    const failed = await reg().execute(
      'send_document_pdf',
      { document_number: 'INV-124' },
      ctx,
    );
    expect(!failed.ok && failed.error.message).toContain('could not be sent');
  });

  test('without a sender or phone the tool refuses', async () => {
    const r = await run('send_document_pdf', { document_number: 'INV-124' });
    expect(r.ok).toBe(false);
  });
});

describe('parseDecision', () => {
  test('confirm, edit and cancel in English, Hinglish and button words', () => {
    for (const t of ['1', 'Yes', 'haan', 'OK', 'confirm', 'kar do'])
      expect(parseDecision(t)).toBe('confirm');
    for (const t of ['2', 'edit', 'Change'])
      expect(parseDecision(t)).toBe('edit');
    for (const t of ['3', 'cancel', 'nahi', 'No.'])
      expect(parseDecision(t)).toBe('cancel');
    for (const t of ['hello', 'what is gst', ''])
      expect(parseDecision(t)).toBeNull();
  });
});

describe('ConfirmationService', () => {
  const PHONE = '+919811111111';
  let svc: ConfirmationService;
  beforeEach(() => {
    svc = new ConfirmationService(store, ports, () => T0);
  });

  async function prepareInvoice() {
    await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 10 }],
    });
  }

  test('nothing pending, or not a decision → null (the AI handles it)', async () => {
    expect(await svc.handle(PHONE, '1')).toBeNull();
    await prepareInvoice();
    expect(await svc.handle(PHONE, 'what about discounts?')).toBeNull();
    expect(ports.created.docs).toHaveLength(0);
  });

  test('confirm creates the invoice exactly once and reports its number', async () => {
    await prepareInvoice();
    const r = await svc.handle(PHONE, 'confirm');
    expect(r?.kind).toBe('done');
    expect(r?.reply).toContain('Invoice INV-124 created for Sharma Traders');
    expect(r?.reply).toContain('₹1,062');
    expect(ports.created.docs).toHaveLength(1);
    expect(store.actions[0]!.status).toBe('done');
    expect(await svc.handle(PHONE, 'confirm')).toBeNull(); // nothing pending any more
    expect(ports.created.docs).toHaveLength(1);
  });

  test('a double tap executes once', async () => {
    await prepareInvoice();
    const [a, b] = await Promise.all([
      svc.handle(PHONE, '1'),
      svc.handle(PHONE, '1'),
    ]);
    expect([a?.kind, b?.kind].sort()).toEqual(['already_handled', 'done']);
    expect(ports.created.docs).toHaveLength(1);
  });

  test('party, quotation and conversion confirmations', async () => {
    await run('propose_create_party', {
      name: 'Rohit Sharma',
      mobile: '9876543210',
    });
    expect((await svc.handle(PHONE, 'yes'))?.reply).toContain(
      'Party added: Rohit Sharma',
    );
    await run('propose_quotation', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 5 }],
    });
    expect((await svc.handle(PHONE, 'yes'))?.reply).toContain(
      'Quotation EST-5 created',
    );
    ports.quotations = [
      {
        id: 'q1',
        number: 'EST-12',
        partyName: 'Gupta Ji',
        partyStateCode: '23',
        status: 'finalized',
        total: '1000',
      },
    ];
    await run('propose_convert_quotation', { quotation_number: 'EST-12' });
    expect((await svc.handle(PHONE, 'yes'))?.reply).toContain(
      'converted to invoice INV-125',
    );
    expect(ports.created.parties).toHaveLength(1);
    expect(ports.created.conversions).toHaveLength(1);
  });

  test('cancel and edit discard the preview without creating anything', async () => {
    await prepareInvoice();
    expect((await svc.handle(PHONE, 'cancel'))?.reply).toContain(
      'Nothing was saved',
    );
    await prepareInvoice();
    expect((await svc.handle(PHONE, 'edit'))?.kind).toBe('edit');
    expect(ports.created.docs).toHaveLength(0);
    expect(await svc.handle(PHONE, '1')).toBeNull();
  });

  test('a failure is reported honestly and nothing is claimed as saved', async () => {
    await prepareInvoice();
    ports.failCreate = 'Insufficient stock';
    const r = await svc.handle(PHONE, 'confirm');
    expect(r?.kind).toBe('failed');
    expect(r?.reply).toContain('Insufficient stock');
    expect(r?.reply).toContain('Nothing was saved');
    expect(store.actions[0]!.status).toBe('failed');
  });

  test('an expired preview can no longer be confirmed', async () => {
    await prepareInvoice();
    const late = new ConfirmationService(
      store,
      ports,
      () => new Date(T0.getTime() + 11 * 60_000),
    );
    expect(await late.handle(PHONE, 'confirm')).toBeNull();
    expect(ports.created.docs).toHaveLength(0);
  });

  test('another number cannot confirm this number’s preview', async () => {
    await prepareInvoice();
    expect(await svc.handle('+919999999999', 'confirm')).toBeNull();
    expect(ports.created.docs).toHaveLength(0);
  });
});

describe('placeholder phone numbers', () => {
  test('a made-up mobile such as 9999999999 is refused, the owner is asked to type it', async () => {
    const ports = {
      searchParties: async () => [],
    } as unknown as CommercePorts;
    const tools = createWriteTools({ ports, store: new MemStore() });
    const reg = new ToolRegistry(tools, { isLicensed: async () => true });
    for (const mobile of ['9999999999', '1234567890']) {
      const r = await reg.execute(
        'propose_create_party',
        { name: 'Naitik Shah', mobile, party_type: 'customer' },
        ctx,
      );
      expect(r.ok).toBe(false);
    }
  });
});

describe('editing and cancelling existing documents', () => {
  const quotation = () => ({
    id: 'doc-old',
    number: 'EST-5',
    type: 'estimate',
    status: 'finalized',
    partyId: 'p-sharma',
    partyName: 'Sharma Traders',
    total: '100',
    paid: '0',
    validityDays: 30,
    lines: [
      {
        itemId: 'i-rice',
        itemName: 'Rice',
        quantity: '2',
        unit: 'kg',
        rate: '50',
      },
    ],
  });

  test('get_document shows the lines so the model can correct them', async () => {
    ports.detail = quotation();
    const r = await run('get_document', { document_number: 'EST-5' });
    expect(r.ok && JSON.stringify(r.result)).toContain('i-rice');
  });

  test('an edit only prepares a replacement; confirming creates the new one and cancels the old', async () => {
    ports.detail = quotation();
    const prepared = await run('propose_edit_document', {
      document_number: 'EST-5',
      lines: [{ item_id: 'i-rice', quantity: 3 }],
    });
    expect(prepared.ok).toBe(true);
    expect(store.actions[0]?.kind).toBe('replace_document');
    expect(store.actions[0]?.previewText).toContain('EST-5 is cancelled');
    expect(ports.created.docs).toHaveLength(0);
    expect(ports.cancelled).toEqual([]);

    const svc = new ConfirmationService(store, ports, () => T0);
    const done = await svc.handle(ctx.phoneE164 as string, '1');
    expect(done?.kind).toBe('done');
    expect(ports.created.docs).toHaveLength(1);
    expect(ports.created.docs[0]?.validityDays).toBe(30); // kept from the old quotation
    expect(ports.cancelled).toEqual(['doc-old']);
    expect(done?.kind === 'done' && done.document?.number).toBe('EST-5');
  });

  test('if the old one cannot be cancelled the owner is told, the new one still exists', async () => {
    ports.detail = quotation();
    ports.failCancel = true;
    await run('propose_edit_document', {
      document_number: 'EST-5',
      lines: [{ item_id: 'i-rice', quantity: 3 }],
    });
    const done = await new ConfirmationService(store, ports, () => T0).handle(
      ctx.phoneE164 as string,
      '1',
    );
    expect(done?.kind === 'done' && done.reply).toContain(
      'could not cancel EST-5',
    );
  });

  test('documents with a payment, cancelled ones and unknown numbers are refused', async () => {
    ports.detail = { ...quotation(), paid: '50' };
    const paid = await run('propose_edit_document', {
      document_number: 'EST-5',
      lines: [{ item_id: 'i-rice', quantity: 3 }],
    });
    expect(!paid.ok && paid.error.message).toContain('payment');
    ports.detail = { ...quotation(), status: 'cancelled' };
    expect(
      (await run('propose_cancel_document', { document_number: 'EST-5' })).ok,
    ).toBe(false);
    expect(
      (await run('propose_cancel_document', { document_number: 'XYZ-9' })).ok,
    ).toBe(false);
    expect(store.actions).toHaveLength(0);
  });

  test('cancel needs confirmation, then cancels', async () => {
    ports.detail = quotation();
    await run('propose_cancel_document', { document_number: 'EST-5' });
    expect(ports.cancelled).toEqual([]);
    const done = await new ConfirmationService(store, ports, () => T0).handle(
      ctx.phoneE164 as string,
      '1',
    );
    expect(done?.kind === 'done' && done.reply).toContain('EST-5');
    expect(ports.cancelled).toEqual(['doc-old']);
  });
});

describe('adding many at once', () => {
  const many = {
    parties: [
      { name: 'Naitik Shah', mobile: '9810000011', party_type: 'customer' },
      { name: 'Kiran Gupta', mobile: '9810000022', party_type: 'supplier' },
    ],
    items: [
      { name: 'TV', unit: 'piece', sale_price: 96000, purchase_price: 80000 },
      { name: 'AC', unit: 'piece', sale_price: 60000, purchase_price: 50000 },
      { name: 'Fan', unit: 'piece', sale_price: 2500 },
    ],
  };

  test('one preview lists everything and one Confirm saves it all', async () => {
    const r = await run('propose_create_many', many);
    expect(r.ok).toBe(true);
    expect(store.actions).toHaveLength(1);
    const preview = store.actions[0]?.previewText ?? '';
    expect(preview).toContain('Parties (2)');
    expect(preview).toContain('Items (3)');
    expect(preview).toContain('TV');
    const svc = new ConfirmationService(store, ports, () => T0);
    const done = await svc.handle('+919811111111', '1');
    expect(done?.kind).toBe('done');
    expect(done?.kind === 'done' && done.reply).toContain(
      '2 parties and 3 items',
    );
    expect(done?.kind === 'done' && done.continues).toBe(true);
    expect(ports.created.parties).toHaveLength(2);
  });

  test('bad or placeholder numbers, duplicates and empty requests are refused before any preview', async () => {
    expect(
      (
        await run('propose_create_many', {
          parties: [{ name: 'A B', mobile: '12345' }],
          items: [],
        })
      ).ok,
    ).toBe(false);
    expect(
      (
        await run('propose_create_many', {
          parties: [{ name: 'A B', mobile: '9999999999' }],
          items: [],
        })
      ).ok,
    ).toBe(false);
    expect(
      (
        await run('propose_create_many', {
          parties: [
            { name: 'A B', mobile: '9810000011' },
            { name: 'C D', mobile: '9810000011' },
          ],
          items: [],
        })
      ).ok,
    ).toBe(false);
    expect(
      (await run('propose_create_many', { parties: [], items: [] })).ok,
    ).toBe(false);
    expect(store.actions).toHaveLength(0);
  });
});

describe('item optional fields', () => {
  test('HSN code and MRP appear in the preview; a bad HSN is refused', async () => {
    const ok = await run('propose_create_item', {
      name: 'Smart TV',
      unit: 'piece',
      sale_price: 40000,
      hsn_code: '85287217',
      mrp: 45000,
    });
    expect(ok.ok).toBe(true);
    expect(store.actions[0]?.previewText).toContain('HSN/SAC: 85287217');
    expect(store.actions[0]?.previewText).toContain('MRP');
    const bad = await run('propose_create_item', {
      name: 'Smart TV 2',
      unit: 'piece',
      sale_price: 1,
      hsn_code: 'ABC',
    });
    expect(bad.ok).toBe(false);
  });
});

describe('line details (serial, batch, expiry ...)', () => {
  test('an invoice line keeps the details and the preview shows them', async () => {
    const r = await run('propose_sale_invoice', {
      party_id: 'p-sharma',
      lines: [
        { item_id: 'i-rice', quantity: 10, batch_no: 'B7', exp_date: '2027-03' },
      ],
    });
    expect(r.ok).toBe(true);
    const a = store.actions[0]!;
    const d = a.payload as DocumentPayload;
    expect(d.lines[0]?.details).toEqual({ batchNo: 'B7', expDate: '2027-03' });
    expect(a.previewText).toContain('Batch: B7 · Exp: 2027-03');
  });

  test('a line without details has none', async () => {
    await run('propose_quotation', {
      party_id: 'p-sharma',
      lines: [{ item_id: 'i-rice', quantity: 1 }],
    });
    const d = store.actions[0]!.payload as DocumentPayload;
    expect(d.lines[0]?.details).toBeUndefined();
  });

  test('purchase bills do not accept line details', async () => {
    const r = await run('propose_purchase_bill', {
      party_id: 'p-supp',
      lines: [{ item_id: 'i-rice', quantity: 10, rate: 70, batch_no: 'B7' }],
    });
    expect(r.ok).toBe(false);
    expect((r as { error: { code: string } }).error.code).toBe(
      'INVALID_ARGUMENTS',
    );
  });

  test('get_document returns the details and an edit keeps them', async () => {
    ports.detail = {
      id: 'd-9',
      number: 'INV-9',
      type: 'tax_invoice',
      status: 'finalized',
      partyId: 'p-sharma',
      partyName: 'Sharma Traders',
      total: '1062',
      paid: '0',
      validityDays: null,
      lines: [
        {
          itemId: 'i-rice',
          itemName: 'Basmati Rice',
          quantity: '10',
          unit: 'kg',
          rate: '90',
          details: { serialNo: 'SN-1', size: 'L' },
        },
      ],
    };
    const got = (await run('get_document', { document_number: 'INV-9' })) as {
      ok: true;
      result: { lines: Record<string, unknown>[] };
    };
    expect(got.result.lines[0]).toMatchObject({ serial_no: 'SN-1', size: 'L' });

    const r = await run('propose_edit_document', {
      document_number: 'INV-9',
      lines: [
        { item_id: 'i-rice', quantity: 8, serial_no: 'SN-1', size: 'L' },
      ],
    });
    expect(r.ok).toBe(true);
    const p = store.actions[0]!.payload as { doc: DocumentPayload };
    expect(p.doc.lines[0]?.details).toEqual({ serialNo: 'SN-1', size: 'L' });
  });
});
