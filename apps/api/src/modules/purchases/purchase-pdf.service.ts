import { randomUUID } from 'node:crypto';
import { and, eq } from 'drizzle-orm';
import type { AppConfig } from '../../config/app_config';
import type { Database } from '../../db/client';
import { parties } from '../../db/schema';
import { businesses } from '../../db/schema/business/tables';
import { businessSettings } from '../../db/schema/settings/tables';
import { mediaAssets } from '../../db/schema/storage/tables';
import type { StorageProvider } from '../../providers/storage';
import { parsePrintPrefs } from '../generated-documents/generated-document.pdf-generator';
import { parseAppPrintSettings } from '../invoice-artifacts/app-template.renderer';
import { loadBillItemExtras } from '../invoice-artifacts/bill-item-extras';
import { isBillingBabaTemplate } from '../invoice-artifacts/billingbaba-templates.renderer';
import { STATE_NAMES } from '../invoice-artifacts/commercial-template.renderer';
import {
  InvoiceDocumentPdfRenderer,
  parseInvoiceTemplateId,
} from '../invoice-artifacts/invoice-document.pdf-renderer';
import { buildStoragePath } from '../storage/storage-path.builder';
import { PurchaseDocumentService } from './purchase-document.service';

const formatDate = (iso: string) =>
  new Date(iso).toLocaleDateString('en-IN', {
    timeZone: 'Asia/Kolkata',
    day: 'numeric',
    month: 'short',
    year: 'numeric',
  });

/**
 * Purchase bill PDF for WhatsApp. The app builds purchase PDFs on the device, so the server had none:
 * this renders the same look as invoices (title "Purchase Bill", the supplier in the "Bill to" block)
 * and returns a short-lived download link.
 */
export class PurchasePdfService {
  constructor(
    private readonly deps: {
      config: AppConfig;
      db: Database;
      provider: StorageProvider;
      itemName: (
        businessId: string,
        accountId: string,
        itemId: string,
      ) => Promise<string>;
    },
  ) {}

  async render(
    businessId: string,
    accountId: string,
    purchaseId: string,
  ): Promise<{ buffer: Buffer; fileName: string }> {
    const { db, provider } = this.deps;
    const purchases = new PurchaseDocumentService();
    const doc = await purchases.getDocument(businessId, accountId, purchaseId);
    const lines = await purchases.listLines(businessId, accountId, purchaseId);

    const [company] = await db
      .select()
      .from(businesses)
      .where(eq(businesses.id, businessId))
      .limit(1);
    if (!company) throw new Error('Business not found');
    const [supplier] = await db
      .select()
      .from(parties)
      .where(
        and(eq(parties.id, doc.party_id), eq(parties.businessId, businessId)),
      )
      .limit(1);
    const [settings] = await db
      .select({ prefs: businessSettings.clientPreferences })
      .from(businessSettings)
      .where(eq(businessSettings.businessId, businessId))
      .limit(1);

    let logoSrc: string | null = null;
    if (company.logoMediaAssetId) {
      try {
        const [asset] = await db
          .select()
          .from(mediaAssets)
          .where(eq(mediaAssets.id, company.logoMediaAssetId))
          .limit(1);
        if (asset?.status === 'ready') {
          const obj = await provider.getObject(asset.storageKey);
          logoSrc = `data:${asset.mimeType};base64,${obj.body.toString('base64')}`;
        }
      } catch {
        /* the PDF is fine without a logo */
      }
    }

    let signatureSrc: string | null = null;
    if (company.signatureMediaAssetId) {
      try {
        const [asset] = await db
          .select()
          .from(mediaAssets)
          .where(eq(mediaAssets.id, company.signatureMediaAssetId))
          .limit(1);
        if (asset?.status === 'ready') {
          const obj = await provider.getObject(asset.storageKey);
          signatureSrc = `data:${asset.mimeType};base64,${obj.body.toString('base64')}`;
        }
      } catch {
        /* no signature image */
      }
    }

    const number = doc.document_number ?? `PB-${doc.id.slice(0, 8)}`;
    const total = Number.parseFloat(doc.total_amount);
    const paid = Number.parseFloat(doc.paid_amount ?? '0');
    const due = Math.max(0, total - paid).toFixed(2);
    const named = await Promise.all(
      lines.map(async (l) => ({
        itemName: await this.deps
          .itemName(businessId, accountId, l.item_id)
          .catch(() => 'Item'),
        quantity: l.quantity,
        unit: l.unit,
        unitPrice: l.unit_price,
        lineTotal: l.line_total,
        taxAmount: String(
          Number.parseFloat(l.cgst_amount) +
            Number.parseFloat(l.sgst_amount) +
            Number.parseFloat(l.igst_amount),
        ),
        discountAmount: l.discount_amount,
      })),
    );
    const templateId = parseInvoiceTemplateId(
      (
        (settings?.prefs as Record<string, unknown> | null)?.invoice_template as
          | { id?: unknown }
          | undefined
      )?.id,
    );
    const extras = isBillingBabaTemplate(templateId)
      ? await loadBillItemExtras(
          db,
          businessId,
          lines.map((l) => l.item_id),
          templateId === 'photoQuotation'
            ? async (assetId) => {
                try {
                  const [asset] = await db
                    .select()
                    .from(mediaAssets)
                    .where(
                      and(
                        eq(mediaAssets.id, assetId),
                        eq(mediaAssets.businessId, businessId),
                      ),
                    )
                    .limit(1);
                  if (asset?.status !== 'ready') return null;
                  const obj = await provider.getObject(asset.storageKey);
                  return `data:${asset.mimeType};base64,${obj.body.toString('base64')}`;
                } catch {
                  return null;
                }
              }
            : undefined,
        )
      : new Map<string, never>();
    const buffer = await new InvoiceDocumentPdfRenderer().render({
      documentTitle: 'Purchase Bill',
      signatureSrc,
      templateId,
      commercial: {
        title: 'PURCHASE BILL',
        numberLabel: 'Bill No',
        partyHeading: 'Supplier',
        emptyPartyLabel: 'Supplier',
        isGst: Boolean(doc.is_gst_formal),
        footerNote: null,
        watermark: null,
        status: String(doc.status),
        company: {
          name: company.name,
          address: company.address,
          state: STATE_NAMES[company.stateCode ?? ''] ?? null,
          pincode: company.pincode ?? null,
          gstin: company.gstin,
          phone: company.phone,
          email: company.email ?? null,
          logoSrc,
          signatureSrc,
        },
        documentNumber: number,
        supplierInvoiceNumber: doc.supplier_invoice_number,
        date: doc.document_date,
        dueDate: doc.due_date,
        party: supplier
          ? {
              name: supplier.name,
              gstin: supplier.gstin ?? null,
              state: STATE_NAMES[supplier.stateCode ?? ''] ?? null,
              phone: supplier.mobile ?? null,
              email: supplier.email ?? null,
            }
          : null,
        lines: lines.map((l, i) => ({
          name: named[i]?.itemName ?? 'Item',
          hsn: extras.get(l.item_id)?.hsn ?? null,
          code: extras.get(l.item_id)?.code,
          mrp: extras.get(l.item_id)?.mrp,
          imageSrc: extras.get(l.item_id)?.imageSrc,
          cgst: l.cgst_amount,
          sgst: l.sgst_amount,
          igst: l.igst_amount,
          quantity: l.quantity,
          unit: l.unit,
          rate: l.unit_price,
          discount: l.discount_amount,
          taxRate: String(Number.parseFloat(l.tax_rate) || 0),
          amount: l.line_total,
        })),
        subtotal: doc.subtotal,
        discountTotal: doc.discount_total,
        cgst: String(
          lines.reduce(
            (n, l) => n + (Number.parseFloat(l.cgst_amount) || 0),
            0,
          ),
        ),
        sgst: String(
          lines.reduce(
            (n, l) => n + (Number.parseFloat(l.sgst_amount) || 0),
            0,
          ),
        ),
        igst: String(
          lines.reduce(
            (n, l) => n + (Number.parseFloat(l.igst_amount) || 0),
            0,
          ),
        ),
        total: doc.total_amount,
        notes: doc.notes,
      },
      partyHeading: 'Supplier',
      appPrint: parseAppPrintSettings(
        (settings?.prefs ?? null) as Record<string, unknown> | null,
      ),
      invoiceDateIso: doc.document_date,
      print: parsePrintPrefs(
        (settings?.prefs ?? null) as Record<string, unknown> | null,
      ),
      companyName: company.name,
      companyAddress: company.address,
      companyPhone: company.phone,
      companyEmail: company.email ?? null,
      companyGstin: company.gstin,
      logoSrc,
      invoiceNumber: number,
      invoiceDate: formatDate(doc.document_date),
      paymentStatus:
        paid <= 0 ? 'unpaid' : paid + 0.004 >= total ? 'paid' : 'partial',
      customerName: supplier?.name ?? null,
      customerPhone: supplier?.mobile ?? null,
      customerEmail: supplier?.email ?? null,
      customerGstin: supplier?.gstin ?? null,
      lines: named,
      subtotal: doc.subtotal,
      discountTotal: doc.discount_total,
      taxAmount: doc.tax_amount,
      totalAmount: doc.total_amount,
      paidAmount: String(paid),
      dueAmount: due,
      notes: doc.supplier_invoice_number
        ? `Supplier invoice no: ${doc.supplier_invoice_number}${doc.notes ? `\n${doc.notes}` : ''}`
        : doc.notes,
      loyalty: null,
      qrDataUrl: null,
      qrAmount: null,
      qrUpiId: null,
      qrMerchant: null,
    });
    return { buffer, fileName: `Purchase Bill ${number}.pdf` };
  }

  /** Renders, stores under a temporary key and returns a short-lived signed link. */
  async downloadLink(
    businessId: string,
    accountId: string,
    purchaseId: string,
  ): Promise<{ url: string; fileName: string; key: string }> {
    const { provider, config } = this.deps;
    const { buffer, fileName } = await this.render(
      businessId,
      accountId,
      purchaseId,
    );
    const key = buildStoragePath({
      environment: config.environment,
      businessId,
      purpose: 'derivatives',
      assetId: randomUUID(),
      mimeType: 'application/pdf',
      ownerType: 'purchase-pdf',
    });
    await provider.putObject({
      key,
      body: buffer,
      mimeType: 'application/pdf',
    });
    const link = await provider.createDownloadUrl({
      key,
      expiresInSeconds: 3600,
    });
    return { url: link.url, fileName, key };
  }
}
