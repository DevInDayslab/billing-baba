import type { AppConfig } from '../../../config/app_config';
import { getDb } from '../../../db/client';
import { resolveStorageProvider } from '../../../providers/storage';
import { ItemService } from '../../inventory/item.service';
import { InvoiceArtifactService } from '../../invoice-artifacts/invoice-artifact.service';
import { InvoiceShareService } from '../../invoice-share/invoice-share.service';
import { PurchaseDocumentService } from '../../purchases/purchase-document.service';
import { PurchasePdfService } from '../../purchases/purchase-pdf.service';
import { documentFileName, namedFileLink } from '../../whatsapp/file-names';
import { sendMediaMessage } from '../../whatsapp/twilio-api';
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
};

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
        } as never)
        .catch(() => null);
      const hit = res?.data.find(
        (d: { document_number: string | null }) =>
          (d.document_number ?? '').toLowerCase() === number.toLowerCase(),
      ) as
        | {
            id: string;
            document_number: string | null;
            party_id: string | null;
            status: string;
            total_amount: string | number;
          }
        | undefined;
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
      };
    },

    async send(ctx, t, businessName) {
      const creds =
        config.twilioAccountSid && config.twilioAuthToken
          ? {
              accountSid: config.twilioAccountSid,
              authToken: config.twilioAuthToken,
            }
          : null;
      const digits = (t.partyMobile ?? '').replace(/\D/g, '').slice(-10);
      if (!creds || !config.twilioPhoneNumber || digits.length !== 10)
        return { ok: false, reason: 'WhatsApp sending is not configured' };

      // The PDF itself, rebuilt now so it shows the current status and look.
      let url: string | null = null;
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
      }
      if (!url) return { ok: false, reason: 'The PDF could not be prepared' };

      const label = DOC_WORD[t.type] ?? 'Document';
      const sid = await sendMediaMessage(creds, {
        from: config.twilioPhoneNumber,
        to: `+91${digits}`,
        mediaUrl: await namedFileLink(
          config,
          url,
          documentFileName(t.type, t.number, t.partyName),
        ),
        body: `${label} ${t.number} from ${businessName}`,
      });
      if (sid) return { ok: true };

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
      return {
        ok: false,
        reason:
          'WhatsApp only lets us message someone who recently wrote to this number. Forward the PDF to them yourself.',
      };
    },
  };
}

const DOC_WORD: Record<string, string> = {
  estimate: 'Quotation',
  delivery_challan: 'Delivery challan',
  tax_invoice: 'Invoice',
  bill_of_supply: 'Invoice',
  purchase_bill: 'Purchase bill',
};
