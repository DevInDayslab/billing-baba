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
};

export type DocumentPayload = {
  partyId: string | null;
  partyName: string;
  partyStateCode: string | null;
  documentType: 'tax_invoice' | 'bill_of_supply' | 'estimate';
  /** Same series the app uses: INV for invoices, EST for quotations. */
  series: 'INV' | 'EST';
  isGstFormal: boolean;
  lines: DocLine[];
  validityDays?: number;
  total: string;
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
  partyId: string;
  partyName: string;
  amount: string;
  mode: 'cash' | 'upi' | 'card' | 'cheque' | 'bank_transfer';
  /** Oldest unpaid invoices first, up to the amount. The rest stays on account. */
  allocations: { documentId: string; number: string; amount: string }[];
};

export type ActionKind =
  | 'create_party'
  | 'create_sale_invoice'
  | 'create_quotation'
  | 'convert_quotation'
  | 'record_payment';

export type ActionPayload =
  | PartyPayload
  | DocumentPayload
  | ConvertPayload
  | PaymentPayload;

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
