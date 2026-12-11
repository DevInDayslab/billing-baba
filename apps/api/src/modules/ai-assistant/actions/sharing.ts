import { eq } from 'drizzle-orm';
import type { AppConfig } from '../../../config/app_config';
import { getDb } from '../../../db/client';
import { businesses } from '../../../db/schema/business/tables';
import { formatInrAmount } from '../../../notifications';
import { resolveStorageProvider } from '../../../providers/storage';
import { ItemService } from '../../inventory/item.service';
import { InvoiceArtifactService } from '../../invoice-artifacts/invoice-artifact.service';
import { InvoiceShareService } from '../../invoice-share/invoice-share.service';
import { PurchaseDocumentService } from '../../purchases/purchase-document.service';
import { PurchasePdfService } from '../../purchases/purchase-pdf.service';
import {
  dlPath,
  documentFileName,
  namedFileLink,
} from '../../whatsapp/file-names';
import { createStorageShortLink } from '../../whatsapp/short-links';
import {
  awaitMessageOutcome,
  sendContentTemplate,
  sendMediaMessage,
} from '../../whatsapp/twilio-api';
import type { ToolContext } from '../tool-registry';
import type { CommercePorts } from './types';

export type ShareTarget = {
  kind: 'sales' | 'purchase';
  id: string;
  type: string;
  number: string;
  status: string;
  partyName: string;
  partyMobile: string | null;
  total: string;
  /** Bill date (ISO), for the purchase bill template. */
  date?: string;
};

/** How long the "View Bill" button in the template message keeps working. */
const TEMPLATE_LINK_TTL_MS = 30 * 24 * 60 * 60_000;

export interface SharePorts {
  find(ctx: ToolContext, number: string): Promise<ShareTarget | null>;
  /** Sends the document to its party on WhatsApp. */
  send(
    ctx: ToolContext,
    target: ShareTarget,
    businessName: string,
  ): Promise<{ ok: boolean; reason?: string }>;
}

export function createSharePorts(
  config: AppConfig,
  commerce: CommercePorts,
): SharePorts {
  return {
    async find(ctx, number) {
      const sales = await commerce.getDocumentDetail(ctx, number);
      if (sales) {
        const party = sales.partyId
          ? await commerce.getParty(ctx, sales.partyId)
          : null;
        return {
          kind: 'sales',
          id: sales.id,
          type: sales.type,
          number: sales.number,
          status: sales.status,
          partyName: sales.partyName,
          partyMobile: party?.mobile ?? null,
          total: sales.total,
        };
      }
      const res = await new PurchaseDocumentService()
        .listDocuments(ctx.businessId, ctx.accountId, {
          page: 1,
          limit: 10,
          q: number,
          document_type: 'purchase_bill',
        } as never)
        .catch(() => null);
      type PurchaseHit = {
        id: string;
        document_type: string;
        document_number: string | null;
        party_id: string | null;
        status: string;
        total_amount: string | number;
        document_date?: string;
      };
      // Only purchase bills: the purchase PDF is always titled "Purchase Bill", and an
      // order or return can share the bill's number.
      const hit = ((res?.data ?? []) as PurchaseHit[]).find(
        (d) =>
          d.document_type === 'purchase_bill' &&
          (d.document_number ?? '').toLowerCase() === number.toLowerCase(),
      );
      if (!hit?.party_id) return null;
      const party = await commerce.getParty(ctx, hit.party_id);
      return {
        kind: 'purchase',
        id: hit.id,
        type: 'purchase_bill',
        number: hit.document_number ?? number,
        status: hit.status,
        partyName: party?.name ?? 'Supplier',
        partyMobile: party?.mobile ?? null,
        total: String(hit.total_amount),
        date: hit.document_date,
      };
    },

    async send(ctx, t, fallbackBusinessName) {
      const creds =
        config.twilioAccountSid && config.twilioAuthToken
          ? {
              accountSid: config.twilioAccountSid,
              authToken: config.twilioAuthToken,
            }
          : null;
      const digits = (t.partyMobile ?? '').replace(/\D/g, '').slice(-10);
      if (!creds || !config.twilioPhoneNumber)
        return { ok: false, reason: 'WhatsApp sending is not configured' };
      if (digits.length !== 10)
        return {
          ok: false,
          reason: `${t.partyName}'s mobile number is not a valid 10-digit number`,
        };
      const from = config.twilioPhoneNumber;
      const to = `+91${digits}`;
      const businessName =
        (await businessNameOf(ctx.businessId)) ?? fallbackBusinessName;

      // The PDF itself, rebuilt now so it shows the current status and look.
      let url: string | null = null;
      let storageKey: string | null = null;
      if (t.kind === 'sales') {
        const made = await new InvoiceArtifactService({ config }).ensurePdf(
          ctx.businessId,
          ctx.accountId,
          t.id,
          t.type,
          true,
        );
        url = made.download_url ?? null;
      } else {
        const db = getDb();
        const provider = resolveStorageProvider(config);
        if (!db || !provider)
          return { ok: false, reason: 'Storage is not configured' };
        const made = await new PurchasePdfService({
          config,
          db,
          provider,
          itemName: async (b, a, id) =>
            ((await new ItemService().getItem(b, a, id)) as { name: string })
              .name,
        }).downloadLink(ctx.businessId, ctx.accountId, t.id);
        url = made.url;
        storageKey = made.key;
      }
      if (!url) return { ok: false, reason: 'The PDF could not be prepared' };

      const label = DOC_WORD[t.type] ?? 'Document';
      const fileName = documentFileName(t.type, t.number, t.partyName);
      const sid = await sendMediaMessage(creds, {
        from,
        to,
        mediaUrl: await namedFileLink(config, url, fileName),
        body: `${label} ${t.number} from ${businessName}`,
      });
      // Twilio accepts the file first and reports a closed 24-hour window a moment later.
      if (sid && (await awaitMessageOutcome(creds, sid)).state !== 'failed')
        return { ok: true };

      // WhatsApp only allows a plain file within 24 hours of the person's last message.
      // For customers the app's own template message (with a link) still works.
      if (t.kind === 'sales') {
        const r = await new InvoiceShareService(config).notifySaleInvoice(
          ctx.businessId,
          t.id,
          ctx.accountId,
          undefined,
          true,
        );
        return r.notified
          ? { ok: true }
          : {
              ok: false,
              reason: r.error?.message ?? 'WhatsApp did not accept it',
            };
      }
      // Suppliers get the approved purchase bill template, whose button opens the PDF.
      const contentSid = config.twilioContentSidPurchaseBillNotification;
      if (contentSid && storageKey && t.type === 'purchase_bill' && t.date) {
        const token = await createStorageShortLink(
          storageKey,
          TEMPLATE_LINK_TTL_MS,
        );
        const templateSid = await sendContentTemplate(creds, {
          from,
          to,
          contentSid,
          variables: purchaseBillTemplateVariables({
            supplierName: t.partyName,
            businessName,
            number: t.number,
            date: t.date,
            total: t.total,
            linkPath: dlPath(token, fileName),
          }),
        });
        if (!templateSid)
          return { ok: false, reason: 'WhatsApp did not accept the message' };
        const outcome = await awaitMessageOutcome(creds, templateSid);
        if (outcome.state !== 'failed') return { ok: true };
        return {
          ok: false,
          reason: `WhatsApp could not deliver it${outcome.errorCode ? ` (error ${outcome.errorCode})` : ''}. The number may not be on WhatsApp.`,
        };
      }
      return {
        ok: false,
        reason:
          'WhatsApp only lets us message someone who recently wrote to this number. Forward the PDF to them yourself.',
      };
    },
  };
}

async function businessNameOf(businessId: string): Promise<string | null> {
  const db = getDb();
  if (!db) return null;
  try {
    const [row] = await db
      .select({ name: businesses.name })
      .from(businesses)
      .where(eq(businesses.id, businessId))
      .limit(1);
    return row?.name?.trim() || null;
  } catch {
    return null;
  }
}

/**
 * WhatsApp rejects template values that are empty or hold new lines, tabs or more than
 * four spaces in a row.
 */
export function templateValue(s: string, fallback: string): string {
  const v = s
    .replace(/[\r\n\t]+/g, ' ')
    .replace(/ {2,}/g, ' ')
    .trim();
  return (v || fallback).slice(0, 200);
}

/** Variables of the approved purchase_bill_notification template. */
export function purchaseBillTemplateVariables(input: {
  supplierName: string;
  businessName: string;
  number: string;
  date: string;
  total: string;
  linkPath: string;
}): Record<string, string> {
  return {
    '1': templateValue(input.supplierName, 'Supplier'),
    '2': templateValue(input.businessName, 'Your customer'),
    '3': templateValue(input.number, '-'),
    '4': templateValue(formatBillDate(input.date), '-'),
    '5': templateValue(formatInrAmount(input.total), '0'),
    '6': input.linkPath,
  };
}

/** "10 Dec 2026" */
export function formatBillDate(iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return iso;
  return d.toLocaleDateString('en-GB', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    timeZone: 'Asia/Kolkata',
  });
}

const DOC_WORD: Record<string, string> = {
  estimate: 'Quotation',
  delivery_challan: 'Delivery challan',
  tax_invoice: 'Invoice',
  bill_of_supply: 'Invoice',
  purchase_bill: 'Purchase bill',
};
