import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import type { Browser } from 'puppeteer-core' with {
  'resolution-mode': 'import',
};

/** Prefer API assets; fall back when running from compiled dist. */
function resolveFontPath(fileName: string): string {
  const candidates = [
    join(process.cwd(), 'assets', 'fonts', fileName),
    join(__dirname, '../../../../assets/fonts', fileName),
    join(__dirname, '../../../assets/fonts', fileName),
  ];
  for (const candidate of candidates) {
    if (existsSync(candidate)) return candidate;
  }
  throw new Error(`Font not found: ${fileName}`);
}

function fontDataUri(fileName: string): string {
  const bytes = readFileSync(resolveFontPath(fileName));
  return `data:font/ttf;base64,${bytes.toString('base64')}`;
}

let cachedFontCss: string | null = null;

function invoiceFontFaceCss(): string {
  if (cachedFontCss) return cachedFontCss;
  const interRegular = fontDataUri('Inter-Regular.ttf');
  const interSemiBold = fontDataUri('Inter-SemiBold.ttf');
  const interBold = fontDataUri('Inter-Bold.ttf');
  const noto = fontDataUri('NotoSans-Regular.ttf');
  cachedFontCss = `
@font-face {
  font-family: 'BB Inter';
  font-weight: 400;
  src: url('${interRegular}') format('truetype');
}
@font-face {
  font-family: 'BB Inter';
  font-weight: 600;
  src: url('${interSemiBold}') format('truetype');
}
@font-face {
  font-family: 'BB Inter';
  font-weight: 700;
  src: url('${interBold}') format('truetype');
}
@font-face {
  font-family: 'BB Noto Sans';
  font-weight: 400;
  src: url('${noto}') format('truetype');
}
`.trim();
  return cachedFontCss;
}

export type InvoiceDocumentLine = {
  itemName: string;
  /** Serial, batch, expiry, size… already joined for print (see formatLineDetails). */
  details?: string | null;
  quantity: string;
  unit: string;
  unitPrice: string;
  lineTotal: string;
  taxAmount: string;
  discountAmount: string;
};

/** The app's own print settings (Settings > Print), read from the synced business preferences. */
export type InvoicePrintPrefs = {
  showCompanyName: boolean;
  showLogo: boolean;
  showAddress: boolean;
  showPhone: boolean;
  showGstin: boolean;
  /** null = do not print terms. */
  terms: string | null;
  /** Theme colour (#rrggbb) chosen by the owner; null = the standard look. */
  accent?: string | null;
};

export const DEFAULT_PRINT_PREFS: InvoicePrintPrefs = {
  showCompanyName: true,
  showLogo: true,
  showAddress: true,
  showPhone: true,
  showGstin: true,
  terms: 'Thanks for doing business with us!',
  accent: null,
};

export type InvoiceTemplateId =
  | 'standard'
  | 'commercial'
  | 'modern'
  | BillingBabaTemplateId;

/** The template id stored in client_preferences; unknown values mean standard. */
export function parseInvoiceTemplateId(value: unknown): InvoiceTemplateId {
  if (value === 'commercial' || value === 'modern') return value;
  return typeof value === 'string' && isBillingBabaTemplate(value)
    ? value
    : 'standard';
}

export type InvoiceDocumentModel = {
  /** The owner's signature image (data URL), printed above "Authorized Signatory". */
  signatureSrc?: string | null;
  /** Which of the owner's templates to use (default: standard). */
  templateId?: InvoiceTemplateId;
  /** Data for the GST/commercial template. */
  commercial?: CommercialData;
  /** The owner's print settings from the app: when set, the PDF uses the app's own layout. */
  appPrint?: AppPrintSettings;
  /** Orientation and text sizes for the Modern template (from appPrint). */
  layout?: TemplateLayout;
  /** "Bill To" (default) or "Supplier". */
  partyHeading?: string;
  /** "Tax Invoice", "Bill of Supply", "Quotation", "Delivery Challan". */
  documentTitle?: string;
  print?: InvoicePrintPrefs;
  companyName: string;
  companyAddress: string | null;
  companyPhone: string | null;
  companyEmail: string | null;
  companyGstin: string | null;
  /** data: URL or https URL for logo */
  logoSrc: string | null;
  invoiceNumber: string;
  invoiceDate: string;
  /** ISO date/time of the document (the thermal receipt prints the time). */
  invoiceDateIso?: string;
  paymentStatus: 'paid' | 'partial' | 'unpaid';
  customerName: string | null;
  customerPhone: string | null;
  customerEmail: string | null;
  customerGstin: string | null;
  lines: InvoiceDocumentLine[];
  subtotal: string;
  discountTotal: string;
  taxAmount: string;
  totalAmount: string;
  paidAmount: string;
  dueAmount: string;
  notes: string | null;
  loyalty: {
    earnedPoints: string;
    redeemedPoints: string;
  } | null;
  qrDataUrl: string | null;
  qrAmount: string | null;
  qrUpiId: string | null;
  qrMerchant: string | null;
};

import {
  type AppPrintSettings,
  renderAppInvoice,
} from './app-template.renderer';
import {
  type BillingBabaTemplateId,
  isBillingBabaTemplate,
  renderBillingBaba,
} from './billingbaba-templates.renderer';
import { BRAND_LOGO_DATA_URI } from './brand-logo';
import {
  type CommercialData,
  renderCommercial,
} from './commercial-template.renderer';
import {
  type TemplateLayout,
  templateLayoutFrom,
  zoomCss,
} from './template-layout';

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

function formatMoney(value: string): string {
  const n = Number.parseFloat(value);
  if (Number.isNaN(n)) return escapeHtml(value);
  return n.toLocaleString('en-IN', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
}

/** Rupee amounts use Noto Sans so U+20B9 embeds correctly in the PDF. */
function inr(value: string): string {
  return `<span class="money">₹${formatMoney(value)}</span>`;
}

function paymentStatusLabel(
  status: InvoiceDocumentModel['paymentStatus'],
): string {
  switch (status) {
    case 'paid':
      return 'Paid';
    case 'partial':
      return 'Partially paid';
    default:
      return 'Unpaid';
  }
}

function paymentStatusClass(
  status: InvoiceDocumentModel['paymentStatus'],
): string {
  switch (status) {
    case 'paid':
      return 'badge-paid';
    case 'partial':
      return 'badge-partial';
    default:
      return 'badge-unpaid';
  }
}

/**
 * Invoice / quotation / challan PDF: a clean A4 layout (top accent bar, company block, document
 * title, bill-to and amount-due row, table, totals with amount in words, notes, QR and signature).
 * The owner's theme colour replaces the accent; everything else is fixed.
 */
const HEX = /^#[0-9a-fA-F]{6}$/;

/** Theme: the owner's accent colour drives the top bar, title, table header and grand total. */
function accentCss(accent: string | null | undefined): string {
  if (!accent || !HEX.test(accent)) return '';
  const r = Number.parseInt(accent.slice(1, 3), 16);
  const g = Number.parseInt(accent.slice(3, 5), 16);
  const b = Number.parseInt(accent.slice(5, 7), 16);
  return `:root { --accent: ${accent}; --tint: rgba(${r},${g},${b},0.08); --tint-strong: rgba(${r},${g},${b},0.16); }`;
}

const ONES = [
  '',
  'One',
  'Two',
  'Three',
  'Four',
  'Five',
  'Six',
  'Seven',
  'Eight',
  'Nine',
  'Ten',
  'Eleven',
  'Twelve',
  'Thirteen',
  'Fourteen',
  'Fifteen',
  'Sixteen',
  'Seventeen',
  'Eighteen',
  'Nineteen',
];
const TENS = [
  '',
  '',
  'Twenty',
  'Thirty',
  'Forty',
  'Fifty',
  'Sixty',
  'Seventy',
  'Eighty',
  'Ninety',
];

function belowThousand(n: number): string {
  const parts: string[] = [];
  if (n >= 100) {
    parts.push(`${ONES[Math.floor(n / 100)]} Hundred`);
    n %= 100;
  }
  if (n >= 20) {
    parts.push(TENS[Math.floor(n / 10)] as string);
    if (n % 10) parts.push(ONES[n % 10] as string);
  } else if (n > 0) {
    parts.push(ONES[n] as string);
  }
  return parts.join(' ');
}

/** "Rupees Twelve Thousand Three Hundred Forty Five and Fifty Paise Only" (Indian grouping). */
export function amountInWords(value: string): string {
  const n = Number.parseFloat(value);
  if (!Number.isFinite(n) || n < 0 || n >= 1e11) return '';
  const rupees = Math.floor(n);
  const paise = Math.round((n - rupees) * 100);
  const units: [number, string][] = [
    [10_000_000, 'Crore'],
    [100_000, 'Lakh'],
    [1000, 'Thousand'],
  ];
  let rest = rupees;
  const words: string[] = [];
  for (const [size, label] of units) {
    const q = Math.floor(rest / size);
    if (q > 0) words.push(`${belowThousand(q)} ${label}`);
    rest %= size;
  }
  if (rest > 0) words.push(belowThousand(rest));
  const rupeeText = words.length ? words.join(' ') : 'Zero';
  const paiseText = paise > 0 ? ` and ${belowThousand(paise)} Paise` : '';
  return `Rupees ${rupeeText}${paiseText} Only`;
}

export function renderInvoiceDocumentHtml(model: InvoiceDocumentModel): string {
  const prefs = model.print ?? DEFAULT_PRINT_PREFS;
  const layout = model.layout ?? templateLayoutFrom(null);
  // The sheet fills the page; its height is divided by the zoom so a larger
  // text size does not push an empty second page.
  // In landscape a bill that fits one page sits in its middle (.content).
  const sheetMm = ((layout.landscape ? 175 : 262) / layout.bodyZoom).toFixed(1);
  const title = model.documentTitle ?? 'Tax Invoice';
  const isInvoice = title === 'Tax Invoice' || title === 'Bill of Supply';
  const discountTotal = Number.parseFloat(model.discountTotal);
  const showTax = Number.parseFloat(model.taxAmount) > 0;

  const linesHtml = model.lines
    .map((line, index) => {
      const discount = Number.parseFloat(line.discountAmount);
      return `
        <tr>
          <td class="idx">${index + 1}</td>
          <td class="item">
            <p class="item-name">${escapeHtml(line.itemName)}</p>
            ${line.details ? `<p class="item-details">${escapeHtml(line.details)}</p>` : ''}
            ${discount > 0 ? `<p class="item-discount">Discount ${inr(line.discountAmount)}</p>` : ''}
          </td>
          <td class="num">${formatMoney(line.quantity)} ${escapeHtml(line.unit)}</td>
          <td class="num">${inr(line.unitPrice)}</td>
          ${showTax ? `<td class="num">${inr(line.taxAmount)}</td>` : ''}
          <td class="num amount">${inr(line.lineTotal)}</td>
        </tr>`;
    })
    .join('');

  const customerHtml = model.customerName
    ? `
      <p class="customer-name">${escapeHtml(model.customerName)}</p>
      ${model.customerPhone ? `<p>${escapeHtml(model.customerPhone)}</p>` : ''}
      ${model.customerEmail ? `<p>${escapeHtml(model.customerEmail)}</p>` : ''}
      ${model.customerGstin ? `<p>GSTIN: ${escapeHtml(model.customerGstin)}</p>` : ''}`
    : `<p class="muted">Walk-in customer</p>`;

  const qrHtml =
    model.qrDataUrl && model.qrAmount
      ? `
    <div class="qr-box">
      <img class="qr" src="${model.qrDataUrl}" alt="UPI payment QR code" width="120" height="120" />
      <div>
        <p class="section-label">Scan to pay</p>
        <p class="qr-amount">${inr(model.qrAmount)}</p>
        ${model.qrUpiId ? `<p class="small">UPI: ${escapeHtml(model.qrUpiId)}</p>` : ''}
        ${model.qrMerchant ? `<p class="small">${escapeHtml(model.qrMerchant)}</p>` : ''}
      </div>
    </div>`
      : '';

  const words = amountInWords(model.totalAmount);
  const notesBlocks = [
    model.notes
      ? `<div><p class="section-label">Notes</p><p>${escapeHtml(model.notes)}</p></div>`
      : '',
    prefs.terms
      ? `<div><p class="section-label">Terms &amp; conditions</p><p>${escapeHtml(prefs.terms)}</p></div>`
      : '',
  ]
    .filter(Boolean)
    .join('');

  const loyaltyHtml = model.loyalty
    ? `<div class="totals-row"><span>Reward points</span><span>+${formatMoney(model.loyalty.earnedPoints)}${
        Number.parseFloat(model.loyalty.redeemedPoints) > 0
          ? ` / −${formatMoney(model.loyalty.redeemedPoints)}`
          : ''
      }</span></div>`
    : '';

  // Landscape keeps notes and terms beside the totals and the signature
  // under them, so a short bill is compact enough to sit mid-page.
  const totalsHtml = `<div class="totals">
          <div class="totals-row"><span>Subtotal</span><span>${inr(model.subtotal)}</span></div>
          ${discountTotal > 0 ? `<div class="totals-row"><span>Discount</span><span>−${inr(model.discountTotal)}</span></div>` : ''}
          ${showTax ? `<div class="totals-row"><span>Tax</span><span>${inr(model.taxAmount)}</span></div>` : ''}
          <div class="totals-row grand"><span>Total</span><span>${inr(model.totalAmount)}</span></div>
          <div class="totals-row"><span>Paid</span><span>${inr(model.paidAmount)}</span></div>
          <div class="totals-row due-row"><span>Balance due</span><span>${inr(model.dueAmount)}</span></div>
          ${loyaltyHtml}
        </div>`;
  const signHtml = `<div class="sign">
          ${model.signatureSrc ? `<img src="${model.signatureSrc}" style="display:block;margin:-46px auto 4px auto;max-height:42px;max-width:150px" alt="" />` : ''}<div class="sign-line"></div>
          Authorized Signatory
        </div>`;

  const contact = [
    prefs.showPhone && model.companyPhone
      ? `Phone: ${escapeHtml(model.companyPhone)}`
      : '',
    model.companyEmail ? `Email: ${escapeHtml(model.companyEmail)}` : '',
    prefs.showGstin && model.companyGstin
      ? `GSTIN: ${escapeHtml(model.companyGstin)}`
      : '',
  ].filter(Boolean);

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <title>${escapeHtml(title)} ${escapeHtml(model.invoiceNumber)}</title>
  <style>
    ${invoiceFontFaceCss()}
    :root { --accent: #0f172a; --tint: #f8fafc; --tint-strong: #e2e8f0; --ink: #0f172a; --muted: #64748b; --line: #e2e8f0; }
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; background: #fff; }
    body {
      font-family: 'BB Inter', 'BB Noto Sans', Arial, sans-serif;
      color: var(--ink);
      font-size: 12.5px;
      line-height: 1.45;
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
    }
    .money { font-family: 'BB Noto Sans', 'BB Inter', Arial, sans-serif; font-variant-numeric: tabular-nums; }
    p { margin: 0; }
    @page { size: A4 ${layout.landscape ? 'landscape' : 'portrait'}; margin: 0; }
    .sheet { display: flex; flex-direction: column; min-height: ${sheetMm}mm; zoom: ${zoomCss(layout.bodyZoom)}; }
    .bar { height: 8px; background: var(--accent); }
    .content { padding: 28px 36px 0; flex: 1;${layout.landscape ? ' display: flex; flex-direction: column; justify-content: center;' : ''} }
    .header-row { display: flex; justify-content: space-between; gap: 24px; align-items: flex-start; }
    .brand { display: flex; gap: 14px; align-items: flex-start; }
    .logo { width: 60px; height: 60px; object-fit: contain; flex-shrink: 0; }
    h1 { margin: 0; font-size: 21px; line-height: 1.2; font-weight: 700; letter-spacing: -0.01em; }
    .company-address { margin-top: 4px; color: var(--muted); max-width: 300px; }
    .company-meta { margin-top: 4px; color: var(--muted); font-size: 11.5px; }
    .company-meta p { margin: 1px 0; }
    .meta { text-align: right; }
    .doc-title { font-size: 24px; font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase; color: var(--accent); line-height: 1.1; }
    .meta .number { margin-top: 6px; font-size: 14px; font-weight: 600; }
    .meta .date { margin-top: 2px; color: var(--muted); }
    .badge { display: inline-block; margin-top: 8px; padding: 2px 10px; border-radius: 999px; font-size: 11px; font-weight: 600; border: 1px solid transparent; }
    .badge-paid { background: #ecfdf5; color: #065f46; border-color: #a7f3d0; }
    .badge-partial { background: #fffbeb; color: #92400e; border-color: #fde68a; }
    .badge-unpaid { background: #fff1f2; color: #9f1239; border-color: #fecdd3; }
    .info-row { display: flex; gap: 16px; margin-top: 26px; }
    .info-card { flex: 1; border: 1px solid var(--line); border-radius: 8px; padding: 12px 14px; }
    .info-card.due { background: var(--tint); border-color: var(--tint-strong); text-align: right; }
    .section-label { font-size: 10px; font-weight: 600; letter-spacing: 0.1em; text-transform: uppercase; color: var(--muted); margin-bottom: 4px; }
    .customer-name { font-size: 14px; font-weight: 600; }
    .info-card p { margin-top: 1px; }
    .due-amount { font-size: 22px; font-weight: 700; color: var(--accent); }
    .due-sub { color: var(--muted); font-size: 11.5px; margin-top: 2px; }
    table { width: 100%; border-collapse: collapse; margin-top: 22px; }
    thead th { background: var(--tint); color: var(--accent); font-size: 10px; letter-spacing: 0.08em; text-transform: uppercase; text-align: left; padding: 9px 10px; border-top: 1px solid var(--tint-strong); border-bottom: 1px solid var(--tint-strong); }
    th.num, td.num { text-align: right; white-space: nowrap; }
    td { padding: 10px; border-bottom: 1px solid var(--line); vertical-align: top; }
    td.idx { width: 28px; color: var(--muted); }
    .item-name { font-weight: 600; }
    .item-details { font-size: 0.85em; color: #6b7280; margin-top: 1px; }
    .item-discount { color: var(--muted); font-size: 11px; margin-top: 2px; }
    tbody tr { break-inside: avoid; }
    .totals-wrap { display: flex; justify-content: space-between; gap: 24px; margin-top: 18px; break-inside: avoid; }
    .words { flex: 1; padding-top: 4px; }
    .words p.text { font-weight: 600; }
    .totals { width: 270px; }
    .totals-row { display: flex; justify-content: space-between; padding: 5px 0; color: #334155; }
    .totals-row.grand { margin-top: 6px; padding: 9px 12px; background: var(--accent); color: #fff; border-radius: 6px; font-size: 14px; font-weight: 700; }
    .totals-row.grand .money { color: #fff; }
    .totals-row.due-row { font-weight: 700; color: var(--ink); border-top: 1px solid var(--line); margin-top: 4px; padding-top: 8px; }
    .lower { display: flex; justify-content: space-between; gap: 28px; margin-top: 26px; break-inside: avoid; }
    .notes-col { flex: 1; display: flex; flex-direction: column; gap: 12px; color: #475569; }
    .notes-col p { white-space: pre-line; }
    .qr-box { display: flex; gap: 12px; align-items: center; border: 1px solid var(--line); border-radius: 8px; padding: 10px 12px; }
    .qr-amount { font-size: 15px; font-weight: 700; }
    .small { color: var(--muted); font-size: 11px; }
    .sign-under { margin-top: 48px; display: flex; justify-content: flex-end; }
    .sign-footer { margin-top: 34px; display: flex; justify-content: flex-end; break-inside: avoid; }
    .sign { width: 200px; text-align: center; color: var(--muted); font-size: 11px; }
    .sign-line { border-top: 1px solid #94a3b8; margin-bottom: 6px; }
    footer.powered { margin-top: 24px; break-inside: avoid; page-break-inside: avoid; padding: 12px 36px; border-top: 1px solid var(--line); text-align: center; font-size: 10.5px; color: #94a3b8; }
    .muted { color: var(--muted); }
    ${accentCss(prefs.accent)}
  </style>
</head>
<body>
  <article class="sheet">
    <div class="bar"></div>
    <div class="content">
      <header>
        <div class="header-row">
          <div class="brand" style="zoom: ${zoomCss(layout.companyZoom / layout.bodyZoom)}">
            ${prefs.showLogo && model.logoSrc ? `<img class="logo" src="${model.logoSrc}" alt="" />` : ''}
            <div>
              ${prefs.showCompanyName ? `<h1>${escapeHtml(model.companyName)}</h1>` : ''}
              ${prefs.showAddress && model.companyAddress ? `<p class="company-address">${escapeHtml(model.companyAddress)}</p>` : ''}
              <div class="company-meta">${contact.map((c) => `<p>${c}</p>`).join('')}</div>
            </div>
          </div>
          <div class="meta">
            <p class="doc-title">${escapeHtml(title)}</p>
            <p class="number">#${escapeHtml(model.invoiceNumber)}</p>
            <p class="date">Date: ${escapeHtml(model.invoiceDate)}</p>
            ${isInvoice ? `<span class="badge ${paymentStatusClass(model.paymentStatus)}">${paymentStatusLabel(model.paymentStatus)}</span>` : ''}
          </div>
        </div>
      </header>

      <section class="info-row">
        <div class="info-card">
          <p class="section-label">Bill to</p>
          ${customerHtml}
        </div>
        <div class="info-card due">
          <p class="section-label">Amount due</p>
          <p class="due-amount">${inr(model.dueAmount)}</p>
          <p class="due-sub">Total ${inr(model.totalAmount)} · Paid ${inr(model.paidAmount)}</p>
        </div>
      </section>

      <section>
        <table>
          <thead>
            <tr>
              <th>#</th>
              <th>Item</th>
              <th class="num">Qty</th>
              <th class="num">Rate</th>
              ${showTax ? '<th class="num">Tax</th>' : ''}
              <th class="num">Amount</th>
            </tr>
          </thead>
          <tbody>
            ${linesHtml || `<tr><td colspan="${showTax ? 6 : 5}" class="item">No line items</td></tr>`}
          </tbody>
        </table>
      </section>

      <section class="totals-wrap">
        <div class="words">
          ${words ? `<p class="section-label">Amount in words</p><p class="text">${escapeHtml(words)}</p>` : ''}
          ${layout.landscape && notesBlocks ? `<div class="notes-col" style="margin-top:14px">${notesBlocks}</div>` : ''}
        </div>
        ${layout.landscape ? `<div>${totalsHtml}<div class="sign-under">${signHtml}</div></div>` : totalsHtml}
      </section>

      ${
        layout.landscape
          ? qrHtml
            ? `<section class="lower">${qrHtml}</section>`
            : ''
          : `<section class="lower">
        <div class="notes-col">${notesBlocks}</div>
        ${qrHtml}
      </section>

      <div class="sign-footer">${signHtml}</div>`
      }
    </div>

    <footer class="powered"><span style="display:inline-flex;align-items:center;gap:5px;opacity:0.5"><img src="${BRAND_LOGO_DATA_URI}" style="width:12px;height:12px" alt="" />Powered by Billing Baba</span></footer>
  </article>
</body>
</html>`;
}

let browserPromise: Promise<Browser> | null = null;

async function getBrowser(): Promise<Browser> {
  if (!browserPromise) {
    browserPromise = (async () => {
      const puppeteer = await import('puppeteer-core');
      const executablePath =
        process.env.CHROMIUM_PATH ||
        process.env.PUPPETEER_EXECUTABLE_PATH ||
        (process.platform === 'darwin'
          ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
          : process.platform === 'linux'
            ? await (async () => {
                try {
                  return execFileSync('which', ['chromium'], {
                    encoding: 'utf8',
                  }).trim();
                } catch {
                  const chromium = await import('@sparticuz/chromium');
                  return chromium.default.executablePath();
                }
              })()
            : undefined);

      if (!executablePath) {
        throw new Error(
          'No Chromium executable found. Set CHROMIUM_PATH or install Google Chrome.',
        );
      }

      const args =
        process.platform === 'linux'
          ? (await import('@sparticuz/chromium')).default.args
          : [
              '--no-sandbox',
              '--disable-setuid-sandbox',
              '--font-render-hinting=none',
            ];

      return puppeteer.default.launch({
        executablePath,
        headless: true,
        args,
      });
    })().catch((error) => {
      browserPromise = null;
      throw error;
    });
  }
  return browserPromise;
}

/**
 * Renders the canonical invoice HTML to an A4 PDF via Chromium.
 * Embeds Inter + Noto Sans so ₹ (U+20B9) prints correctly.
 */
export class InvoiceDocumentPdfRenderer {
  async render(model: InvoiceDocumentModel): Promise<Buffer> {
    // All templates print on A4. thermal printer settings do not apply to documents sent from here.
    const templateId = model.templateId ?? 'standard';
    const commercialData = model.commercial
      ? {
          ...model.commercial,
          layout: templateLayoutFrom(model.appPrint),
          qr:
            model.qrDataUrl && model.qrAmount
              ? {
                  dataUrl: model.qrDataUrl,
                  amount: model.qrAmount,
                  upiId: model.qrUpiId,
                }
              : null,
        }
      : null;
    const commercial = !commercialData
      ? null
      : templateId === 'commercial'
        ? renderCommercial(commercialData, invoiceFontFaceCss())
        : isBillingBabaTemplate(templateId)
          ? renderBillingBaba(
              templateId,
              // As in the app, the "bank details" print setting hides the UPI QR.
              model.appPrint?.printBankDetails === false
                ? { ...commercialData, qr: null }
                : commercialData,
              invoiceFontFaceCss(),
            )
          : null;
    const app =
      !commercial && templateId !== 'modern' && model.appPrint
        ? renderAppInvoice(
            {
              title: (model.documentTitle ?? 'Tax Invoice').toUpperCase(),
              partyHeading: model.partyHeading ?? 'Bill To',
              companyName: model.companyName,
              companyAddress: model.companyAddress,
              companyPhone: model.companyPhone,
              companyGstin: model.companyGstin,
              logoSrc: model.logoSrc,
              invoiceNumber: model.invoiceNumber,
              invoiceDate: model.invoiceDateIso ?? model.invoiceDate,
              customerName: model.customerName,
              lines: model.lines.map((l) => ({
                name: l.itemName,
                details: l.details ?? null,
                quantity: l.quantity,
                rate: l.unitPrice,
                amount: l.lineTotal,
              })),
              subtotal: model.subtotal,
              tax: model.taxAmount,
              total: model.totalAmount,
              qr:
                model.qrDataUrl && model.qrAmount
                  ? {
                      dataUrl: model.qrDataUrl,
                      amount: model.qrAmount,
                      upiId: model.qrUpiId,
                    }
                  : null,
              signatureSrc: model.signatureSrc ?? null,
            },
            { ...model.appPrint, printerType: 'regular' },
            invoiceFontFaceCss(),
          )
        : null;
    const html =
      commercial?.html ??
      app?.html ??
      renderInvoiceDocumentHtml({
        ...model,
        layout: templateLayoutFrom(model.appPrint),
      });
    const browser = await getBrowser();
    const page = await browser.newPage();
    try {
      await page.setContent(html, { waitUntil: 'load' });
      await page.evaluate(async () => {
        const doc = (
          globalThis as { document?: { fonts?: { ready?: Promise<void> } } }
        ).document;
        if (doc?.fonts?.ready) {
          await doc.fonts.ready;
        }
      });
      const pdf = await page.pdf(
        commercial
          ? {
              format: 'A4',
              printBackground: true,
              preferCSSPageSize: true,
              displayHeaderFooter: true,
              headerTemplate: '<div></div>',
              footerTemplate: commercial.footerTemplate,
              margin: { top: '0', right: '0', bottom: '0', left: '0' },
            }
          : app?.footerTemplate
            ? {
                width: app.width,
                height: app.height,
                printBackground: true,
                preferCSSPageSize: true,
                displayHeaderFooter: true,
                headerTemplate: '<div></div>',
                footerTemplate: app.footerTemplate,
                margin: { top: '0', right: '0', bottom: '0', left: '0' },
              }
            : app
              ? {
                  width: app.width,
                  height: app.height,
                  printBackground: true,
                  preferCSSPageSize: true,
                  margin: { top: '0', right: '0', bottom: '0', left: '0' },
                }
              : {
                  format: 'A4',
                  printBackground: true,
                  preferCSSPageSize: true,
                  margin: {
                    top: '10mm',
                    right: '10mm',
                    bottom: '10mm',
                    left: '10mm',
                  },
                },
      );
      return Buffer.from(pdf);
    } finally {
      await page.close().catch(() => undefined);
    }
  }
}
