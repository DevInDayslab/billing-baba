import { beforeEach, describe, expect, test } from 'bun:test';
import {
  ConfirmationService,
  parseDecision,
} from '../../../src/modules/ai-assistant/actions/confirmation';
import type {
  CommercePorts,
  ConvertPayload,
  DocumentPayload,
  PartyPayload,
  PaymentPayload,
  PendingAction,
  PendingActionStore,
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

  test('a customer with no unpaid invoices: kept on account', async () => {
    ports.unpaid = [];
    await run('propose_record_payment', {
      party_id: 'p-sharma',
      amount: 500,
      mode: 'cash',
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
