import { AppError } from '../../../shared/errors/app-error';
import { rupees } from '../tools/format';
import type { BrandingPorts } from './branding';
import type { SharePorts } from './sharing';
import type {
  CancelDocumentPayload,
  CommercePorts,
  ConvertPayload,
  DocumentPayload,
  DriveDeletePayload,
  ItemPayload,
  PartyPayload,
  PaymentPayload,
  PendingAction,
  PendingActionStore,
  PurchasePayload,
  ReplaceDocumentPayload,
} from './types';

const MODE_LABEL: Record<PaymentPayload['mode'], string> = {
  cash: 'Cash',
  upi: 'UPI',
  card: 'Card',
  cheque: 'Cheque',
  bank_transfer: 'Bank transfer',
};

/** What the Drive delete confirmation needs from Billing Baba Drive. */
export interface DriveRemover {
  /** Moves the file to Trash; null when it is not there. */
  trashFile(
    scope: { accountId: string; businessId: string },
    fileId: string,
  ): Promise<{ title: string; fileSize: number } | null>;
}

export type Decision = 'confirm' | 'edit' | 'cancel';

const CONFIRM = new Set([
  '1',
  'yes',
  'y',
  'confirm',
  'confirmed',
  'haan',
  'han',
  'ha',
  'ok',
  'okay',
  'kar do',
  'kardo',
  'theek hai',
  'sahi hai',
  'sahi',
]);
const EDIT = new Set(['2', 'edit', 'change', 'badlo', 'badal do']);
const CANCEL = new Set([
  '3',
  'cancel',
  'no',
  'n',
  'nahi',
  'nahin',
  'mat karo',
  'rehne do',
  'cancel kar do',
]);

export function parseDecision(text: string): Decision | null {
  const t = text
    .trim()
    .toLowerCase()
    .replace(/[.!]+$/g, '');
  if (CONFIRM.has(t)) return 'confirm';
  if (EDIT.has(t)) return 'edit';
  if (CANCEL.has(t)) return 'cancel';
  return null;
}

export type ConfirmResult =
  | {
      kind: 'done';
      reply: string;
      /** Invoices that this payment settled: their PDFs are re-sent with the paid status. */
      settled?: {
        id: string;
        number: string;
        type: string;
        partyName: string;
      }[];
      /** A new party or item was added: the owner's earlier request may still be waiting for it. */
      continues?: boolean;
      document?: {
        id: string;
        number: string;
        label: string;
        type: string;
        total: string;
        partyName: string;
      };
    }
  | { kind: 'cancelled'; reply: string }
  | { kind: 'edit'; reply: string }
  | { kind: 'failed'; reply: string }
  | { kind: 'already_handled'; reply: string };

/**
 * Turns the owner's answer to a preview into the real action. This is the only
 * place that writes to the books for the assistant, and it only runs for an
 * action the owner has just seen, once (claim is atomic).
 */
export class ConfirmationService {
  constructor(
    private readonly store: PendingActionStore,
    private readonly ports: CommercePorts,
    private readonly now: () => Date = () => new Date(),
    private readonly drive?: DriveRemover,
    private readonly branding?: BrandingPorts,
    private readonly share?: SharePorts,
    private readonly businessName: () => string = () => 'our business',
  ) {}

  /** The action waiting for this number, if any. */
  pending(phoneE164: string): Promise<PendingAction | null> {
    return this.store.findLatestPending(phoneE164, this.now());
  }

  /** Returns null when there is nothing to confirm or the text is not a decision. */
  async handle(phoneE164: string, text: string): Promise<ConfirmResult | null> {
    const decision = parseDecision(text);
    if (!decision) return null;
    const action = await this.pending(phoneE164);
    if (!action) return null;

    if (decision === 'cancel') {
      await this.store.cancel(action.id);
      return { kind: 'cancelled', reply: 'Cancelled. Nothing was saved.' };
    }
    if (decision === 'edit') {
      await this.store.cancel(action.id);
      return {
        kind: 'edit',
        reply:
          'Okay, nothing was saved. Tell me what to change (for example the quantity, rate or party) and I will prepare it again.',
      };
    }

    // Double taps and retried messages: only the first one executes.
    if (!(await this.store.claim(action.id))) {
      return {
        kind: 'already_handled',
        reply: 'That one is already being processed.',
      };
    }
    const ctx = {
      accountId: action.accountId,
      businessId: action.businessId,
      role: 'owner' as const,
      phoneE164,
    };
    try {
      switch (action.kind) {
        case 'create_party': {
          const p = action.payload as PartyPayload;
          const created = await this.ports.createParty(ctx, p);
          await this.store.complete(action.id, { id: created.id });
          return {
            kind: 'done',
            reply: `✅ Party added: ${created.name} (${p.mobile}).`,
            continues: true,
          };
        }
        case 'create_sale_invoice':
        case 'create_quotation': {
          const d = action.payload as DocumentPayload;
          const created = await this.ports.createDocument(ctx, d);
          await this.store.complete(action.id, {
            id: created.id,
            number: created.number,
          });
          const label =
            d.documentType === 'estimate'
              ? 'Quotation'
              : d.documentType === 'delivery_challan'
                ? 'Delivery challan'
                : 'Invoice';
          const tail =
            d.documentType === 'estimate'
              ? `Valid for ${d.validityDays ?? 15} days.`
              : d.documentType === 'delivery_challan'
                ? 'Goods dispatch recorded; stock reduced.'
                : 'Payment: not recorded (unpaid).';
          return {
            kind: 'done',
            reply: `✅ ${label} ${created.number} created for ${d.partyName}.\nTotal: ${rupees(created.total)}\n${tail}`,
            document: {
              id: created.id,
              number: created.number,
              label,
              type: d.documentType,
              total: created.total,
              partyName: d.partyName,
            },
          };
        }
        case 'record_payment': {
          const pay = action.payload as PaymentPayload;
          const created = await this.ports.recordPayment(ctx, pay);
          await this.store.complete(action.id, { id: created.id });
          const paid = pay.direction === 'paid';
          const applied = pay.allocations.length
            ? `Applied to ${pay.allocations.map((a) => a.number).join(', ')}.`
            : 'Kept on account.';
          const settled: {
            id: string;
            number: string;
            type: string;
            partyName: string;
          }[] = [];
          if (!paid) {
            for (const a of pay.allocations) {
              const found = await this.ports
                .findDocument(ctx, a.number)
                .catch(() => []);
              const hit = found.find((f) => f.id === a.documentId);
              if (hit)
                settled.push({
                  id: hit.id,
                  number: hit.number,
                  type: hit.type,
                  partyName: pay.partyName,
                });
            }
          }
          return {
            kind: 'done',
            settled,
            reply: paid
              ? `✅ Payment of ${rupees(pay.amount)} made to ${pay.partyName} (${MODE_LABEL[pay.mode]}).\n${applied}`
              : `✅ Payment of ${rupees(pay.amount)} recorded from ${pay.partyName} (${MODE_LABEL[pay.mode]}).\n${applied}`,
          };
        }
        case 'create_purchase_bill': {
          const b = action.payload as PurchasePayload;
          const created = await this.ports.createPurchaseBill(ctx, b);
          await this.store.complete(action.id, {
            id: created.id,
            number: created.number,
          });
          return {
            kind: 'done',
            reply: `✅ Purchase bill ${created.number} created from ${b.partyName}.\nTotal: ${rupees(created.total)}\nStock updated; the amount is payable to the supplier.`,
            document: {
              id: created.id,
              number: created.number,
              label: 'Purchase bill',
              type: 'purchase_bill',
              total: created.total,
              partyName: b.partyName,
            },
          };
        }
        case 'create_item': {
          const it = action.payload as ItemPayload;
          const created = await this.ports.createItem(ctx, it);
          await this.store.complete(action.id, { id: created.id });
          return {
            kind: 'done',
            reply: `✅ Item added: ${created.name} (${it.unit}, ${rupees(it.salePrice)}).`,
            continues: true,
          };
        }
        case 'delete_drive_file': {
          const d = action.payload as DriveDeletePayload;
          const removed = this.drive
            ? await this.drive.trashFile(ctx, d.fileId)
            : null;
          if (!removed) {
            await this.store.complete(action.id, { deleted: false });
            return {
              kind: 'failed',
              reply: 'That file was not found (it may already be deleted).',
            };
          }
          await this.store.complete(action.id, { deleted: true });
          return {
            kind: 'done',
            reply: `🗑️ Moved "${removed.title}" to Trash in your Drive.`,
          };
        }
        case 'replace_document': {
          const r = action.payload as ReplaceDocumentPayload;
          // Create the corrected one first: if that fails the original stays untouched.
          const created = await this.ports.createDocument(ctx, r.doc);
          let note = `${r.oldNumber} is cancelled.`;
          try {
            await this.ports.cancelDocument(ctx, r.oldDocumentId);
          } catch {
            note = `I could not cancel ${r.oldNumber} automatically: please cancel it in the Billing Baba app so only ${created.number} remains.`;
          }
          await this.store.complete(action.id, {
            id: created.id,
            number: created.number,
          });
          const label =
            r.doc.documentType === 'estimate'
              ? 'Quotation'
              : r.doc.documentType === 'delivery_challan'
                ? 'Delivery challan'
                : 'Invoice';
          return {
            kind: 'done',
            reply: `✅ ${label} corrected: ${created.number} created for ${r.doc.partyName} (total ${rupees(created.total)}).\n${note}`,
            document: {
              id: created.id,
              number: created.number,
              label,
              type: r.doc.documentType,
              total: created.total,
              partyName: r.doc.partyName,
            },
          };
        }
        case 'create_many': {
          const m = action.payload as import('./types').CreateManyPayload;
          const addedNames: string[] = [];
          const failed: string[] = [];
          let parties = 0;
          let items = 0;
          const why = (e: unknown) =>
            (e instanceof Error ? e.message : 'failed').slice(0, 80);
          for (const p of m.parties) {
            try {
              await this.ports.createParty(ctx, p);
              parties += 1;
              addedNames.push(p.name);
            } catch (e) {
              failed.push(`${p.name}: ${why(e)}`);
            }
          }
          for (const it of m.items) {
            try {
              await this.ports.createItem(ctx, it);
              items += 1;
              addedNames.push(it.name);
            } catch (e) {
              failed.push(`${it.name}: ${why(e)}`);
            }
          }
          if (addedNames.length === 0) {
            await this.store.fail(action.id, failed.join('; '));
            return {
              kind: 'failed',
              reply: `I could not add them: ${failed.join('; ')}. Nothing was saved.`,
            };
          }
          await this.store.complete(action.id, { parties, items });
          const counts = [
            parties ? `${parties} ${parties === 1 ? 'party' : 'parties'}` : '',
            items ? `${items} ${items === 1 ? 'item' : 'items'}` : '',
          ]
            .filter(Boolean)
            .join(' and ');
          return {
            kind: 'done',
            continues: true,
            reply: `✅ Added ${counts}: ${addedNames.join(', ')}.${failed.length ? `\n⚠️ Not added: ${failed.join('; ')}` : ''}`,
          };
        }
        case 'update_invoice_template': {
          const u = action.payload as import('./types').UpdateTemplatePayload;
          if (!this.branding) throw new Error('Templates are not available');
          await this.branding.applyTemplate(ctx, u.change);
          await this.store.complete(action.id, { updated: true });
          // Show the result: the latest document, rebuilt with the new look.
          const settled: {
            id: string;
            number: string;
            type: string;
            partyName: string;
          }[] = [];
          try {
            const latest = (
              await this.ports.searchDocuments(ctx, { limit: 1 })
            )[0];
            if (latest) {
              const found = (
                await this.ports.findDocument(ctx, latest.number)
              ).find((f) => f.number === latest.number);
              if (found)
                settled.push({
                  id: found.id,
                  number: found.number,
                  type: found.type,
                  partyName: found.partyName,
                });
            }
          } catch {
            /* the change is saved either way */
          }
          return {
            kind: 'done',
            settled,
            reply: `✅ Invoice look updated:\n${u.summary.map((x) => `- ${x}`).join('\n')}\nThis applies to all your invoices, quotations and challans, in the app too.${settled.length ? `\nHere is ${settled[0]?.number} with the new look.` : ''}`,
          };
        }
        case 'send_to_party': {
          const t = action.payload as import('./sharing').ShareTarget;
          if (!this.share) throw new Error('Sending is not available');
          const r = await this.share.send(ctx, t, this.businessName());
          if (!r.ok) {
            await this.store.fail(action.id, r.reason ?? 'not sent');
            return {
              kind: 'failed',
              reply: `I could not send ${t.number} to ${t.partyName}: ${(r.reason ?? 'WhatsApp did not accept it').slice(0, 200)}\nSay "send PDF ${t.number}" and I will send it to you to forward.`,
            };
          }
          await this.store.complete(action.id, { sent: true });
          return {
            kind: 'done',
            reply: `✅ ${t.number} was sent to ${t.partyName} on WhatsApp.`,
          };
        }
        case 'cancel_document': {
          const c = action.payload as CancelDocumentPayload;
          await this.ports.cancelDocument(ctx, c.documentId);
          await this.store.complete(action.id, { cancelled: true });
          return {
            kind: 'done',
            reply: `✅ ${c.number} for ${c.partyName} is cancelled.`,
          };
        }
        case 'convert_quotation': {
          const c = action.payload as ConvertPayload;
          const created = await this.ports.convertQuotation(ctx, c);
          await this.store.complete(action.id, {
            id: created.id,
            number: created.number,
          });
          return {
            kind: 'done',
            continues: true,
            reply: `✅ Quotation ${c.number} converted to invoice ${created.number} for ${c.partyName}.\nTotal: ${rupees(created.total)}\nPayment: not recorded (unpaid).`,
            document: {
              id: created.id,
              number: created.number,
              label: 'Invoice',
              type: c.targetType,
              total: created.total,
              partyName: c.partyName,
            },
          };
        }
      }
    } catch (error) {
      const message =
        error instanceof AppError || error instanceof Error
          ? error.message
          : 'unknown error';
      await this.store.fail(action.id, message);
      return {
        kind: 'failed',
        reply: `I could not create it: ${message.slice(0, 160)}. Nothing was saved. Please try again or create it in the Billing Baba app.`,
      };
    }
    return null;
  }
}
