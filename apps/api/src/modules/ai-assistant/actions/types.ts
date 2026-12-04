import type { LineDetails } from '../../../shared/documents/line-details';
import type { ToolContext } from '../tool-registry';

export type PartyPayload = {
  name: string;
  mobile: string;
  partyType: 'customer' | 'supplier';
  gstin?: string | null;
};

export type DocLine = {
  itemId: string;
  itemName: string;
  quantity: string;
  unit: string;
  unitPrice: string;
  taxRate: string;
  /** Serial, batch, model, mfg/exp date, size (sales documents only). */
  details?: LineDetails;
};

export type DocumentPayload = {
  partyId: string | null;
  partyName: string;
  partyStateCode: string | null;
  documentType:
    | 'tax_invoice'
    | 'bill_of_supply'
    | 'estimate'
    | 'delivery_challan';
  /** Same series the app uses: INV for invoices, EST for quotations. */
  series: 'INV' | 'EST' | 'DC';
  isGstFormal: boolean;
  lines: DocLine[];
  validityDays?: number;
  total: string;
};

export type PurchasePayload = {
  partyId: string;
  partyName: string;
  partyStateCode: string | null;
  isGstFormal: boolean;
  /** unitPrice is the PURCHASE rate. */
  lines: DocLine[];
  supplierInvoiceNumber?: string | null;
  total: string;
};

export type ItemPayload = {
  name: string;
  unit: string;
  salePrice: string;
  purchasePrice: string;
  taxRate?: string | null;
  reorderLevel?: string | null;
  openingQuantity?: string | null;
  hsnCode?: string | null;
  mrp?: string | null;
  barcode?: string | null;
  description?: string | null;
};

export type ConvertPayload = {
  documentId: string;
  number: string;
  partyName: string;
  targetType: 'tax_invoice' | 'bill_of_supply';
  isGstFormal: boolean;
  total: string;
};

export type PaymentPayload = {
  /** received = from a customer, paid = to a supplier. Defaults to received. */
  direction?: 'received' | 'paid';
  partyId: string;
  partyName: string;
  amount: string;
  mode: 'cash' | 'upi' | 'card' | 'cheque' | 'bank_transfer';
  /** Oldest unpaid invoices (or purchase bills when paying a supplier) first, up to the amount. The rest stays on account. */
  allocations: { documentId: string; number: string; amount: string }[];
};

export type DriveDeletePayload = {
  fileId: string;
  title: string;
  fileSize: number;
};

/** Finalized documents cannot be changed in the app either: an edit replaces the document. */
export type ReplaceDocumentPayload = {
  oldDocumentId: string;
  oldNumber: string;
  doc: DocumentPayload;
};

export type CancelDocumentPayload = {
  documentId: string;
  number: string;
  partyName: string;
};

export type DocumentDetail = {
  id: string;
  number: string;
  type: string;
  status: string;
  partyId: string | null;
  partyName: string;
  total: string;
  paid: string;
  validityDays: number | null;
  lines: {
    itemId: string;
    itemName: string;
    quantity: string;
    unit: string;
    rate: string;
    details?: LineDetails;
  }[];
};

export type UpdateTemplatePayload = {
  change: import('./branding').TemplateChange;
  summary: string[];
};

export type SendToPartyPayload = import('./sharing').ShareTarget;

/** Several new parties and items approved with one tap. */
export type CreateManyPayload = {
  parties: PartyPayload[];
  items: ItemPayload[];
};

export type ActionKind =
  | 'create_many'
  | 'update_invoice_template'
  | 'send_to_party'
  | 'replace_document'
  | 'cancel_document'
  | 'delete_drive_file'
  | 'create_party'
  | 'create_sale_invoice'
  | 'create_quotation'
  | 'convert_quotation'
  | 'record_payment'
  | 'create_purchase_bill'
  | 'create_item';

export type ActionPayload =
  | PartyPayload
  | DocumentPayload
  | ConvertPayload
  | PaymentPayload
  | PurchasePayload
  | ItemPayload
  | DriveDeletePayload
  | ReplaceDocumentPayload
  | CancelDocumentPayload
  | UpdateTemplatePayload
  | SendToPartyPayload
  | CreateManyPayload;

export type PendingAction = {
  id: string;
  phoneE164: string;
  accountId: string;
  businessId: string;
  kind: ActionKind;
  payload: ActionPayload;
  previewText: string;
  status: 'pending' | 'executing' | 'done' | 'cancelled' | 'expired' | 'failed';
  result?: Record<string, unknown> | null;
  expiresAt: Date;
};

export interface PendingActionStore {
  /** Cancels any earlier pending action for the phone and stores this one. */
  create(
    input: Omit<PendingAction, 'id' | 'status' | 'result'>,
  ): Promise<PendingAction>;
  /** The newest pending, unexpired action for the phone. */
  findLatestPending(
    phoneE164: string,
    now: Date,
  ): Promise<PendingAction | null>;
  /** Moves pending → executing; false if someone else already did (double tap). */
  claim(id: string): Promise<boolean>;
  complete(id: string, result: Record<string, unknown>): Promise<void>;
  fail(id: string, error: string): Promise<void>;
  cancel(id: string): Promise<void>;
}

export type PartyHit = {
  id: string;
  name: string;
  mobile: string | null;
  stateCode: string | null;
  type: string;
};
export type ItemHit = {
  id: string;
  name: string;
  unit: string;
  salePrice: string;
  purchasePrice: string;
  taxRate: string;
  stock: string | null;
};

/** The real business operations behind the tools (adapters around the existing services). */
export interface CommercePorts {
  searchParties(ctx: ToolContext, query: string): Promise<PartyHit[]>;
  searchItems(ctx: ToolContext, query: string): Promise<ItemHit[]>;
  getBusiness(
    ctx: ToolContext,
  ): Promise<{ name: string; gstin: string | null; stateCode: string | null }>;
  getParty(ctx: ToolContext, partyId: string): Promise<PartyHit | null>;
  getItem(ctx: ToolContext, itemId: string): Promise<ItemHit | null>;
  findQuotation(
    ctx: ToolContext,
    numberOrQuery: string,
  ): Promise<
    {
      id: string;
      number: string;
      partyName: string;
      partyStateCode: string | null;
      status: string;
      total: string;
    }[]
  >;
  /** What a party owes (receivable) or is owed (payable) right now. */
  getPartyBalance(
    ctx: ToolContext,
    partyId: string,
  ): Promise<{ balance: string; kind: 'receivable' | 'payable' | 'settled' }>;
  /** The party's latest finalized documents, newest first. */
  listPartyDocuments(
    ctx: ToolContext,
    partyId: string,
    limit: number,
  ): Promise<
    {
      number: string;
      type: string;
      date: string;
      total: string;
      paid: string;
    }[]
  >;
  /** Finalized purchase bills of a supplier that still have money due, oldest first. */
  listUnpaidBills(
    ctx: ToolContext,
    partyId: string,
  ): Promise<{ id: string; number: string; due: string }[]>;
  createPurchaseBill(
    ctx: ToolContext,
    bill: PurchasePayload,
  ): Promise<{ id: string; number: string; total: string }>;
  createItem(
    ctx: ToolContext,
    item: ItemPayload,
  ): Promise<{ id: string; name: string }>;
  /** Sales documents (or purchase bills) matching the filters, newest first. */
  searchDocuments(
    ctx: ToolContext,
    filter: DocumentFilter,
  ): Promise<
    {
      number: string;
      type: string;
      partyName: string;
      date: string;
      total: string;
      paid: string;
    }[]
  >;
  countDocuments(
    ctx: ToolContext,
    filter: { type: string; from: string; to: string },
  ): Promise<number>;
  /** Finalized invoices of a party that still have money due, oldest first. */
  listUnpaidInvoices(
    ctx: ToolContext,
    partyId: string,
  ): Promise<{ id: string; number: string; due: string }[]>;
  recordPayment(
    ctx: ToolContext,
    payment: PaymentPayload,
  ): Promise<{ id: string }>;
  /** Any sales document (invoice, quotation, challan…) by its number. */
  findDocument(
    ctx: ToolContext,
    number: string,
  ): Promise<
    {
      id: string;
      number: string;
      type: string;
      partyName: string;
      total: string;
    }[]
  >;
  /** One sales document with its lines, by number (any status). */
  getDocumentDetail(
    ctx: ToolContext,
    number: string,
  ): Promise<DocumentDetail | null>;
  /** Cancels a finalized sales document (stock and ledger are reversed by the app's own rules). */
  cancelDocument(ctx: ToolContext, documentId: string): Promise<void>;
  /** A recent document for the same party and total (duplicate hint). */
  findRecentSimilar(
    ctx: ToolContext,
    input: { partyId: string | null; total: string; type: string },
  ): Promise<{ number: string } | null>;
  createParty(
    ctx: ToolContext,
    party: PartyPayload,
  ): Promise<{ id: string; name: string }>;
  createDocument(
    ctx: ToolContext,
    doc: DocumentPayload,
  ): Promise<{ id: string; number: string; total: string }>;
  convertQuotation(
    ctx: ToolContext,
    conv: ConvertPayload,
  ): Promise<{ id: string; number: string; total: string }>;
}

export type DocumentFilter = {
  partyId?: string;
  number?: string;
  /** e.g. tax_invoice, bill_of_supply, estimate, delivery_challan, purchase_bill */
  type?: string;
  from?: string;
  to?: string;
  limit: number;
};
