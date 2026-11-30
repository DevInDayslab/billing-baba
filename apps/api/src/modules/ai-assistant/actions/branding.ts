import { createHash, randomUUID } from 'node:crypto';
import { and, eq, sql } from 'drizzle-orm';
import type { Database } from '../../../db/client';
import { businesses } from '../../../db/schema/business/tables';
import { businessSettings } from '../../../db/schema/settings/tables';
import { mediaAssets } from '../../../db/schema/storage/tables';
import type { StorageProvider } from '../../../providers/storage';
import { buildStoragePath } from '../../storage/storage-path.builder';
import type { ToolContext } from '../tool-registry';

/** What the owner can change about how their invoices, quotations and challans look. */
export type TemplateChange = {
  /** New business name (printed on every document). */
  businessName?: string;
  /** #rrggbb theme colour; null removes the theme (standard look). */
  accentColor?: string | null;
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
};

export type TemplateState = {
  accentColor: string | null;
  companyName: string;
  address: string | null;
  phone: string | null;
  email: string | null;
  upiId: string | null;
  hasLogo: boolean;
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
  printerType: 'thermal',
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
      const theme = (prefs.invoice_theme ?? null) as {
        accent?: unknown;
      } | null;
      return {
        accentColor: typeof theme?.accent === 'string' ? theme.accent : null,
        companyName: b.name,
        address: b.address,
        phone: b.phone,
        email: b.email,
        upiId: b.upiId,
        hasLogo: Boolean(b.logo),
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
          c.accentColor !== undefined;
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
          if (c.accentColor !== undefined) {
            if (c.accentColor === null) delete prefs.invoice_theme;
            else prefs.invoice_theme = { accent: c.accentColor };
          }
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

        if (c.logo) {
          if (!provider) throw new Error('File storage is not available');
          const bytes = Buffer.from(c.logo.dataBase64, 'base64');
          if (bytes.length === 0 || bytes.length > MAX_LOGO_BYTES)
            throw new Error('The logo image must be under 2 MB');
          const id = randomUUID();
          const key = buildStoragePath({
            environment: environment as never,
            businessId: ctx.businessId,
            purpose: 'branding',
            assetId: id,
            mimeType: c.logo.mimeType,
            ownerType: 'business',
            ownerId: ctx.businessId,
            extension: c.logo.mimeType === 'image/png' ? 'png' : 'jpg',
          });
          await provider.putObject({
            key,
            body: bytes,
            mimeType: c.logo.mimeType,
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
              mimeType: c.logo.mimeType,
              fileSize: bytes.length,
              checksum: createHash('sha256').update(bytes).digest('hex'),
              ownerType: 'business',
              ownerId: ctx.businessId,
              status: 'ready',
              uploadedBy: ctx.accountId,
              processingStatus: 'skipped',
            })
            .returning({ id: mediaAssets.id });
          profile.logoMediaAssetId = asset?.id ?? id;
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
