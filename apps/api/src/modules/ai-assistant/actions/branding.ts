import { createHash, randomUUID } from 'node:crypto';
import { and, eq, sql } from 'drizzle-orm';
import type { Database } from '../../../db/client';
import { businesses } from '../../../db/schema/business/tables';
import { businessSettings } from '../../../db/schema/settings/tables';
import { mediaAssets } from '../../../db/schema/storage/tables';
import type { StorageProvider } from '../../../providers/storage';
import type { InvoiceTemplateId } from '../../invoice-artifacts/invoice-document.pdf-renderer';
import { buildStoragePath } from '../../storage/storage-path.builder';
import type { ToolContext } from '../tool-registry';

/** What the owner can change about how their invoices, quotations and challans look. */
export type TemplateChange = {
  /** New business name (printed on every document). */
  businessName?: string;
  /** Which template to use for invoices, quotations, challans and purchase bills. */
  template?: InvoiceTemplateId;
  /** #rrggbb accent (modern template); null removes it. */
  accentColor?: string | null;
  orientation?: 'portrait' | 'landscape';
  invoiceTextSize?: 'small' | 'medium' | 'large';
  companyTextSize?: 'small' | 'medium' | 'large';
  printLogo?: boolean;
  printCompanyName?: boolean;
  printAddress?: boolean;
  printPhone?: boolean;
  printGstin?: boolean;
  showTerms?: boolean;
  termsText?: string;
  address?: string;
  phone?: string;
  email?: string;
  upiId?: string;
  /** A new logo (small image, base64) taken from the photo the owner sent. */
  logo?: { mimeType: string; dataBase64: string };
  /** The owner's signature image (printed above "Authorized Signatory"). */
  signature?: { mimeType: string; dataBase64: string };
};

export type TemplateState = {
  template: string;
  accentColor: string | null;
  orientation: string;
  invoiceTextSize: string;
  companyTextSize: string;
  companyName: string;
  address: string | null;
  phone: string | null;
  email: string | null;
  upiId: string | null;
  hasLogo: boolean;
  hasSignature: boolean;
  printLogo: boolean;
  printCompanyName: boolean;
  printAddress: boolean;
  printPhone: boolean;
  printGstin: boolean;
  showTerms: boolean;
  termsText: string;
};

export interface BrandingPorts {
  getTemplate(ctx: ToolContext): Promise<TemplateState>;
  applyTemplate(ctx: ToolContext, change: TemplateChange): Promise<void>;
}

export const MAX_LOGO_BYTES = 2 * 1024 * 1024;

/** The app's own defaults (PrintSettings.defaults), used when the owner never opened Print settings. */
const APP_DEFAULTS: Record<string, unknown> = {
  printerType: 'regular',
  thermalPageSize: 'three_inch',
  useTextStylingBold: true,
  autoCutPaperAfterPrinting: false,
  extraLinesAtEnd: 0,
  numberOfCopies: 1,
  orientation: 'portrait',
  invoiceTextSize: 'medium',
  companyTextSize: 'large',
  printCompanyName: true,
  printCompanyLogo: true,
  printAddress: true,
  printPhone: true,
  printGstin: true,
  printBankDetails: true,
  printTermsAndConditions: true,
  termsAndConditions: 'Thanks for doing business with us!',
};

export function createBrandingPorts(
  db: Database,
  provider: StorageProvider | null,
  environment: string,
): BrandingPorts {
  const readPrefs = async (businessId: string) => {
    const [row] = await db
      .select({ prefs: businessSettings.clientPreferences })
      .from(businessSettings)
      .where(
        and(
          eq(businessSettings.businessId, businessId),
          eq(businessSettings.isDeleted, false),
        ),
      )
      .limit(1);
    return row ? (row.prefs ?? {}) : null;
  };

  return {
    async getTemplate(ctx) {
      const [b] = await db
        .select({
          name: businesses.name,
          address: businesses.address,
          phone: businesses.phone,
          email: businesses.email,
          upiId: businesses.upiId,
          logo: businesses.logoMediaAssetId,
          signature: businesses.signatureMediaAssetId,
        })
        .from(businesses)
        .where(eq(businesses.id, ctx.businessId))
        .limit(1);
      if (!b) throw new Error('Business not found');
      const prefs = ((await readPrefs(ctx.businessId)) ?? {}) as Record<
        string,
        unknown
      >;
      const p = {
        ...APP_DEFAULTS,
        ...((prefs.print_settings as Record<string, unknown>) ?? {}),
      };
      return {
        template: String(
          (prefs.invoice_template as { id?: unknown } | undefined)?.id ??
            'standard',
        ),
        accentColor:
          typeof (prefs.invoice_template as { accent?: unknown } | undefined)
            ?.accent === 'string'
            ? (prefs.invoice_template as { accent: string }).accent
            : null,
        orientation: String(p.orientation ?? 'portrait'),
        invoiceTextSize: String(p.invoiceTextSize ?? 'medium'),
        companyTextSize: String(p.companyTextSize ?? 'large'),
        companyName: b.name,
        address: b.address,
        phone: b.phone,
        email: b.email,
        upiId: b.upiId,
        hasLogo: Boolean(b.logo),
        hasSignature: Boolean(b.signature),
        printLogo: p.printCompanyLogo !== false,
        printCompanyName: p.printCompanyName !== false,
        printAddress: p.printAddress !== false,
        printPhone: p.printPhone !== false,
        printGstin: p.printGstin !== false,
        showTerms: p.printTermsAndConditions !== false,
        termsText: String(p.termsAndConditions ?? ''),
      };
    },

    async applyTemplate(ctx, c) {
      const now = new Date();
      await db.transaction(async (tx) => {
        // Print preferences: the same blob the app syncs, so the app shows the change too.
        const has =
          c.printLogo !== undefined ||
          c.printCompanyName !== undefined ||
          c.printAddress !== undefined ||
          c.printPhone !== undefined ||
          c.printGstin !== undefined ||
          c.showTerms !== undefined ||
          c.termsText !== undefined ||
          c.template !== undefined ||
          c.accentColor !== undefined ||
          c.orientation !== undefined ||
          c.invoiceTextSize !== undefined ||
          c.companyTextSize !== undefined;
        if (has) {
          const [row] = await tx
            .select({
              id: businessSettings.id,
              prefs: businessSettings.clientPreferences,
            })
            .from(businessSettings)
            .where(
              and(
                eq(businessSettings.businessId, ctx.businessId),
                eq(businessSettings.isDeleted, false),
              ),
            )
            .limit(1);
          if (!row)
            throw new Error(
              'Business settings are not set up yet. Open the Billing Baba app once and try again.',
            );
          const prefs = { ...(row.prefs ?? {}) } as Record<string, unknown>;
          const print = {
            ...APP_DEFAULTS,
            ...((prefs.print_settings as Record<string, unknown>) ?? {}),
          };
          if (c.printLogo !== undefined) print.printCompanyLogo = c.printLogo;
          if (c.printCompanyName !== undefined)
            print.printCompanyName = c.printCompanyName;
          if (c.printAddress !== undefined) print.printAddress = c.printAddress;
          if (c.printPhone !== undefined) print.printPhone = c.printPhone;
          if (c.printGstin !== undefined) print.printGstin = c.printGstin;
          if (c.showTerms !== undefined)
            print.printTermsAndConditions = c.showTerms;
          if (c.termsText !== undefined) {
            print.termsAndConditions = c.termsText;
            if (c.showTerms === undefined) print.printTermsAndConditions = true;
          }
          prefs.print_settings = print;
          if (c.template !== undefined || c.accentColor !== undefined) {
            const cur = (prefs.invoice_template ?? {}) as {
              id?: string;
              accent?: string;
            };
            const next: { id: string; accent?: string } = {
              id: c.template ?? cur.id ?? 'standard',
            };
            const accent =
              c.accentColor === undefined
                ? cur.accent
                : (c.accentColor ?? undefined);
            if (accent) next.accent = accent;
            prefs.invoice_template = next;
          }
          if (c.orientation !== undefined) print.orientation = c.orientation;
          if (c.invoiceTextSize !== undefined)
            print.invoiceTextSize = c.invoiceTextSize;
          if (c.companyTextSize !== undefined)
            print.companyTextSize = c.companyTextSize;
          await tx
            .update(businessSettings)
            .set({
              clientPreferences: prefs,
              updatedAt: now,
              syncVersion: sql`${businessSettings.syncVersion} + 1`,
            })
            .where(eq(businessSettings.id, row.id));
        }

        // Business profile fields printed on the document.
        const profile: Partial<typeof businesses.$inferInsert> = {};
        if (c.businessName !== undefined) profile.name = c.businessName;
        if (c.address !== undefined) profile.address = c.address;
        if (c.phone !== undefined) profile.phone = c.phone;
        if (c.email !== undefined) profile.email = c.email;
        if (c.upiId !== undefined) profile.upiId = c.upiId;

        for (const [kind, image] of [
          ['logo', c.logo],
          ['signature', c.signature],
        ] as const) {
          if (!image) continue;
          if (!provider) throw new Error('File storage is not available');
          const bytes = Buffer.from(image.dataBase64, 'base64');
          if (bytes.length === 0 || bytes.length > MAX_LOGO_BYTES)
            throw new Error(`The ${kind} image must be under 2 MB`);
          const id = randomUUID();
          const key = buildStoragePath({
            environment: environment as never,
            businessId: ctx.businessId,
            purpose: 'branding',
            assetId: id,
            mimeType: image.mimeType,
            ownerType: 'business',
            ownerId: ctx.businessId,
            extension: image.mimeType === 'image/png' ? 'png' : 'jpg',
          });
          await provider.putObject({
            key,
            body: bytes,
            mimeType: image.mimeType,
          });
          const [asset] = await tx
            .insert(mediaAssets)
            .values({
              id,
              businessId: ctx.businessId,
              storageKey: key,
              bucket: provider.bucket,
              purpose: 'branding',
              visibility: 'private',
              mimeType: image.mimeType,
              fileSize: bytes.length,
              checksum: createHash('sha256').update(bytes).digest('hex'),
              ownerType: 'business',
              ownerId: ctx.businessId,
              status: 'ready',
              uploadedBy: ctx.accountId,
              processingStatus: 'skipped',
            })
            .returning({ id: mediaAssets.id });
          if (kind === 'logo') profile.logoMediaAssetId = asset?.id ?? id;
          else profile.signatureMediaAssetId = asset?.id ?? id;
        }
        if (Object.keys(profile).length > 0) {
          await tx
            .update(businesses)
            .set({ ...profile, updatedAt: now })
            .where(eq(businesses.id, ctx.businessId));
        }
      });
    },
  };
}
