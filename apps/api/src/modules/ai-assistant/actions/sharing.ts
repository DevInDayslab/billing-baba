import type { AppConfig } from '../../../config/app_config';
import { GeneratedDocumentService } from '../../generated-documents/generated-document.service';
import { InvoiceShareService } from '../../invoice-share/invoice-share.service';
import { PurchaseDocumentService } from '../../purchases/purchase-document.service';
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
      if (t.kind === 'sales') {
        // The same flow as the app's "Send on WhatsApp" button (preview image, link, template fallback).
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
      // Purchase bill to the supplier: a normal WhatsApp file (works while the supplier's chat window is open).
      if (
        !config.twilioAccountSid ||
        !config.twilioAuthToken ||
        !config.twilioPhoneNumber
      )
        return { ok: false, reason: 'WhatsApp sending is not configured' };
      const pdf = await new GeneratedDocumentService({ config }).ensure(
        ctx.businessId,
        ctx.accountId,
        {
          documentKind: 'purchase_pdf',
          sourceType: 'purchase_document',
          sourceId: t.id,
        },
      );
      if (!pdf.download_url)
        return { ok: false, reason: 'The PDF could not be prepared' };
      const sid = await sendMediaMessage(
        {
          accountSid: config.twilioAccountSid,
          authToken: config.twilioAuthToken,
        },
        {
          from: config.twilioPhoneNumber,
          to: `+91${(t.partyMobile ?? '').replace(/\D/g, '').slice(-10)}`,
          mediaUrl: namedFileLink(
            config,
            pdf.download_url,
            documentFileName('purchase_bill', t.number, t.partyName),
          ),
          body: `Purchase bill ${t.number} from ${businessName}`,
        },
      );
      return sid
        ? { ok: true }
        : {
            ok: false,
            reason:
              'WhatsApp only lets us message someone who recently wrote to this number. Forward the PDF to them yourself.',
          };
    },
  };
}
