import { z } from 'zod';
import {
  calculateLineTax,
  resolveTaxType,
} from '../../../shared/documents/document-tax.service';
import { normalizeIndianMobile } from '../../../shared/utils/phone-number';
import type {
  CommercePorts,
  DocLine,
  DocumentPayload,
  PaymentPayload,
  PendingActionStore,
} from '../actions/types';
import type { ToolContext, ToolDefinition } from '../tool-registry';
import { rupees } from './format';

const TTL_MS = 10 * 60_000;
const MAX_QTY = 1_000_000;
const MAX_LINES = 30;

class NeedsInfo extends Error {
  readonly code = 'NEEDS_INFO';
}

const lineSchema = z
  .object({
    item_id: z.string().describe('Item id from search_items'),
    quantity: z.number().positive().max(MAX_QTY),
    unit: z
      .string()
      .max(30)
      .optional()
      .describe('Only if the owner stated a unit; otherwise omit'),
    rate: z
      .number()
      .min(0)
      .max(100_000_000)
      .optional()
      .describe(
        'Rate per unit ONLY if the owner stated one; otherwise omit to use the catalogue price',
      ),
  })
  .strict();

const money = (n: number) => n.toFixed(2);
const num = (v: string) => Number.parseFloat(v);

function previewLines(
  lines: {
    name: string;
    qty: string;
    unit: string;
    rate: string;
    total: string;
  }[],
): string {
  return lines
    .map(
      (l, i) =>
        `${i + 1}. ${l.name} - ${l.qty} ${l.unit} x ${rupees(l.rate)} = ${rupees(l.total)}`,
    )
    .join('\n');
}

/**
 * Search and "prepare" tools. Nothing here writes to the books: the prepare
 * tools only store a pending action and a preview rendered by code. The owner
 * must confirm before anything is created (see ConfirmationService).
 */
export function createWriteTools(deps: {
  ports: CommercePorts;
  store: PendingActionStore;
  /** Delivers a document's PDF on WhatsApp (optional). */
  sendDocument?: (
    phoneE164: string,
    doc: {
      businessId: string;
      accountId: string;
      id: string;
      type: string;
      number: string;
      caption: string;
    },
  ) => Promise<boolean>;
  now?: () => Date;
}): ToolDefinition[] {
  const { ports, store } = deps;
  const now = deps.now ?? (() => new Date());

  async function buildDocument(
    ctx: ToolContext,
    input: { party_id: string; lines: z.infer<typeof lineSchema>[] },
    kind: 'invoice' | 'quotation',
    validityDays?: number,
  ): Promise<{ payload: DocumentPayload; preview: string; warning?: string }> {
    if (input.lines.length > MAX_LINES)
      throw new NeedsInfo(`At most ${MAX_LINES} items per document.`);
    const [business, party] = await Promise.all([
      ports.getBusiness(ctx),
      ports.getParty(ctx, input.party_id),
    ]);
    if (!party)
      throw new NeedsInfo(
        'Party not found. Use search_parties first and pass its id.',
      );

    // Same rule as the app: GST invoices only for GST-registered businesses.
    const isGstFormal = Boolean(business.gstin);
    const taxType = resolveTaxType(
      isGstFormal,
      business.stateCode,
      party.stateCode,
    );

    const lines: DocLine[] = [];
    const display: {
      name: string;
      qty: string;
      unit: string;
      rate: string;
      total: string;
    }[] = [];
    let total = 0;
    let tax = 0;
    for (const l of input.lines) {
      const item = await ports.getItem(ctx, l.item_id);
      if (!item)
        throw new NeedsInfo(
          `Item ${l.item_id} not found. Use search_items first.`,
        );
      const unit = l.unit?.trim() || item.unit;
      const rate = l.rate ?? num(item.salePrice);
      if (!Number.isFinite(rate))
        throw new NeedsInfo(
          `No price for ${item.name}. Ask the owner for the rate.`,
        );
      const taxRate = isGstFormal ? item.taxRate : '0';
      const calc = calculateLineTax({
        quantity: String(l.quantity),
        unitPrice: money(rate),
        discountAmount: '0',
        taxType,
        taxRate,
      });
      total += num(calc.lineTotal);
      tax += num(calc.taxAmount);
      lines.push({
        itemId: item.id,
        itemName: item.name,
        quantity: String(l.quantity),
        unit,
        unitPrice: money(rate),
        taxRate,
      });
      display.push({
        name: item.name,
        qty: String(l.quantity),
        unit,
        rate: money(rate),
        total: calc.taxableAmount,
      });
    }

    const payload: DocumentPayload = {
      partyId: party.id,
      partyName: party.name,
      partyStateCode: party.stateCode,
      documentType:
        kind === 'quotation'
          ? 'estimate'
          : isGstFormal
            ? 'tax_invoice'
            : 'bill_of_supply',
      series: kind === 'quotation' ? 'EST' : 'INV',
      isGstFormal,
      lines,
      validityDays,
      total: money(total),
    };

    const title = kind === 'quotation' ? 'Quotation' : 'Sales invoice';
    const preview = [
      `${title} for ${party.name}`,
      '',
      previewLines(display),
      ...(tax > 0 ? ['', `GST: ${rupees(tax)}`] : ['']),
      `Total: ${rupees(total)}`,
      kind === 'quotation'
        ? `Valid for: ${validityDays} days`
        : 'Payment: not recorded (unpaid)',
    ].join('\n');

    let warning: string | undefined;
    if (kind === 'invoice') {
      const dup = await ports.findRecentSimilar(ctx, {
        partyId: party.id,
        total: money(total),
        type: payload.documentType,
      });
      if (dup)
        warning = `Heads up: ${dup.number} for the same party and amount was created in the last 15 minutes.`;
    }
    return {
      payload,
      preview: warning ? `${preview}\n\n${warning}` : preview,
      warning,
    };
  }

  async function store_(
    ctx: ToolContext,
    kind:
      | 'create_sale_invoice'
      | 'create_quotation'
      | 'create_party'
      | 'convert_quotation'
      | 'record_payment',
    payload: unknown,
    preview: string,
  ) {
    if (!ctx.phoneE164)
      throw new NeedsInfo('This conversation has no phone number.');
    await store.create({
      phoneE164: ctx.phoneE164,
      accountId: ctx.accountId,
      businessId: ctx.businessId,
      kind,
      payload: payload as never,
      previewText: preview,
      expiresAt: new Date(now().getTime() + TTL_MS),
    });
    return {
      status: 'PENDING_CONFIRMATION',
      preview,
      note: 'Nothing is saved yet. The owner will see this preview with Confirm, Edit and Cancel buttons. Do not repeat the preview or say it was created; just add one short sentence at most.',
    };
  }

  const searchParties: ToolDefinition = {
    name: 'search_parties',
    description:
      'Find customers or suppliers by name or mobile number. Returns ids to use in prepare tools.',
    kind: 'read',
    input: z.object({ query: z.string().min(1).max(100) }).strict(),
    run: async (ctx, args) => {
      const hits = await ports.searchParties(
        ctx,
        (args as { query: string }).query,
      );
      return {
        parties: hits.map((p) => ({
          id: p.id,
          name: p.name,
          mobile: p.mobile,
          type: p.type,
        })),
      };
    },
  };

  const searchItems: ToolDefinition = {
    name: 'search_items',
    description:
      'Find inventory items by name (English or Hinglish). Returns ids, unit, catalogue sale price and current stock.',
    kind: 'read',
    input: z.object({ query: z.string().min(1).max(100) }).strict(),
    run: async (ctx, args) => {
      const hits = await ports.searchItems(
        ctx,
        (args as { query: string }).query,
      );
      return {
        items: hits.map((i) => ({
          id: i.id,
          name: i.name,
          unit: i.unit,
          sale_price: rupees(i.salePrice),
          stock: i.stock,
        })),
      };
    },
  };

  const proposeInvoice: ToolDefinition = {
    name: 'propose_sale_invoice',
    description:
      'Prepare a sales invoice for the owner to confirm. Saves NOTHING. Needs a party_id and at least one line. If the owner states a rate use it; otherwise omit rate to use the catalogue price.',
    kind: 'propose',
    input: z
      .object({
        party_id: z.string(),
        lines: z.array(lineSchema).min(1).max(MAX_LINES),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        party_id: string;
        lines: z.infer<typeof lineSchema>[];
      };
      const { payload, preview } = await buildDocument(ctx, a, 'invoice');
      return store_(ctx, 'create_sale_invoice', payload, preview);
    },
  };

  const proposeQuotation: ToolDefinition = {
    name: 'propose_quotation',
    description:
      'Prepare a quotation for the owner to confirm. Saves NOTHING. validity_days only if the owner states it (default 15).',
    kind: 'propose',
    input: z
      .object({
        party_id: z.string(),
        lines: z.array(lineSchema).min(1).max(MAX_LINES),
        validity_days: z.number().int().min(1).max(365).optional(),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        party_id: string;
        lines: z.infer<typeof lineSchema>[];
        validity_days?: number;
      };
      const { payload, preview } = await buildDocument(
        ctx,
        a,
        'quotation',
        a.validity_days ?? 15,
      );
      return store_(ctx, 'create_quotation', payload, preview);
    },
  };

  const proposeParty: ToolDefinition = {
    name: 'propose_create_party',
    description:
      'Prepare a new customer or supplier for the owner to confirm. Saves NOTHING. Mobile number is mandatory: ask for it if missing.',
    kind: 'propose',
    input: z
      .object({
        name: z.string().min(2).max(120),
        mobile: z.string().min(10).max(16),
        party_type: z.enum(['customer', 'supplier']).default('customer'),
        gstin: z.string().max(15).optional(),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        name: string;
        mobile: string;
        party_type: 'customer' | 'supplier';
        gstin?: string;
      };
      const mobile = normalizeIndianMobile(a.mobile);
      if (!mobile.ok)
        throw new NeedsInfo(
          'That mobile number is not a valid Indian mobile number. Ask the owner for the 10-digit number.',
        );
      const digits = mobile.e164.replace(/^\+91/, '');
      const existing = (await ports.searchParties(ctx, digits)).find((p) =>
        (p.mobile ?? '').endsWith(digits),
      );
      if (existing)
        throw Object.assign(
          new NeedsInfo(
            `A party with this mobile already exists: ${existing.name}.`,
          ),
          { code: 'ALREADY_EXISTS' },
        );
      const payload = {
        name: a.name.trim(),
        mobile: digits,
        partyType: a.party_type,
        gstin: a.gstin?.toUpperCase() ?? null,
      };
      const preview = [
        'New party',
        '',
        `Name: ${payload.name}`,
        `Mobile: ${digits}`,
        `Type: ${payload.partyType === 'supplier' ? 'Supplier' : 'Customer'}`,
        ...(payload.gstin ? [`GSTIN: ${payload.gstin}`] : []),
      ].join('\n');
      return store_(ctx, 'create_party', payload, preview);
    },
  };

  const proposeConvert: ToolDefinition = {
    name: 'propose_convert_quotation',
    description:
      'Prepare converting an existing quotation into a sales invoice, for the owner to confirm. Saves NOTHING. Pass the quotation number such as EST-12.',
    kind: 'propose',
    input: z.object({ quotation_number: z.string().min(1).max(40) }).strict(),
    run: async (ctx, args) => {
      const q = (args as { quotation_number: string }).quotation_number.trim();
      const found = await ports.findQuotation(ctx, q);
      const exact = found.filter(
        (f) => f.number.toLowerCase() === q.toLowerCase(),
      );
      const pick =
        exact.length === 1
          ? exact[0]
          : found.length === 1
            ? found[0]
            : undefined;
      if (!pick) {
        throw new NeedsInfo(
          found.length === 0
            ? 'No quotation found with that number.'
            : `Several quotations match: ${found.map((f) => f.number).join(', ')}. Ask which one.`,
        );
      }
      if (pick.status !== 'finalized')
        throw new NeedsInfo(
          `Quotation ${pick.number} is ${pick.status}, so it cannot be converted.`,
        );
      const business = await ports.getBusiness(ctx);
      const isGstFormal = Boolean(business.gstin);
      const payload = {
        documentId: pick.id,
        number: pick.number,
        partyName: pick.partyName,
        targetType: isGstFormal ? 'tax_invoice' : 'bill_of_supply',
        isGstFormal,
        total: pick.total,
      };
      const preview = [
        `Convert quotation ${pick.number} to a sales invoice`,
        '',
        `Party: ${pick.partyName}`,
        `Amount: ${rupees(pick.total)}`,
        'Payment: not recorded (unpaid)',
      ].join('\n');
      return store_(ctx, 'convert_quotation', payload, preview);
    },
  };

  const partyBalance: ToolDefinition = {
    name: 'party_balance',
    description:
      'How much one customer owes you (or one supplier is owed). Use after search_parties for "Sharma ka kitna baaki hai".',
    kind: 'read',
    input: z.object({ party_id: z.string() }).strict(),
    run: async (ctx, args) => {
      const party = await ports.getParty(
        ctx,
        (args as { party_id: string }).party_id,
      );
      if (!party)
        throw new NeedsInfo(
          'Party not found. Use search_parties first and pass its id.',
        );
      const b = await ports.getPartyBalance(ctx, party.id);
      return {
        party: party.name,
        balance: rupees(b.balance),
        meaning:
          b.kind === 'receivable'
            ? 'the party owes you'
            : b.kind === 'payable'
              ? 'you owe the party'
              : 'nothing pending',
      };
    },
  };

  const recentDocuments: ToolDefinition = {
    name: 'recent_documents',
    description:
      'The latest invoices and quotations of one party, with totals and how much is paid. Use for "Sharma ke last bills".',
    kind: 'read',
    input: z
      .object({
        party_id: z.string(),
        limit: z.number().int().min(1).max(10).default(5),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as { party_id: string; limit: number };
      const party = await ports.getParty(ctx, a.party_id);
      if (!party)
        throw new NeedsInfo(
          'Party not found. Use search_parties first and pass its id.',
        );
      const docs = await ports.listPartyDocuments(ctx, party.id, a.limit);
      return {
        party: party.name,
        documents: docs.map((d) => ({
          number: d.number,
          type: d.type.replace(/_/g, ' '),
          date: d.date,
          total: rupees(d.total),
          paid: rupees(d.paid),
          due: rupees(Number(d.total) - Number(d.paid)),
        })),
      };
    },
  };

  const proposePayment: ToolDefinition = {
    name: 'propose_record_payment',
    description:
      "Prepare recording a payment RECEIVED from a customer, for the owner to confirm. Saves NOTHING. Needs party_id, amount and how they paid (cash, upi, card, cheque or bank_transfer): ask if the owner did not say. It is applied to the customer's oldest unpaid invoices automatically. Payments TO suppliers are not supported yet.",
    kind: 'propose',
    input: z
      .object({
        party_id: z.string(),
        amount: z.number().positive().max(1_000_000_000),
        mode: z.enum(['cash', 'upi', 'card', 'cheque', 'bank_transfer']),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        party_id: string;
        amount: number;
        mode: PaymentPayload['mode'];
      };
      const party = await ports.getParty(ctx, a.party_id);
      if (!party)
        throw new NeedsInfo(
          'Party not found. Use search_parties first and pass its id.',
        );
      if (party.type === 'supplier')
        throw new NeedsInfo(
          'This is a supplier. Payments to suppliers are not supported on WhatsApp yet.',
        );
      const amount = Math.round(a.amount * 100) / 100;

      // Settle the oldest unpaid invoices first, as the app's payment screen does.
      const unpaid = await ports.listUnpaidInvoices(ctx, party.id);
      let remaining = amount;
      const allocations: PaymentPayload['allocations'] = [];
      for (const inv of unpaid) {
        if (remaining <= 0.004) break;
        const take = Math.min(remaining, Number(inv.due));
        allocations.push({
          documentId: inv.id,
          number: inv.number,
          amount: take.toFixed(2),
        });
        remaining = Math.round((remaining - take) * 100) / 100;
      }
      const payload: PaymentPayload = {
        partyId: party.id,
        partyName: party.name,
        amount: amount.toFixed(2),
        mode: a.mode,
        allocations,
      };
      const preview = [
        'Payment received',
        '',
        `From: ${party.name}`,
        `Amount: ${rupees(amount)}`,
        `Mode: ${a.mode === 'upi' ? 'UPI' : a.mode === 'bank_transfer' ? 'Bank transfer' : a.mode[0]?.toUpperCase() + a.mode.slice(1)}`,
        allocations.length
          ? `Applied to: ${allocations.map((x) => `${x.number} ${rupees(x.amount)}`).join(', ')}`
          : 'Applied to: no unpaid invoices, kept on account',
        ...(remaining > 0.004 && allocations.length
          ? [`Kept on account: ${rupees(remaining)}`]
          : []),
      ].join('\n');
      return store_(ctx, 'record_payment', payload, preview);
    },
  };

  const sendPdf: ToolDefinition = {
    name: 'send_document_pdf',
    description:
      'Send the PDF of an existing invoice or quotation to the owner on WhatsApp. Pass the document number such as INV-124 or EST-5. This only sends a file the owner already owns.',
    kind: 'read',
    input: z.object({ document_number: z.string().min(1).max(40) }).strict(),
    run: async (ctx, args) => {
      if (!deps.sendDocument || !ctx.phoneE164) {
        throw new NeedsInfo('Sending PDFs is not available here.');
      }
      const n = (args as { document_number: string }).document_number.trim();
      const found = await ports.findDocument(ctx, n);
      const exact = found.filter(
        (f) => f.number.toLowerCase() === n.toLowerCase(),
      );
      const pick =
        exact.length === 1
          ? exact[0]
          : found.length === 1
            ? found[0]
            : undefined;
      if (!pick) {
        throw new NeedsInfo(
          found.length === 0
            ? 'No document found with that number.'
            : `Several documents match: ${found.map((f) => f.number).join(', ')}. Ask which one.`,
        );
      }
      const ok = await deps.sendDocument(ctx.phoneE164, {
        businessId: ctx.businessId,
        accountId: ctx.accountId,
        id: pick.id,
        type: pick.type,
        number: pick.number,
        caption: `${pick.number} - ${pick.partyName} - ${rupees(pick.total)}`,
      });
      if (!ok) {
        throw new NeedsInfo(
          'The PDF could not be sent right now. Tell the owner to try again in a minute.',
        );
      }
      return {
        sent: true,
        document: pick.number,
        note: 'The PDF was sent as a file. Reply with one short sentence.',
      };
    },
  };

  return [
    searchParties,
    searchItems,
    proposeInvoice,
    proposeQuotation,
    proposeParty,
    proposeConvert,
    proposePayment,
    partyBalance,
    recentDocuments,
    sendPdf,
  ];
}
