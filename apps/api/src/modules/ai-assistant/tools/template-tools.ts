import { z } from 'zod';
import type { AttachmentHold } from '../../media/attachment-hold';
import { documentFileName } from '../../whatsapp/file-names';
import {
  type BrandingPorts,
  MAX_LOGO_BYTES,
  type TemplateChange,
} from '../actions/branding';
import type { SharePorts } from '../actions/sharing';
import type { PendingActionStore } from '../actions/types';
import type { ToolDefinition } from '../tool-registry';
import { rupees } from './format';

const TTL_MS = 10 * 60_000;

const COLORS: Record<string, string> = {
  blue: '#1d4ed8',
  'royal blue': '#1d4ed8',
  'light blue': '#0284c7',
  sky: '#0284c7',
  navy: '#1e3a8a',
  'dark blue': '#1e3a8a',
  teal: '#0f766e',
  green: '#15803d',
  red: '#b91c1c',
  maroon: '#7f1d1d',
  orange: '#c2410c',
  gold: '#a16207',
  yellow: '#a16207',
  purple: '#7e22ce',
  pink: '#be185d',
  black: '#111827',
  grey: '#475569',
  gray: '#475569',
};

/** A colour name or #rrggbb → #rrggbb ('default' → null = standard look). */
export function resolveAccent(input: string): string | null | undefined {
  const t = input.trim().toLowerCase();
  if (['default', 'standard', 'none', 'reset'].includes(t)) return null;
  if (/^#[0-9a-f]{6}$/.test(t)) return t;
  return COLORS[t];
}

const TEMPLATE_LABEL = {
  standard: "Standard (same as the app's regular print)",
  commercial:
    'GST commercial (HSN/SAC, GST columns, tax summary, amount in words, signature)',
  modern: 'Modern (clean design with an accent colour)',
  classicTax:
    'BillingBaba bills: Classic tax invoice (boxed, HSN tax summary, signatory)',
  photoQuotation:
    'BillingBaba bills: Quotation with photos (item photo, code, MRP, discount)',
  retailGst:
    'BillingBaba bills: Retail GST bill (item-wise tax, UPI QR, received and balance)',
} as const;

class NeedsInfo extends Error {
  readonly code = 'NEEDS_INFO';
}

const yesNo = (b: boolean) => (b ? 'shown' : 'hidden');

/** How the owner's invoices, quotations and challans look, and sending them to the party. */
export function createTemplateTools(deps: {
  branding: BrandingPorts;
  share: SharePorts;
  hold: AttachmentHold;
  store: PendingActionStore;
  now?: () => Date;
}): ToolDefinition[] {
  const { branding, share, hold, store } = deps;
  const now = deps.now ?? (() => new Date());

  const getTemplate: ToolDefinition = {
    name: 'get_invoice_template',
    description:
      "What the owner's invoices, quotations and challans currently show: company name, address, phone, email, UPI id, whether a logo is set, which parts are printed, and the terms text.",
    kind: 'read',
    input: z.object({}).strict(),
    run: async (ctx) => {
      const t = await branding.getTemplate(ctx);
      return {
        company_name: t.companyName,
        template: t.template,
        accent_colour: t.accentColor ?? 'none',
        orientation: t.orientation,
        invoice_text_size: t.invoiceTextSize,
        company_text_size: t.companyTextSize,
        address: t.address,
        phone: t.phone,
        email: t.email,
        upi_id: t.upiId,
        logo: t.hasLogo ? 'set' : 'not set',
        prints: {
          logo: yesNo(t.printLogo),
          company_name: yesNo(t.printCompanyName),
          address: yesNo(t.printAddress),
          phone: yesNo(t.printPhone),
          gstin: yesNo(t.printGstin),
          terms: yesNo(t.showTerms),
        },
        terms_text: t.termsText,
      };
    },
  };

  const updateTemplate: ToolDefinition = {
    name: 'propose_update_invoice_template',
    description:
      "Prepare a change to how ALL the owner's invoices, quotations and challans look (same settings as the app's Print settings and business profile). Only pass what the owner asked to change. Set logo_from_attached_image true when the owner sent a photo of their logo in this chat. Saves NOTHING until the owner confirms. You can change: the TEMPLATE (standard, commercial GST layout, modern with an accent colour, or the BillingBaba bills classicTax, photoQuotation and retailGst), business name, orientation and text sizes (standard template), logo, which parts print, terms and conditions, address, phone, email and UPI id (for the payment QR). All documents are A4. There are exactly six templates; no other layouts.",
    kind: 'propose',
    input: z
      .object({
        business_name: z.string().min(2).max(120).optional(),
        template: z
          .enum([
            'standard',
            'commercial',
            'modern',
            'classicTax',
            'photoQuotation',
            'retailGst',
          ])
          .optional()
          .describe(
            "standard = the app's regular print layout; commercial = GST invoice layout with HSN/SAC and tax summary; modern = clean design that takes an accent colour; classicTax = boxed tax invoice; photoQuotation = quotation with item photos; retailGst = shop GST bill with UPI QR",
          ),
        accent_color: z
          .string()
          .max(30)
          .optional()
          .describe(
            'Accent colour for the modern template: a name (blue, navy, green, red, orange, purple, teal, pink, black, grey, gold, maroon) or #rrggbb; "default" removes it',
          ),
        orientation: z.enum(['portrait', 'landscape']).optional(),
        invoice_text_size: z.enum(['small', 'medium', 'large']).optional(),
        company_text_size: z.enum(['small', 'medium', 'large']).optional(),
        logo_from_attached_image: z.boolean().optional(),
        signature_from_attached_image: z
          .boolean()
          .optional()
          .describe(
            'true when the owner sent a photo of their SIGNATURE (printed above Authorized Signatory on every document)',
          ),
        print_logo: z.boolean().optional(),
        print_company_name: z.boolean().optional(),
        print_address: z.boolean().optional(),
        print_phone: z.boolean().optional(),
        print_gstin: z.boolean().optional(),
        show_terms: z.boolean().optional(),
        terms_text: z.string().max(600).optional(),
        address: z.string().max(300).optional(),
        phone: z
          .string()
          .regex(/^\d{10}$/, 'phone must be 10 digits')
          .optional(),
        email: z.string().email().max(120).optional(),
        upi_id: z
          .string()
          .regex(/^[\w.-]{2,}@[\w.-]{2,}$/, 'upi id looks like name@bank')
          .optional(),
      })
      .strict(),
    run: async (ctx, a) => {
      if (!ctx.phoneE164) throw new NeedsInfo('No chat to confirm in.');
      const x = a as {
        business_name?: string;
        template?: keyof typeof TEMPLATE_LABEL;
        accent_color?: string;
        orientation?: 'portrait' | 'landscape';
        invoice_text_size?: 'small' | 'medium' | 'large';
        company_text_size?: 'small' | 'medium' | 'large';
        logo_from_attached_image?: boolean;
        signature_from_attached_image?: boolean;
        print_logo?: boolean;
        print_company_name?: boolean;
        print_address?: boolean;
        print_phone?: boolean;
        print_gstin?: boolean;
        show_terms?: boolean;
        terms_text?: string;
        address?: string;
        phone?: string;
        email?: string;
        upi_id?: string;
      };
      const change: TemplateChange = {};
      const summary: string[] = [];
      if (x.logo_from_attached_image) {
        const img = hold
          .get(ctx.phoneE164)
          .find((h) => h.mimeType.startsWith('image/'));
        if (!img)
          throw new NeedsInfo(
            'No photo is waiting. Ask the owner to send the logo as a photo first.',
          );
        if (img.bytes.byteLength > MAX_LOGO_BYTES)
          throw new NeedsInfo(
            'That image is over 2 MB. Ask for a smaller one.',
          );
        const mime = img.mimeType === 'image/png' ? 'image/png' : 'image/jpeg';
        if (!['image/png', 'image/jpeg'].includes(img.mimeType))
          throw new NeedsInfo('The logo must be a JPG or PNG photo.');
        change.logo = {
          mimeType: mime,
          dataBase64: Buffer.from(img.bytes).toString('base64'),
        };
        summary.push('New company logo (from your photo)');
      }
      if (x.signature_from_attached_image) {
        const img = hold
          .get(ctx.phoneE164)
          .find((h) => h.mimeType.startsWith('image/'));
        if (!img)
          throw new NeedsInfo(
            'No photo is waiting. Ask the owner to send a clear photo of the signature (on white paper) first.',
          );
        if (img.bytes.byteLength > MAX_LOGO_BYTES)
          throw new NeedsInfo(
            'That image is over 2 MB. Ask for a smaller one.',
          );
        if (!['image/png', 'image/jpeg'].includes(img.mimeType))
          throw new NeedsInfo('The signature must be a JPG or PNG photo.');
        change.signature = {
          mimeType: img.mimeType,
          dataBase64: Buffer.from(img.bytes).toString('base64'),
        };
        summary.push(
          'Signature image (from your photo), printed above "Authorized Signatory"',
        );
      }
      if (x.business_name !== undefined) {
        change.businessName = x.business_name.trim();
        summary.push(`Business name: ${change.businessName}`);
      }
      if (x.template !== undefined) {
        change.template = x.template;
        summary.push(`Template: ${TEMPLATE_LABEL[x.template]}`);
      }
      if (x.accent_color !== undefined) {
        const c = resolveAccent(x.accent_color);
        if (c === undefined)
          throw new NeedsInfo(
            'That colour is not known. Ask for one of: blue, navy, light blue, teal, green, red, maroon, orange, gold, purple, pink, black, grey, or a #rrggbb code.',
          );
        change.accentColor = c;
        summary.push(
          c === null
            ? 'Accent colour: none'
            : `Accent colour: ${x.accent_color.trim()} (modern template)`,
        );
      }
      if (x.orientation !== undefined) {
        change.orientation = x.orientation;
        summary.push(`A4 orientation: ${x.orientation}`);
      }
      if (x.invoice_text_size !== undefined) {
        change.invoiceTextSize = x.invoice_text_size;
        summary.push(`Invoice text size: ${x.invoice_text_size}`);
      }
      if (x.company_text_size !== undefined) {
        change.companyTextSize = x.company_text_size;
        summary.push(`Company text size: ${x.company_text_size}`);
      }
      const flags: [boolean | undefined, keyof TemplateChange, string][] = [
        [x.print_logo, 'printLogo', 'Logo'],
        [x.print_company_name, 'printCompanyName', 'Company name'],
        [x.print_address, 'printAddress', 'Address'],
        [x.print_phone, 'printPhone', 'Phone'],
        [x.print_gstin, 'printGstin', 'GSTIN'],
        [x.show_terms, 'showTerms', 'Terms and conditions'],
      ];
      for (const [v, key, label] of flags) {
        if (v === undefined) continue;
        (change as Record<string, unknown>)[key] = v;
        summary.push(`${label}: ${v ? 'print' : 'do not print'}`);
      }
      if (x.terms_text !== undefined) {
        change.termsText = x.terms_text.trim();
        summary.push(`Terms and conditions text: "${change.termsText}"`);
      }
      if (x.address !== undefined) {
        change.address = x.address.trim();
        summary.push(`Address: ${change.address}`);
      }
      if (x.phone !== undefined) {
        change.phone = x.phone;
        summary.push(`Phone: ${x.phone}`);
      }
      if (x.email !== undefined) {
        change.email = x.email;
        summary.push(`Email: ${x.email}`);
      }
      if (x.upi_id !== undefined) {
        change.upiId = x.upi_id;
        summary.push(`UPI id (payment QR): ${x.upi_id}`);
      }
      if (summary.length === 0)
        throw new NeedsInfo(
          'Nothing to change. Ask what the owner wants: logo, terms, address, phone, email, UPI id, or what to print.',
        );
      const preview = [
        'Change how your invoices, quotations and challans look?',
        '',
        ...summary.map((s) => `- ${s}`),
        '',
        'This applies to all documents, in the app too.',
      ].join('\n');
      await store.create({
        phoneE164: ctx.phoneE164,
        accountId: ctx.accountId,
        businessId: ctx.businessId,
        kind: 'update_invoice_template',
        payload: { change, summary } as never,
        previewText: preview,
        expiresAt: new Date(now().getTime() + TTL_MS),
      });
      return {
        status: 'PENDING_CONFIRMATION',
        preview,
        note: 'Nothing is changed yet. The owner sees this preview with Confirm and Cancel. Do not repeat it; at most one short sentence.',
      };
    },
  };

  const sendToParty: ToolDefinition = {
    name: 'send_document_to_party',
    description:
      'Prepare sending an existing invoice, quotation, challan (to the customer) or purchase bill (to the supplier) to that party on WhatsApp, for the owner to confirm. Pass the document number such as INV3, EST5 or PB2. Use it when the owner says to send, forward or share the document with the person it was made for. Nothing is sent until the owner confirms.',
    kind: 'propose',
    input: z.object({ document_number: z.string().min(1).max(40) }).strict(),
    run: async (ctx, args) => {
      if (!ctx.phoneE164) throw new NeedsInfo('No chat to confirm in.');
      const n = (args as { document_number: string }).document_number.trim();
      const t = await share.find(ctx, n);
      if (!t) throw new NeedsInfo('No document with that number.');
      if (t.status === 'cancelled')
        throw new NeedsInfo(`${t.number} is cancelled and cannot be sent.`);
      if (!t.partyMobile)
        throw new NeedsInfo(
          `${t.partyName} has no mobile number saved. Ask the owner for it (10 digits) and add it in the app, or offer to send the PDF to the owner instead.`,
        );
      const digits = t.partyMobile.replace(/\D/g, '').slice(-10);
      const preview = [
        `Send ${t.number} (${rupees(t.total)}) to ${t.partyName} on WhatsApp?`,
        `Number: +91 ${digits.slice(0, 5)} ${digits.slice(5)}`,
        `They receive: ${documentFileName(t.type, t.number, t.partyName)}`,
      ].join('\n');
      await store.create({
        phoneE164: ctx.phoneE164,
        accountId: ctx.accountId,
        businessId: ctx.businessId,
        kind: 'send_to_party',
        payload: t as never,
        previewText: preview,
        expiresAt: new Date(now().getTime() + TTL_MS),
      });
      return {
        status: 'PENDING_CONFIRMATION',
        preview,
        note: 'Nothing is sent yet. The owner sees this preview with Confirm and Cancel. Do not repeat it; at most one short sentence.',
      };
    },
  };

  return [getTemplate, updateTemplate, sendToParty];
}
