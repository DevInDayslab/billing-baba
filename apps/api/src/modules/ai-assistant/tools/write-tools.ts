import { z } from 'zod';
import {
  calculateLineTax,
  resolveTaxType,
} from '../../../shared/documents/document-tax.service';
import { resolveReportPeriod } from '../../../shared/reporting/report-period';
import { normalizeIndianMobile } from '../../../shared/utils/phone-number';
import type {
  CommercePorts,
  DocLine,
  DocumentPayload,
  ItemPayload,
  PartyPayload,
  PaymentPayload,
  PendingActionStore,
  PurchasePayload,
} from '../actions/types';
import type { ToolContext, ToolDefinition } from '../tool-registry';
import {
  formatLineDetails,
  type LineDetails,
  lineDetailsFromRow,
  lineDetailsToApi,
} from '../../../shared/documents/line-details';
import { rupees } from './format';

const TTL_MS = 10 * 60_000;
const MAX_QTY = 1_000_000;
const MAX_LINES = 30;

class NeedsInfo extends Error {
  readonly code = 'NEEDS_INFO';
}

const lineShape = {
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
};

const lineSchema = z.object(lineShape).strict();

const detail = (what: string) =>
  z
    .string()
    .max(60)
    .optional()
    .describe(`${what}, ONLY if the owner stated it; never invent it`);

/** Invoice, quotation and challan lines can also carry these details (purchase bills cannot). */
const saleLineSchema = z
  .object({
    ...lineShape,
    serial_no: detail('Serial number'),
    batch_no: detail('Batch number'),
    model_no: detail('Model number'),
    mfg_date: detail('Manufacturing date as the owner said it'),
    exp_date: detail('Expiry date as the owner said it'),
    size: detail('Size'),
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
    details?: LineDetails;
  }[],
): string {
  return lines
    .map((l, i) => {
      const extra = formatLineDetails(l.details);
      return `${i + 1}. ${l.name} - ${l.qty} ${l.unit} x ${rupees(l.rate)} = ${rupees(l.total)}${extra ? `\n   ${extra}` : ''}`;
    })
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
      partyName?: string;
    },
  ) => Promise<boolean>;
  now?: () => Date;
}): ToolDefinition[] {
  const { ports, store } = deps;
  const now = deps.now ?? (() => new Date());

  async function buildDocument(
    ctx: ToolContext,
    input: { party_id: string; lines: z.infer<typeof saleLineSchema>[] },
    kind: 'invoice' | 'quotation' | 'challan',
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
    // A delivery challan carries no tax: it only records goods leaving the shop.
    const isGstFormal = kind === 'challan' ? false : Boolean(business.gstin);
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
      details?: LineDetails;
    }[] = [];
    let total = 0;
    let tax = 0;
    for (const l of input.lines) {
      const details = lineDetailsFromRow(l);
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
        ...(details ? { details } : {}),
      });
      display.push({
        name: item.name,
        qty: String(l.quantity),
        unit,
        rate: money(rate),
        total: calc.taxableAmount,
        details,
      });
    }

    const payload: DocumentPayload = {
      partyId: party.id,
      partyName: party.name,
      partyStateCode: party.stateCode,
      documentType:
        kind === 'quotation'
          ? 'estimate'
          : kind === 'challan'
            ? 'delivery_challan'
            : isGstFormal
              ? 'tax_invoice'
              : 'bill_of_supply',
      series: kind === 'quotation' ? 'EST' : kind === 'challan' ? 'DC' : 'INV',
      isGstFormal,
      lines,
      validityDays,
      total: money(total),
    };

    const title =
      kind === 'quotation'
        ? 'Quotation'
        : kind === 'challan'
          ? 'Delivery challan'
          : 'Sales invoice';
    const preview = [
      `${title} for ${party.name}`,
      '',
      previewLines(display),
      ...(tax > 0 ? ['', `GST: ${rupees(tax)}`] : ['']),
      `Total: ${rupees(total)}`,
      kind === 'quotation'
        ? `Valid for: ${validityDays} days`
        : kind === 'challan'
          ? 'Goods dispatch only (not a bill)'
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

  async function buildPurchase(
    ctx: ToolContext,
    input: {
      party_id: string;
      lines: z.infer<typeof lineSchema>[];
      supplier_invoice_number?: string;
    },
  ): Promise<{ payload: PurchasePayload; preview: string }> {
    const [business, party] = await Promise.all([
      ports.getBusiness(ctx),
      ports.getParty(ctx, input.party_id),
    ]);
    if (!party)
      throw new NeedsInfo(
        'Supplier not found. Use search_parties first and pass its id.',
      );
    if (party.type === 'customer')
      throw new NeedsInfo(
        `${party.name} is a customer, not a supplier. Ask the owner, or add the supplier first.`,
      );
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
      const rate = l.rate ?? num(item.purchasePrice);
      if (!Number.isFinite(rate) || rate <= 0) {
        throw new NeedsInfo(
          `No purchase price saved for ${item.name}. Ask the owner for the rate.`,
        );
      }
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
    const payload: PurchasePayload = {
      partyId: party.id,
      partyName: party.name,
      partyStateCode: party.stateCode,
      isGstFormal,
      lines,
      supplierInvoiceNumber: input.supplier_invoice_number?.trim() || null,
      total: money(total),
    };
    const preview = [
      `Purchase bill from ${party.name}`,
      ...(payload.supplierInvoiceNumber
        ? [`Supplier invoice no: ${payload.supplierInvoiceNumber}`]
        : []),
      '',
      previewLines(display),
      ...(tax > 0 ? ['', `GST: ${rupees(tax)}`] : ['']),
      `Total: ${rupees(total)}`,
      'Stock will increase and the amount becomes payable to the supplier.',
    ].join('\n');
    return { payload, preview };
  }

  async function store_(
    ctx: ToolContext,
    kind:
      | 'create_many'
      | 'replace_document'
      | 'cancel_document'
      | 'create_sale_invoice'
      | 'create_quotation'
      | 'create_party'
      | 'convert_quotation'
      | 'record_payment'
      | 'create_purchase_bill'
      | 'create_item',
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
        lines: z.array(saleLineSchema).min(1).max(MAX_LINES),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        party_id: string;
        lines: z.infer<typeof saleLineSchema>[];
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
        lines: z.array(saleLineSchema).min(1).max(MAX_LINES),
        validity_days: z.number().int().min(1).max(365).optional(),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        party_id: string;
        lines: z.infer<typeof saleLineSchema>[];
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

  const kindOf = (type: string): 'invoice' | 'quotation' | 'challan' | null =>
    type === 'estimate'
      ? 'quotation'
      : type === 'delivery_challan'
        ? 'challan'
        : type === 'tax_invoice' || type === 'bill_of_supply'
          ? 'invoice'
          : null;

  const getDocument: ToolDefinition = {
    name: 'get_document',
    description:
      'Look at one invoice, quotation or challan by its number (for example EST5, INV12): party, status, paid amount and every line with item_id, quantity, unit, rate and any serial_no, batch_no, model_no, mfg_date, exp_date, size. Use it before editing or cancelling a document; pass those details back unchanged when editing.',
    kind: 'read',
    input: z.object({ document_number: z.string().min(1).max(40) }).strict(),
    run: async (ctx, args) => {
      const d = await ports.getDocumentDetail(
        ctx,
        (args as { document_number: string }).document_number.trim(),
      );
      if (!d) throw new NeedsInfo('No document with that number.');
      return {
        number: d.number,
        type: d.type,
        status: d.status,
        party_id: d.partyId,
        party: d.partyName,
        total: rupees(d.total),
        paid: rupees(d.paid),
        valid_days: d.validityDays,
        lines: d.lines.map((l) => ({
          item_id: l.itemId,
          item: l.itemName,
          quantity: l.quantity,
          unit: l.unit,
          rate: l.rate,
          ...lineDetailsToApi(l.details),
        })),
      };
    },
  };

  const editGuard = async (ctx: ToolContext, number: string) => {
    const d = await ports.getDocumentDetail(ctx, number.trim());
    if (!d) throw new NeedsInfo('No document with that number.');
    if (d.status !== 'finalized')
      throw new NeedsInfo(
        `${d.number} is ${d.status}, so it cannot be changed here.`,
      );
    if (num(d.paid) > 0)
      throw new NeedsInfo(
        `${d.number} already has a payment of ${rupees(d.paid)} recorded. Tell the owner to change it in the Billing Baba app.`,
      );
    if (!kindOf(d.type))
      throw new NeedsInfo('This type of document cannot be changed here.');
    return d;
  };

  const proposeEdit: ToolDefinition = {
    name: 'propose_edit_document',
    description:
      'Prepare a CORRECTED version of an existing invoice, quotation or challan. Finalized documents cannot be changed in place (same in the app), so on confirmation a new corrected document is created and the old one is cancelled. Call get_document first, then pass the COMPLETE final list of lines (unchanged lines too), and party_id only if the party changes. Saves NOTHING until the owner confirms. Not possible for documents that already have a payment.',
    kind: 'propose',
    input: z
      .object({
        document_number: z.string().min(1).max(40),
        lines: z.array(saleLineSchema).min(1).max(MAX_LINES),
        party_id: z.string().optional(),
        validity_days: z.number().int().min(1).max(365).optional(),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        document_number: string;
        lines: z.infer<typeof saleLineSchema>[];
        party_id?: string;
        validity_days?: number;
      };
      const old = await editGuard(ctx, a.document_number);
      const partyId = a.party_id ?? old.partyId;
      if (!partyId)
        throw new NeedsInfo('Which party is this for? Ask the owner.');
      const kind = kindOf(old.type) as 'invoice' | 'quotation' | 'challan';
      const { payload, preview } = await buildDocument(
        ctx,
        { party_id: partyId, lines: a.lines },
        kind,
        kind === 'quotation'
          ? (a.validity_days ?? old.validityDays ?? 15)
          : undefined,
      );
      return store_(
        ctx,
        'replace_document',
        {
          oldDocumentId: old.id,
          oldNumber: old.number,
          doc: payload,
        },
        `Correct ${old.number}: a new corrected document replaces it and ${old.number} is cancelled.\n\n${preview}`,
      );
    },
  };

  const proposeCancel: ToolDefinition = {
    name: 'propose_cancel_document',
    description:
      'Prepare cancelling an existing invoice, quotation or challan, for the owner to confirm. Saves NOTHING yet. Not possible for documents that already have a payment.',
    kind: 'propose',
    input: z.object({ document_number: z.string().min(1).max(40) }).strict(),
    run: async (ctx, args) => {
      const old = await editGuard(
        ctx,
        (args as { document_number: string }).document_number,
      );
      return store_(
        ctx,
        'cancel_document',
        { documentId: old.id, number: old.number, partyName: old.partyName },
        `Cancel ${old.number} for ${old.partyName} (${rupees(old.total)})?\nStock and accounts are reversed.`,
      );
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
      // A number that was not clearly given (voice notes) must be asked for again, never guessed.
      if (/^(\d)\1{9}$/.test(digits) || digits === '1234567890')
        throw new NeedsInfo(
          'That number looks like a placeholder, not a real mobile number. Ask the owner to type the 10-digit mobile number.',
        );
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

  const modeLabel = (m: PaymentPayload['mode']) =>
    m === 'upi'
      ? 'UPI'
      : m === 'bank_transfer'
        ? 'Bank transfer'
        : `${m[0]?.toUpperCase()}${m.slice(1)}`;

  const proposePayment: ToolDefinition = {
    name: 'propose_record_payment',
    description:
      "Prepare recording a payment, for the owner to confirm. Saves NOTHING. direction 'received' = money received from a customer (default); 'paid' = money paid to a supplier. Needs party_id, amount and how it was paid (cash, upi, card, cheque or bank_transfer): ask if the owner did not say. It is applied to the party's oldest unpaid invoices (or purchase bills) automatically.",
    kind: 'propose',
    input: z
      .object({
        party_id: z.string(),
        amount: z.number().positive().max(1_000_000_000),
        mode: z.enum(['cash', 'upi', 'card', 'cheque', 'bank_transfer']),
        direction: z.enum(['received', 'paid']).default('received'),
        keep_on_account: z
          .boolean()
          .optional()
          .describe(
            'true ONLY when the owner confirmed the money should be kept as an advance because there is no invoice to settle',
          ),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        party_id: string;
        amount: number;
        mode: PaymentPayload['mode'];
        direction: 'received' | 'paid';
        keep_on_account?: boolean;
      };
      const party = await ports.getParty(ctx, a.party_id);
      if (!party)
        throw new NeedsInfo(
          'Party not found. Use search_parties first and pass its id.',
        );
      const paid = a.direction === 'paid';
      if (paid && party.type === 'customer') {
        throw new NeedsInfo(
          `${party.name} is a customer. To record money received from them use direction received.`,
        );
      }
      if (!paid && party.type === 'supplier') {
        throw new NeedsInfo(
          `${party.name} is a supplier. To record money paid to them use direction paid.`,
        );
      }
      const amount = Math.round(a.amount * 100) / 100;

      // Settle the oldest unpaid invoices (or bills) first, as the app's payment screen does.
      const unpaid = paid
        ? await ports.listUnpaidBills(ctx, party.id)
        : await ports.listUnpaidInvoices(ctx, party.id);
      let remaining = amount;
      const allocations: PaymentPayload['allocations'] = [];
      for (const doc of unpaid) {
        if (remaining <= 0.004) break;
        const take = Math.min(remaining, Number(doc.due));
        allocations.push({
          documentId: doc.id,
          number: doc.number,
          amount: take.toFixed(2),
        });
        remaining = Math.round((remaining - take) * 100) / 100;
      }
      if (allocations.length === 0 && !a.keep_on_account) {
        throw new NeedsInfo(
          `${party.name} has no unpaid ${paid ? 'bills' : 'invoices'}, so this payment would not settle anything. Check recent_documents for an open quotation or an invoice for this party. If there is a quotation, offer to convert it to an invoice first (propose_convert_quotation) and then record the payment against it. If there is nothing at all, ask whether to keep the amount as an advance on account (then call again with keep_on_account true).`,
        );
      }
      const payload: PaymentPayload = {
        direction: a.direction,
        partyId: party.id,
        partyName: party.name,
        amount: amount.toFixed(2),
        mode: a.mode,
        allocations,
      };
      const docWord = paid ? 'bills' : 'invoices';
      const preview = [
        paid ? 'Payment made' : 'Payment received',
        '',
        `${paid ? 'To' : 'From'}: ${party.name}`,
        `Amount: ${rupees(amount)}`,
        `Mode: ${modeLabel(a.mode)}`,
        allocations.length
          ? `Applied to: ${allocations.map((x) => `${x.number} ${rupees(x.amount)}`).join(', ')}`
          : `Applied to: no unpaid ${docWord}, kept on account`,
        ...(remaining > 0.004 && allocations.length
          ? [`Kept on account: ${rupees(remaining)}`]
          : []),
      ].join('\n');
      return store_(ctx, 'record_payment', payload, preview);
    },
  };

  const proposePurchase: ToolDefinition = {
    name: 'propose_purchase_bill',
    description:
      "Prepare a purchase bill (goods bought from a supplier) for the owner to confirm. Saves NOTHING. Needs a supplier party_id and lines. Use the owner's stated rate, otherwise the item's saved purchase price (if none is saved ask for the rate). supplier_invoice_number only if stated.",
    kind: 'propose',
    input: z
      .object({
        party_id: z.string(),
        lines: z.array(lineSchema).min(1).max(MAX_LINES),
        supplier_invoice_number: z.string().max(60).optional(),
      })
      .strict(),
    run: async (ctx, args) => {
      const { payload, preview } = await buildPurchase(ctx, args as never);
      return store_(ctx, 'create_purchase_bill', payload, preview);
    },
  };

  const proposeChallan: ToolDefinition = {
    name: 'propose_delivery_challan',
    description:
      'Prepare a delivery (sales) challan: goods dispatched to a customer without billing yet. Saves NOTHING. No tax or payment is involved; stock is reduced when confirmed.',
    kind: 'propose',
    input: z
      .object({
        party_id: z.string(),
        lines: z.array(saleLineSchema).min(1).max(MAX_LINES),
      })
      .strict(),
    run: async (ctx, args) => {
      const { payload, preview } = await buildDocument(
        ctx,
        args as never,
        'challan',
      );
      return store_(ctx, 'create_sale_invoice', payload, preview);
    },
  };

  const proposeItem: ToolDefinition = {
    name: 'propose_create_item',
    description:
      'Prepare adding a new inventory item, for the owner to confirm. Saves NOTHING. Needs name, unit (kg, piece, litre, box…) and sale_price. Optional, only if the owner states them: purchase_price, tax_rate (GST %), hsn_code (HSN/SAC, 4-8 digits), mrp, barcode, description, reorder_level, opening_quantity.',
    kind: 'propose',
    input: z
      .object({
        name: z.string().min(2).max(120),
        unit: z.string().min(1).max(20),
        sale_price: z.number().min(0).max(100_000_000),
        purchase_price: z.number().min(0).max(100_000_000).optional(),
        tax_rate: z.number().min(0).max(40).optional(),
        reorder_level: z.number().min(0).max(1_000_000).optional(),
        opening_quantity: z.number().min(0).max(1_000_000).optional(),
        hsn_code: z
          .string()
          .regex(/^\d{4,8}$/, 'HSN/SAC code is 4 to 8 digits')
          .optional(),
        mrp: z.number().min(0).max(100_000_000).optional(),
        barcode: z.string().max(60).optional(),
        description: z.string().max(300).optional(),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        hsn_code?: string;
        mrp?: number;
        barcode?: string;
        description?: string;
        name: string;
        unit: string;
        sale_price: number;
        purchase_price?: number;
        tax_rate?: number;
        reorder_level?: number;
        opening_quantity?: number;
      };
      const name = a.name.trim();
      const same = (await ports.searchItems(ctx, name)).find(
        (i) => i.name.toLowerCase() === name.toLowerCase(),
      );
      if (same)
        throw Object.assign(
          new NeedsInfo(`An item named ${same.name} already exists.`),
          { code: 'ALREADY_EXISTS' },
        );
      const payload: ItemPayload = {
        name,
        unit: a.unit.trim().toLowerCase(),
        salePrice: money(a.sale_price),
        purchasePrice: money(a.purchase_price ?? 0),
        taxRate: a.tax_rate !== undefined ? String(a.tax_rate) : null,
        reorderLevel:
          a.reorder_level !== undefined ? String(a.reorder_level) : null,
        openingQuantity:
          a.opening_quantity !== undefined ? String(a.opening_quantity) : null,
        hsnCode: a.hsn_code ?? null,
        mrp: a.mrp !== undefined ? money(a.mrp) : null,
        barcode: a.barcode?.trim() || null,
        description: a.description?.trim() || null,
      };
      const preview = [
        'New item',
        '',
        `Name: ${payload.name}`,
        `Unit: ${payload.unit}`,
        `Sale price: ${rupees(payload.salePrice)}`,
        ...(a.purchase_price !== undefined
          ? [`Purchase price: ${rupees(payload.purchasePrice)}`]
          : []),
        ...(payload.taxRate !== null ? [`GST: ${payload.taxRate}%`] : []),
        ...(payload.hsnCode ? [`HSN/SAC: ${payload.hsnCode}`] : []),
        ...(payload.mrp ? [`MRP: ${rupees(payload.mrp)}`] : []),
        ...(payload.barcode ? [`Barcode: ${payload.barcode}`] : []),
        ...(payload.description ? [`Description: ${payload.description}`] : []),
        ...(payload.reorderLevel !== null
          ? [`Reorder level: ${payload.reorderLevel}`]
          : []),
        ...(payload.openingQuantity !== null
          ? [`Opening stock: ${payload.openingQuantity} ${payload.unit}`]
          : []),
      ].join('\n');
      return store_(ctx, 'create_item', payload, preview);
    },
  };

  const manyItem = z
    .object({
      name: z.string().min(2).max(120),
      unit: z.string().min(1).max(20),
      sale_price: z.number().min(0).max(100_000_000),
      purchase_price: z.number().min(0).max(100_000_000).optional(),
      tax_rate: z.number().min(0).max(40).optional(),
      reorder_level: z.number().min(0).max(1_000_000).optional(),
      opening_quantity: z.number().min(0).max(1_000_000).optional(),
      hsn_code: z
        .string()
        .regex(/^\d{4,8}$/)
        .optional(),
      mrp: z.number().min(0).max(100_000_000).optional(),
    })
    .strict();
  const manyParty = z
    .object({
      name: z.string().min(2).max(120),
      mobile: z.string().min(10).max(16),
      party_type: z.enum(['customer', 'supplier']).default('customer'),
    })
    .strict();

  const proposeMany: ToolDefinition = {
    name: 'propose_create_many',
    description:
      'Prepare adding SEVERAL new parties and/or items at once, for the owner to approve with ONE tap. ALWAYS use this instead of calling propose_create_party / propose_create_item repeatedly when two or more things must be added. Each party needs a real 10-digit mobile; each item needs a unit and sale_price (ask first if a price or number is missing; never guess). Saves NOTHING until the owner confirms.',
    kind: 'propose',
    input: z
      .object({
        parties: z.array(manyParty).max(30).default([]),
        items: z.array(manyItem).max(30).default([]),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        parties: z.infer<typeof manyParty>[];
        items: z.infer<typeof manyItem>[];
      };
      if (a.parties.length + a.items.length === 0)
        throw new NeedsInfo('Nothing to add.');
      const parties: PartyPayload[] = [];
      const items: ItemPayload[] = [];
      const skipped: string[] = [];
      const seenMobile = new Set<string>();
      for (const p of a.parties) {
        const mobile = normalizeIndianMobile(p.mobile);
        if (!mobile.ok)
          throw new NeedsInfo(
            `The mobile number for ${p.name} is not valid. Ask the owner to type the 10-digit number.`,
          );
        const digits = mobile.e164.replace(/^\+91/, '');
        if (/^(\d)\1{9}$/.test(digits) || digits === '1234567890')
          throw new NeedsInfo(
            `The number for ${p.name} looks like a placeholder. Ask the owner to type the real 10-digit number.`,
          );
        if (seenMobile.has(digits))
          throw new NeedsInfo(
            `Two parties have the same mobile number (${digits}). Ask which is right.`,
          );
        seenMobile.add(digits);
        const existing = (await ports.searchParties(ctx, digits)).find((x) =>
          (x.mobile ?? '').endsWith(digits),
        );
        if (existing) {
          skipped.push(`${p.name} (mobile already used by ${existing.name})`);
          continue;
        }
        parties.push({
          name: p.name.trim(),
          mobile: digits,
          partyType: p.party_type,
          gstin: null,
        });
      }
      for (const it of a.items) {
        const name = it.name.trim();
        const same = (await ports.searchItems(ctx, name)).find(
          (i) => i.name.toLowerCase() === name.toLowerCase(),
        );
        if (same) {
          skipped.push(`${same.name} (already in your inventory)`);
          continue;
        }
        items.push({
          name,
          unit: it.unit.trim().toLowerCase(),
          salePrice: money(it.sale_price),
          purchasePrice: money(it.purchase_price ?? 0),
          taxRate: it.tax_rate !== undefined ? String(it.tax_rate) : null,
          reorderLevel:
            it.reorder_level !== undefined ? String(it.reorder_level) : null,
          openingQuantity:
            it.opening_quantity !== undefined
              ? String(it.opening_quantity)
              : null,
          hsnCode: it.hsn_code ?? null,
          mrp: it.mrp !== undefined ? money(it.mrp) : null,
        });
      }
      if (parties.length + items.length === 0)
        throw new NeedsInfo(
          `Everything is already there: ${skipped.join(', ')}. Continue with the owner's request using the existing records.`,
        );
      const lines: string[] = ['Add these to your records:'];
      if (parties.length) {
        lines.push('', `Parties (${parties.length})`);
        parties.forEach((p, i) =>
          lines.push(
            `${i + 1}. ${p.name} - ${p.mobile} (${p.partyType === 'supplier' ? 'Supplier' : 'Customer'})`,
          ),
        );
      }
      if (items.length) {
        lines.push('', `Items (${items.length})`);
        items.forEach((it, i) =>
          lines.push(
            `${i + 1}. ${it.name} - ${it.unit} - sale ${rupees(it.salePrice)}${
              Number(it.purchasePrice) > 0
                ? `, purchase ${rupees(it.purchasePrice)}`
                : ''
            }${it.taxRate !== null ? `, GST ${it.taxRate}%` : ''}${it.hsnCode ? `, HSN ${it.hsnCode}` : ''}`,
          ),
        );
      }
      if (skipped.length)
        lines.push('', `Skipped (already there): ${skipped.join(', ')}`);
      return store_(
        ctx,
        'create_many',
        { parties, items } as never,
        lines.join('\n'),
      );
    },
  };

  const DOC_TYPES = [
    'tax_invoice',
    'bill_of_supply',
    'estimate',
    'delivery_challan',
    'purchase_bill',
  ] as const;
  const PERIODS = [
    'today',
    'yesterday',
    'this_week',
    'last_week',
    'this_month',
    'last_month',
    'this_year',
  ] as const;
  const periodRange = (p: (typeof PERIODS)[number]) => {
    const r = resolveReportPeriod({ period: p, now: now() });
    return { from: r.from.toISOString(), to: r.to.toISOString() };
  };

  const findDocuments: ToolDefinition = {
    name: 'find_documents',
    description:
      'Search invoices, quotations, challans or purchase bills by party, number, type, period, paid status or amount. Use for "kal ke bills", "unpaid invoices", "Sharma ke bills", "INV-120 dikhao".',
    kind: 'read',
    input: z
      .object({
        party_id: z.string().optional(),
        number: z.string().max(40).optional(),
        type: z.enum(DOC_TYPES).optional(),
        period: z.enum(PERIODS).optional(),
        status: z.enum(['paid', 'unpaid', 'any']).default('any'),
        min_amount: z.number().min(0).optional(),
        max_amount: z.number().min(0).optional(),
        limit: z.number().int().min(1).max(15).default(8),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        party_id?: string;
        number?: string;
        type?: string;
        period?: (typeof PERIODS)[number];
        status: 'paid' | 'unpaid' | 'any';
        min_amount?: number;
        max_amount?: number;
        limit: number;
      };
      const range = a.period ? periodRange(a.period) : {};
      const rows = await ports.searchDocuments(ctx, {
        partyId: a.party_id,
        number: a.number,
        type: a.type,
        from: (range as { from?: string }).from,
        to: (range as { to?: string }).to,
        limit: a.limit,
      });
      const filtered = rows
        .filter((r) => {
          const due = Number(r.total) - Number(r.paid);
          if (a.status === 'paid' && due > 0.004) return false;
          if (a.status === 'unpaid' && due <= 0.004) return false;
          if (a.min_amount !== undefined && Number(r.total) < a.min_amount)
            return false;
          if (a.max_amount !== undefined && Number(r.total) > a.max_amount)
            return false;
          return true;
        })
        .slice(0, a.limit);
      return {
        count: filtered.length,
        documents: filtered.map((r) => ({
          number: r.number,
          type: r.type.replace(/_/g, ' '),
          party: r.partyName,
          date: r.date,
          total: rupees(r.total),
          paid: rupees(r.paid),
          due: rupees(Number(r.total) - Number(r.paid)),
        })),
        note: 'At most the latest matches are shown.',
      };
    },
  };

  const countDocs: ToolDefinition = {
    name: 'count_documents',
    description:
      'How many invoices, quotations, challans or purchase bills were created in a period. Use for "pichle hafte kitni quotations banayi".',
    kind: 'read',
    input: z
      .object({
        type: z.enum(DOC_TYPES),
        period: z.enum(PERIODS).default('this_month'),
      })
      .strict(),
    run: async (ctx, args) => {
      const a = args as {
        type: (typeof DOC_TYPES)[number];
        period: (typeof PERIODS)[number];
      };
      const range = periodRange(a.period);
      const count = await ports.countDocuments(ctx, { type: a.type, ...range });
      return {
        type: a.type.replace(/_/g, ' '),
        period: a.period.replace(/_/g, ' '),
        count,
      };
    },
  };

  const sendPdf: ToolDefinition = {
    name: 'send_document_pdf',
    description:
      'Send the PDF of an existing invoice, quotation, challan or purchase bill (PB…) to the OWNER on WhatsApp. Pass the document number such as INV-124, EST-5 or PB4. This only sends a file the owner already owns.',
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
        partyName: pick.partyName,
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
    proposeMany,
    getDocument,
    proposeEdit,
    proposeCancel,
    proposeParty,
    proposeConvert,
    proposePayment,
    proposePurchase,
    proposeChallan,
    proposeItem,
    findDocuments,
    countDocs,
    partyBalance,
    recentDocuments,
    sendPdf,
  ];
}
