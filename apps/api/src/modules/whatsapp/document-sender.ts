import type { AppConfig } from '../../config/app_config';
import { getDb } from '../../db/client';
import { resolveStorageProvider } from '../../providers/storage';
import { ItemService } from '../inventory/item.service';
import { InvoiceArtifactService } from '../invoice-artifacts/invoice-artifact.service';
import { PurchasePdfService } from '../purchases/purchase-pdf.service';
import { documentFileName, namedFileLink } from './file-names';
import { sendMediaMessage, type TwilioCreds } from './twilio-api';

export type OutgoingDocument = {
  businessId: string;
  accountId: string;
  id: string;
  type: string;
  number: string;
  caption: string;
  /** For the file name ("Quotation EST5 - Veer Singh.pdf"). */
  partyName?: string;
  /** Rebuild the PDF first (after a payment the stored one shows the old status). */
  fresh?: boolean;
};

/** Sends a document's PDF to a WhatsApp number. Resolves true when WhatsApp accepted it. */
export type DocumentSender = (
  phoneE164: string,
  doc: OutgoingDocument,
) => Promise<boolean>;

/**
 * Reuses the app's own PDF (same file the desktop app shares): the existing
 * artifact service builds or fetches it and returns a short-lived signed link,
 * which Twilio delivers as a WhatsApp document.
 */
export function createDocumentSender(
  config: AppConfig,
  options?: {
    resolvePdf?: (
      doc: OutgoingDocument,
    ) => Promise<{ download_url: string; file_name: string }>;
    sendMedia?: typeof sendMediaMessage;
  },
): DocumentSender {
  const creds: TwilioCreds | null =
    config.twilioAccountSid && config.twilioAuthToken
      ? {
          accountSid: config.twilioAccountSid,
          authToken: config.twilioAuthToken,
        }
      : null;
  const resolvePdf =
    options?.resolvePdf ??
    (async (doc: OutgoingDocument) => {
      if (doc.type === 'purchase_bill') {
        const made = await purchasePdf().downloadLink(
          doc.businessId,
          doc.accountId,
          doc.id,
        );
        return { download_url: made.url, file_name: made.fileName };
      }
      const artifacts = new InvoiceArtifactService({ config });
      if (doc.fresh) {
        const made = await artifacts.ensurePdf(
          doc.businessId,
          doc.accountId,
          doc.id,
          doc.type,
          true,
        );
        return {
          download_url: made.download_url as string,
          file_name: made.file_name,
        };
      }
      return artifacts.resolveCanonicalPdfDownload(
        doc.businessId,
        doc.accountId,
        doc.id,
        doc.type,
      );
    });
  const sendMedia = options?.sendMedia ?? sendMediaMessage;
  const purchasePdf = () => {
    const db = getDb();
    const provider = resolveStorageProvider(config);
    if (!db || !provider) throw new Error('Storage is not configured');
    return new PurchasePdfService({
      config,
      db,
      provider,
      itemName: async (b, a, id) =>
        ((await new ItemService().getItem(b, a, id)) as { name: string }).name,
    });
  };

  return async (phoneE164, doc) => {
    if (!creds || !config.twilioPhoneNumber) return false;
    try {
      const pdf = await resolvePdf(doc);
      const sid = await sendMedia(creds, {
        from: config.twilioPhoneNumber,
        to: phoneE164,
        mediaUrl: await namedFileLink(
          config,
          pdf.download_url,
          documentFileName(doc.type, doc.number, doc.partyName ?? ''),
        ),
        body: doc.caption,
      });
      return sid !== null;
    } catch {
      return false;
    }
  };
}
