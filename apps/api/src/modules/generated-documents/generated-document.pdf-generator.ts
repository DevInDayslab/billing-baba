import { and, eq } from 'drizzle-orm';
import PDFDocument from 'pdfkit';
import type { AppConfig } from '../../config/app_config';
import type { Database } from '../../db/client';
import { businesses, parties, payments } from '../../db/schema';
import { businessSettings } from '../../db/schema/settings/tables';
import { formatLineDetails } from '../../shared/documents/line-details';
import { AppError } from '../../shared/errors/app-error';
import {
  type AppPrintSettings,
  parseAppPrintSettings,
  SERVER_DEFAULT_PRINT,
} from '../invoice-artifacts/app-template.renderer';
import { loadBillItemExtras } from '../invoice-artifacts/bill-item-extras';
import { isBillingBabaTemplate } from '../invoice-artifacts/billingbaba-templates.renderer';
import {
  type CommercialData,
  STATE_NAMES,
} from '../invoice-artifacts/commercial-template.renderer';
import {
  DEFAULT_PRINT_PREFS,
  type InvoiceDocumentModel,
  InvoiceDocumentPdfRenderer,
  type InvoicePrintPrefs,
  type InvoiceTemplateId,
  parseInvoiceTemplateId,
} from '../invoice-artifacts/invoice-document.pdf-renderer';
import { PaymentQrService } from '../invoice-artifacts/payment-qr.service';
import { InvoiceShareRepository } from '../invoice-share/invoice-share.repository';
import {
  dueAmount,
  formatDisplayDate,
  paymentStatusFromAmounts,
} from '../invoice-share/invoice-share.utils';
import { generatedKindForSalesDocumentType } from '../notifications/notification-media.service';
import { MediaAssetRepository } from '../storage/storage.repository';
import { StorageService } from '../storage/storage.service';
import type {
  GeneratedDocumentKind,
  GeneratedDocumentSourceType,
} from './generated-document.constants';

export type GeneratedDocumentPdfGeneratorDeps = {
  db: Database;
  config?: AppConfig;
  invoiceShareRepository?: InvoiceShareRepository;
  storage?: StorageService;
  mediaAssets?: MediaAssetRepository;
  paymentQr?: PaymentQrService;
  invoiceDocumentRenderer?: InvoiceDocumentPdfRenderer;
};

function defaultFileName(kind: GeneratedDocumentKind, label: string): string {
  const safe = label.replace(/[^\w.-]+/g, '_').slice(0, 80);
  return `${kind.replace('_pdf', '')}-${safe || 'document'}.pdf`;
}

/** Plain layout for payment receipts only. Sale invoices use InvoiceDocumentPdfRenderer. */
async function renderSimplePdf(
  title: string,
  sections: Array<{ heading?: string; lines: string[] }>,
): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({ margin: 48, size: 'A4' });
    const chunks: Buffer[] = [];
    doc.on('data', (chunk: Buffer) => chunks.push(chunk));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    doc.on('error', reject);

    doc.fontSize(18).text(title, { align: 'center' });
    doc.moveDown();

    for (const section of sections) {
      if (section.heading) {
        doc.fontSize(12).text(section.heading, { underline: true });
        doc.moveDown(0.5);
      }
      doc.fontSize(10);
      for (const line of section.lines) {
        doc.text(line);
      }
      doc.moveDown();
    }

    doc.end();
  });
}

export class GeneratedDocumentPdfGenerator {
  private readonly db: Database;
  private readonly invoiceShare: InvoiceShareRepository;
  private readonly storage: StorageService | null;
  private readonly mediaAssets: MediaAssetRepository;
  private readonly paymentQr: PaymentQrService;
  private readonly invoiceDocumentRenderer: InvoiceDocumentPdfRenderer;

  constructor(deps: GeneratedDocumentPdfGeneratorDeps) {
    this.db = deps.db;
    this.invoiceShare =
      deps.invoiceShareRepository ?? new InvoiceShareRepository(deps.db);
    this.mediaAssets = deps.mediaAssets ?? new MediaAssetRepository(deps.db);
    this.storage =
      deps.storage ??
      (deps.config ? new StorageService({ config: deps.config }) : null);
    this.paymentQr = deps.paymentQr ?? new PaymentQrService();
    this.invoiceDocumentRenderer =
      deps.invoiceDocumentRenderer ?? new InvoiceDocumentPdfRenderer();
  }

  resolveKindForSalesDocument(
    documentType: string,
  ): GeneratedDocumentKind | null {
    return generatedKindForSalesDocumentType(documentType);
  }

  defaultFileNameFor(
    kind: GeneratedDocumentKind,
    sourceType: GeneratedDocumentSourceType,
    sourceId: string,
    label?: string,
  ): string {
    return defaultFileName(
      kind,
      label ?? `${sourceType}-${sourceId.slice(0, 8)}`,
    );
  }

  async generate(
    businessId: string,
    documentKind: GeneratedDocumentKind,
    sourceType: GeneratedDocumentSourceType,
    sourceId: string,
  ): Promise<{ buffer: Buffer; fileName: string }> {
    switch (sourceType) {
      case 'sale_document':
        return this.generateSaleDocumentPdf(businessId, sourceId, documentKind);
      case 'payment':
        if (documentKind !== 'receipt_pdf') {
          throw new AppError(
            'VALIDATION_ERROR',
            'Payment sources only support receipt_pdf',
            400,
          );
        }
        return this.generateReceiptPdf(businessId, sourceId);
      default:
        throw new AppError(
          'PDF_GENERATION_UNSUPPORTED',
          `Server PDF generation is not supported for ${sourceType}`,
          422,
        );
    }
  }

  private async generateSaleDocumentPdf(
    businessId: string,
    invoiceId: string,
    documentKind: GeneratedDocumentKind,
  ): Promise<{ buffer: Buffer; fileName: string }> {
    const document = await this.invoiceShare.findSalesDocument(
      businessId,
      invoiceId,
    );
    if (!document) {
      throw new AppError('NOT_FOUND', 'Sales document not found', 404);
    }

    const expectedKind = this.resolveKindForSalesDocument(
      document.documentType,
    );
    if (!expectedKind || expectedKind !== documentKind) {
      throw new AppError(
        'VALIDATION_ERROR',
        'document_kind does not match sales document type',
        400,
      );
    }

    const company = await this.invoiceShare.findBusiness(businessId);
    if (!company) {
      throw new AppError('NOT_FOUND', 'Company not found', 404);
    }

    const party = document.partyId
      ? await this.invoiceShare.findParty(businessId, document.partyId)
      : null;

    const [lines, paidAmount, loyalty] = await Promise.all([
      this.invoiceShare.listLinesWithItems(businessId, invoiceId),
      this.invoiceShare.getPaidAmount(businessId, invoiceId),
      this.invoiceShare.getLoyaltyForSale(
        businessId,
        invoiceId,
        document.partyId,
      ),
    ]);

    const docNumber =
      document.documentNumber ??
      `${document.documentSeries}-${document.id.slice(0, 8)}`;
    const balance = dueAmount(document.totalAmount, paidAmount);
    const paymentStatus = paymentStatusFromAmounts(
      document.totalAmount,
      paidAmount,
    );

    const logoSrc = await this.loadLogoDataUrl(
      businessId,
      company.logoMediaAssetId,
    );

    let qrDataUrl: string | null = null;
    let qrAmount: string | null = null;
    let qrUpiId: string | null = null;
    let qrMerchant: string | null = null;
    if (company.upiId?.trim() && Number.parseFloat(balance) > 0) {
      const qr = await this.paymentQr.generate({
        upiId: company.upiId,
        companyName: company.name,
        dueAmount: balance,
        invoiceNumber: docNumber,
      });
      if (qr) {
        qrDataUrl = qr.dataUrl;
        qrAmount = qr.amount;
        qrUpiId = qr.upiId;
        qrMerchant = qr.merchant;
      }
    }

    const templateId = await this.loadTemplateId(businessId);
    const commercial = await this.buildCommercial({
      businessId,
      company,
      party,
      document,
      lines,
      docNumber,
    });
    if (isBillingBabaTemplate(templateId)) {
      const extras = await loadBillItemExtras(
        this.db,
        businessId,
        lines.map((l) => l.itemId),
        templateId === 'photoQuotation'
          ? (assetId) => this.loadLogoDataUrl(businessId, assetId)
          : undefined,
      );
      commercial.lines = commercial.lines.map((line, i) => {
        const e = extras.get(lines[i]?.itemId ?? '');
        return { ...line, code: e?.code, mrp: e?.mrp, imageSrc: e?.imageSrc };
      });
      // Only invoices are paid against; not quotations, orders or challans.
      if (
        ['tax_invoice', 'bill_of_supply', 'normal_invoice', 'pos'].includes(
          document.documentType,
        )
      ) {
        commercial.paidAmount = paidAmount;
        commercial.dueAmount = balance;
      }
    }

    const model: InvoiceDocumentModel = {
      documentTitle: documentTitleFor(document.documentType),
      print: await this.loadPrintPrefs(businessId),
      appPrint: await this.loadAppPrint(businessId),
      invoiceDateIso: String(document.documentDate),
      signatureSrc: await this.loadLogoDataUrl(
        businessId,
        company.signatureMediaAssetId ?? null,
      ),
      templateId,
      commercial,
      companyName: company.name,
      companyAddress: company.address,
      companyPhone: company.phone,
      companyEmail: company.email ?? null,
      companyGstin: company.gstin,
      logoSrc,
      invoiceNumber: docNumber,
      invoiceDate: formatDisplayDate(document.documentDate),
      paymentStatus,
      customerName: party?.name ?? null,
      customerPhone: party?.mobile ?? null,
      customerEmail: party?.email ?? null,
      customerGstin: party?.gstin ?? null,
      lines: lines.map((line) => {
        const tax =
          Number.parseFloat(line.cgstAmount) +
          Number.parseFloat(line.sgstAmount) +
          Number.parseFloat(line.igstAmount);
        return {
          itemName: line.itemName,
          details: formatLineDetails(line),
          quantity: line.quantity,
          unit: line.unit,
          unitPrice: line.unitPrice,
          lineTotal: line.lineTotal,
          taxAmount: String(tax),
          discountAmount: line.discountAmount,
        };
      }),
      subtotal: document.subtotal,
      discountTotal: document.discountTotal,
      taxAmount: document.taxAmount,
      totalAmount: document.totalAmount,
      paidAmount,
      dueAmount: balance,
      notes: document.notes,
      loyalty: loyalty
        ? {
            earnedPoints: loyalty.earned_points,
            redeemedPoints: loyalty.redeemed_points,
          }
        : null,
      qrDataUrl,
      qrAmount,
      qrUpiId,
      qrMerchant,
    };

    const buffer = await this.invoiceDocumentRenderer.render(model);

    return {
      buffer,
      fileName: defaultFileName(documentKind, docNumber),
    };
  }

  /** Which template the owner picked (default: standard). */
  private async loadTemplateId(businessId: string): Promise<InvoiceTemplateId> {
    try {
      const [row] = await this.db
        .select({ prefs: businessSettings.clientPreferences })
        .from(businessSettings)
        .where(
          and(
            eq(businessSettings.businessId, businessId),
            eq(businessSettings.isDeleted, false),
          ),
        )
        .limit(1);
      const id = (row?.prefs as Record<string, unknown> | null)
        ?.invoice_template as { id?: unknown } | undefined;
      return parseInvoiceTemplateId(id?.id);
    } catch {
      return 'standard';
    }
  }

  /** The owner's print settings from the app (regular A4 or thermal receipt, toggles, terms, sizes). */
  private async loadAppPrint(businessId: string): Promise<AppPrintSettings> {
    try {
      const [row] = await this.db
        .select({ prefs: businessSettings.clientPreferences })
        .from(businessSettings)
        .where(
          and(
            eq(businessSettings.businessId, businessId),
            eq(businessSettings.isDeleted, false),
          ),
        )
        .limit(1);
      return parseAppPrintSettings(row?.prefs ?? null);
    } catch {
      return SERVER_DEFAULT_PRINT;
    }
  }

  /** The same toggles and terms the owner set in the app (Settings > Print), synced to the server. */
  private async loadPrintPrefs(businessId: string): Promise<InvoicePrintPrefs> {
    try {
      const [row] = await this.db
        .select({ prefs: businessSettings.clientPreferences })
        .from(businessSettings)
        .where(
          and(
            eq(businessSettings.businessId, businessId),
            eq(businessSettings.isDeleted, false),
          ),
        )
        .limit(1);
      return parsePrintPrefs(row?.prefs ?? null);
    } catch {
      return DEFAULT_PRINT_PREFS;
    }
  }

  private async buildCommercial(input: {
    businessId: string;
    company: NonNullable<
      Awaited<ReturnType<InvoiceShareRepository['findBusiness']>>
    >;
    party: Awaited<ReturnType<InvoiceShareRepository['findParty']>>;
    document: NonNullable<
      Awaited<ReturnType<InvoiceShareRepository['findSalesDocument']>>
    >;
    lines: Awaited<ReturnType<InvoiceShareRepository['listLinesWithItems']>>;
    docNumber: string;
  }): Promise<CommercialData> {
    const { company, party, document, lines } = input;
    const sum = (pick: (l: (typeof lines)[number]) => string) =>
      String(lines.reduce((n, l) => n + (Number.parseFloat(pick(l)) || 0), 0));
    const type = document.documentType;
    const cfg =
      type === 'estimate'
        ? {
            title: 'QUOTATION',
            label: 'Quotation No',
            heading: 'Bill To',
            note: 'This is a quotation and not a tax invoice. Prices and availability are subject to change.',
          }
        : type === 'delivery_challan'
          ? {
              title: 'DELIVERY CHALLAN',
              label: 'Challan No',
              heading: 'Ship To',
              note: null,
            }
          : type === 'bill_of_supply'
            ? {
                title: 'BILL OF SUPPLY',
                label: 'Invoice No',
                heading: 'Bill To',
                note: null,
              }
            : {
                title: 'TAX INVOICE',
                label: 'Invoice No',
                heading: 'Bill To',
                note: null,
              };
    const status = String(document.status);
    return {
      title: cfg.title,
      numberLabel: cfg.label,
      partyHeading: cfg.heading,
      emptyPartyLabel: 'Walk-in Customer',
      isGst: Boolean(document.isGstFormal),
      footerNote: cfg.note,
      watermark:
        status === 'draft'
          ? 'DRAFT'
          : status === 'cancelled'
            ? 'CANCELLED'
            : status === 'converted'
              ? 'CONVERTED'
              : null,
      status,
      company: {
        name: company.name,
        address: company.address,
        state: STATE_NAMES[company.stateCode ?? ''] ?? null,
        pincode: company.pincode ?? null,
        gstin: company.gstin,
        phone: company.phone,
        email: company.email ?? null,
        logoSrc: await this.loadLogoDataUrl(
          input.businessId,
          company.logoMediaAssetId,
        ),
        signatureSrc: await this.loadLogoDataUrl(
          input.businessId,
          company.signatureMediaAssetId ?? null,
        ),
      },
      documentNumber: input.docNumber,
      supplierInvoiceNumber: null,
      date: String(document.documentDate),
      dueDate: null,
      party: party
        ? {
            name: party.name,
            gstin: party.gstin ?? null,
            state: STATE_NAMES[party.stateCode ?? ''] ?? null,
            phone: party.mobile ?? null,
            email: party.email ?? null,
          }
        : null,
      lines: lines.map((l) => ({
        name: l.itemName,
        details: formatLineDetails(l),
        hsn: l.hsnCode ?? null,
        quantity: l.quantity,
        unit: l.unit,
        rate: l.unitPrice,
        discount: l.discountAmount,
        taxRate: String(Number.parseFloat(l.taxRate) || 0),
        amount: l.lineTotal,
        cgst: l.cgstAmount,
        sgst: l.sgstAmount,
        igst: l.igstAmount,
      })),
      subtotal: document.subtotal,
      discountTotal: document.discountTotal,
      cgst: sum((l) => l.cgstAmount),
      sgst: sum((l) => l.sgstAmount),
      igst: sum((l) => l.igstAmount),
      total: document.totalAmount,
      notes: document.notes ?? null,
    };
  }

  private async loadLogoDataUrl(
    businessId: string,
    logoMediaAssetId: string | null,
  ): Promise<string | null> {
    if (!this.storage || !logoMediaAssetId) return null;
    try {
      const asset = await this.mediaAssets.findById(
        businessId,
        logoMediaAssetId,
      );
      if (!asset?.storageKey || asset.status !== 'ready') return null;
      const buffer = await this.storage.getObjectBufferByKey(asset.storageKey);
      const mime = asset.mimeType || 'image/png';
      return `data:${mime};base64,${buffer.toString('base64')}`;
    } catch {
      return null;
    }
  }

  private async generateReceiptPdf(
    businessId: string,
    paymentId: string,
  ): Promise<{ buffer: Buffer; fileName: string }> {
    const [payment] = await this.db
      .select()
      .from(payments)
      .where(
        and(
          eq(payments.id, paymentId),
          eq(payments.businessId, businessId),
          eq(payments.isDeleted, false),
        ),
      )
      .limit(1);

    if (!payment) {
      throw new AppError('NOT_FOUND', 'Payment not found', 404);
    }

    const [company] = await this.db
      .select({
        name: businesses.name,
        address: businesses.address,
        gstin: businesses.gstin,
        phone: businesses.phone,
      })
      .from(businesses)
      .where(
        and(eq(businesses.id, businessId), eq(businesses.isDeleted, false)),
      )
      .limit(1);

    if (!company) {
      throw new AppError('NOT_FOUND', 'Company not found', 404);
    }

    const [party] = await this.db
      .select({
        name: parties.name,
        mobile: parties.mobile,
      })
      .from(parties)
      .where(
        and(
          eq(parties.id, payment.partyId),
          eq(parties.businessId, businessId),
          eq(parties.isDeleted, false),
        ),
      )
      .limit(1);

    const buffer = await renderSimplePdf('Payment Receipt', [
      {
        heading: company.name,
        lines: [company.address ?? '', company.phone ?? ''].filter(Boolean),
      },
      {
        heading: 'Receipt',
        lines: [
          `Payment ID: ${payment.id}`,
          `Date: ${payment.paymentDate.toISOString().slice(0, 10)}`,
          `Amount: ${payment.amount}`,
          `Direction: ${payment.direction}`,
          `Mode: ${payment.paymentMode}`,
        ],
      },
      party
        ? {
            heading: 'Party',
            lines: [party.name, party.mobile ?? ''].filter(Boolean),
          }
        : { lines: [] },
    ]);

    return {
      buffer,
      fileName: defaultFileName('receipt_pdf', payment.id.slice(0, 8)),
    };
  }
}

export function documentTitleFor(documentType: string): string {
  switch (documentType) {
    case 'estimate':
      return 'Quotation';
    case 'delivery_challan':
      return 'Delivery Challan';
    case 'bill_of_supply':
      return 'Bill of Supply';
    default:
      return 'Tax Invoice';
  }
}

/** client_preferences.print_settings as written by the app (see PrintSettingsRepository.toCloudJson). */
export function parsePrintPrefs(
  prefs: Record<string, unknown> | null,
): InvoicePrintPrefs {
  const raw = (prefs?.print_settings ?? null) as Record<string, unknown> | null;
  if (!raw || typeof raw !== 'object') {
    const t = (prefs?.invoice_template ?? prefs?.invoice_theme ?? null) as {
      accent?: unknown;
    } | null;
    const a =
      typeof t?.accent === 'string' && /^#[0-9a-fA-F]{6}$/.test(t.accent)
        ? t.accent
        : null;
    return { ...DEFAULT_PRINT_PREFS, accent: a };
  }
  const flag = (key: string, fallback: boolean) =>
    typeof raw[key] === 'boolean' ? (raw[key] as boolean) : fallback;
  const showTerms = flag('printTermsAndConditions', true);
  const theme = (prefs?.invoice_template ?? prefs?.invoice_theme ?? null) as {
    accent?: unknown;
  } | null;
  const accent =
    typeof theme?.accent === 'string' && /^#[0-9a-fA-F]{6}$/.test(theme.accent)
      ? theme.accent
      : null;
  const terms =
    typeof raw.termsAndConditions === 'string'
      ? raw.termsAndConditions.trim()
      : DEFAULT_PRINT_PREFS.terms;
  return {
    showCompanyName: flag('printCompanyName', true),
    showLogo: flag('printCompanyLogo', true),
    showAddress: flag('printAddress', true),
    showPhone: flag('printPhone', true),
    showGstin: flag('printGstin', true),
    terms: showTerms && terms ? terms.slice(0, 600) : null,
    accent,
  };
}
