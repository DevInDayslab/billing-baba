/**
 * Port of the Billing Baba app's own invoice PDF (InvoicePdfBuilder, "Settings > Print"):
 * a regular A4 layout or a thermal receipt, driven by the owner's synced print settings.
 * Same structure, sizes, borders and fonts as the app so a PDF sent from WhatsApp looks like
 * the one shared from the app.
 */
export type AppPrintSettings = {
  printerType: 'regular' | 'thermal';
  thermalPageSize: 'two_inch' | 'three_inch' | 'four_inch';
  useTextStylingBold: boolean;
  extraLinesAtEnd: number;
  orientation: 'portrait' | 'landscape';
  invoiceTextSize: 'small' | 'medium' | 'large';
  companyTextSize: 'small' | 'medium' | 'large';
  printCompanyName: boolean;
  printCompanyLogo: boolean;
  printAddress: boolean;
  printPhone: boolean;
  printGstin: boolean;
  printTermsAndConditions: boolean;
  termsAndConditions: string;
  /** The bank details / UPI switch; on when the app never sent it. */
  printBankDetails?: boolean;
};

/**
 * Used when the owner never saved print settings that reached the server. The app itself defaults to a
 * thermal receipt, but a document sent to a customer is expected to be a normal A4 page.
 */
export const SERVER_DEFAULT_PRINT: AppPrintSettings = {
  printerType: 'regular',
  thermalPageSize: 'three_inch',
  useTextStylingBold: true,
  extraLinesAtEnd: 0,
  orientation: 'portrait',
  invoiceTextSize: 'medium',
  companyTextSize: 'large',
  printCompanyName: true,
  printCompanyLogo: true,
  printAddress: true,
  printPhone: true,
  printGstin: true,
  printTermsAndConditions: true,
  termsAndConditions: 'Thanks for doing business with us!',
};

const oneOf = <T extends string>(
  v: unknown,
  allowed: readonly T[],
  fb: T,
): T =>
  typeof v === 'string' && (allowed as readonly string[]).includes(v)
    ? (v as T)
    : fb;

/** client_preferences.print_settings as the app writes it (PrintSettingsRepository.toCloudJson). */
export function parseAppPrintSettings(
  prefs: Record<string, unknown> | null,
): AppPrintSettings {
  const raw = (prefs?.print_settings ?? null) as Record<string, unknown> | null;
  if (!raw || typeof raw !== 'object') return SERVER_DEFAULT_PRINT;
  const d = SERVER_DEFAULT_PRINT;
  const flag = (k: string, fb: boolean) =>
    typeof raw[k] === 'boolean' ? (raw[k] as boolean) : fb;
  const sizes = ['small', 'medium', 'large'] as const;
  return {
    printerType: oneOf(raw.printerType, ['regular', 'thermal'], d.printerType),
    thermalPageSize: oneOf(
      raw.thermalPageSize,
      ['two_inch', 'three_inch', 'four_inch'],
      d.thermalPageSize,
    ),
    useTextStylingBold: flag('useTextStylingBold', true),
    printBankDetails: flag('printBankDetails', true),
    extraLinesAtEnd: Math.max(
      0,
      Math.min(20, Math.round(Number(raw.extraLinesAtEnd) || 0)),
    ),
    orientation: oneOf(
      raw.orientation,
      ['portrait', 'landscape'],
      d.orientation,
    ),
    invoiceTextSize: oneOf(raw.invoiceTextSize, sizes, d.invoiceTextSize),
    companyTextSize: oneOf(raw.companyTextSize, sizes, d.companyTextSize),
    printCompanyName: flag('printCompanyName', true),
    printCompanyLogo: flag('printCompanyLogo', true),
    printAddress: flag('printAddress', true),
    printPhone: flag('printPhone', true),
    printGstin: flag('printGstin', true),
    printTermsAndConditions: flag('printTermsAndConditions', true),
    termsAndConditions:
      typeof raw.termsAndConditions === 'string'
        ? raw.termsAndConditions.slice(0, 600)
        : d.termsAndConditions,
  };
}

export type AppInvoiceData = {
  title: string;
  partyHeading: string;
  companyName: string;
  companyAddress: string | null;
  companyPhone: string | null;
  companyGstin: string | null;
  logoSrc: string | null;
  invoiceNumber: string;
  /** ISO date or already formatted; shown as dd MMM yyyy when parseable. */
  invoiceDate: string;
  customerName: string | null;
  lines: {
    name: string;
    details?: string | null;
    quantity: string;
    rate: string;
    amount: string;
  }[];
  subtotal: string;
  tax: string;
  total: string;
  /** UPI "scan to pay" block for unpaid or partly paid documents. */
  qr?: { dataUrl: string; amount: string; upiId: string | null } | null;
  signatureSrc?: string | null;
};

export type AppPdfLayout = {
  html: string;
  /** Page footer (page numbers) for the A4 layout; the page then uses top/bottom margins. */
  footerTemplate?: string;
  /** CSS lengths for page.pdf. */
  width: string;
  height: string;
};

const esc = (v: string) =>
  v
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');

/** "Rs 1,23,456.00" like the app (NumberFormat en_IN, symbol "Rs "). */
export function appMoney(value: string): string {
  const n = Number.parseFloat(value);
  if (!Number.isFinite(n)) return esc(value);
  return `Rs ${n.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
}

const qty = (v: string) => {
  const n = Number.parseFloat(v);
  if (!Number.isFinite(n)) return esc(v);
  return Number.isInteger(n) ? String(n) : String(Number(n.toFixed(3)));
};

const SIZE_PT = { small: 8, medium: 10, large: 12 } as const;
const ROLL_MM = { two_inch: 62, three_inch: 80, four_inch: 92 } as const;

import { BRAND_LOGO_DATA_URI } from './brand-logo';
import {
  appAmountWords,
  lineDetailsHtml,
} from './commercial-template.renderer';

function fontCss(): string {
  return `* { box-sizing: border-box; } html, body { margin: 0; padding: 0; background: #fff; }
    body { font-family: 'BB Inter', 'BB Noto Sans', Arial, sans-serif; font-weight: 600; color: #000; }
    p { margin: 0; } .b { font-weight: 700; }`;
}

function dateText(iso: string, withTime: boolean): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return esc(iso);
  const day = d.toLocaleDateString('en-GB', {
    timeZone: 'Asia/Kolkata',
    day: '2-digit',
    month: 'short',
    year: 'numeric',
  });
  if (!withTime) return day;
  return `${day}, ${d.toLocaleTimeString('en-US', { timeZone: 'Asia/Kolkata', hour: '2-digit', minute: '2-digit' })}`;
}

function logoHtml(
  s: AppPrintSettings,
  data: AppInvoiceData,
  bigFont: number,
): string {
  if (!s.printCompanyLogo) return '';
  if (data.logoSrc)
    return `<img src="${data.logoSrc}" style="width:32pt;height:32pt;object-fit:contain" alt="" />`;
  const initial = (data.companyName.trim()[0] ?? 'B').toUpperCase();
  return `<div style="width:32pt;height:32pt;border-radius:50%;background:rgba(21,101,192,0.12);display:flex;align-items:center;justify-content:center;font-size:${bigFont}pt;font-weight:700">${esc(initial)}</div>`;
}

export function renderAppInvoice(
  data: AppInvoiceData,
  s: AppPrintSettings,
  fontFaceCss: string,
): AppPdfLayout {
  return s.printerType === 'thermal'
    ? renderThermal(data, s, fontFaceCss)
    : renderRegular(data, s, fontFaceCss);
}

function renderRegular(
  data: AppInvoiceData,
  s: AppPrintSettings,
  fontFaceCss: string,
): AppPdfLayout {
  const body = SIZE_PT[s.invoiceTextSize];
  const comp = SIZE_PT[s.companyTextSize];
  const landscape = s.orientation === 'landscape';
  const rupee = (v: string) => {
    const n = Number.parseFloat(v);
    if (!Number.isFinite(n)) return esc(v);
    return `₹${n.toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
  };
  const rows = data.lines
    .map(
      (l, i) => `<tr>
        <td class="c">${i + 1}</td>
        <td class="d">${esc(l.name)}${lineDetailsHtml(l.details)}</td>
        <td class="c">${qty(l.quantity)}</td>
        <td class="r">${rupee(l.rate)}</td>
        <td class="r">${rupee(l.amount)}</td></tr>`,
    )
    .join('');
  const initial = (data.companyName.trim()[0] ?? 'B').toUpperCase();
  const logo = !s.printCompanyLogo
    ? ''
    : data.logoSrc
      ? `<img src="${data.logoSrc}" style="width:48pt;height:48pt;object-fit:contain;margin-right:12pt" alt="" />`
      : `<div style="width:40pt;height:40pt;border-radius:50%;background:#e3f2fd;color:#1565c0;display:flex;align-items:center;justify-content:center;font-weight:700;font-size:${comp}pt;margin-right:12pt">${esc(initial)}</div>`;
  const html = `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8" /><title>${esc(data.title)} ${esc(data.invoiceNumber)}</title><style>
    ${fontFaceCss}
    ${fontCss()}
    @page { size: A4 ${landscape ? 'landscape' : 'portrait'}; margin: 14mm 0 16mm 0; }
    body { padding: 0 15mm; font-size: ${body}pt; line-height: 1.35; }
    .money { font-family: 'BB Noto Sans', 'BB Inter', Arial, sans-serif; }
    .muted { color: #616161; }
    .label { font-size: 7.5pt; color: #616161; text-transform: uppercase; letter-spacing: 0.04em; }
    .bar { height: 5pt; background: #1565c0; }
    .row { display: flex; align-items: flex-start; gap: 16pt; }
    .cards { display: flex; gap: 12pt; height: 58pt; margin-top: 16pt; }
    .card { flex: 1; border: 0.5pt solid #e0e0e0; border-radius: 4pt; padding: 10pt; }
    .card.tint { background: #e3f2fd; border: none; text-align: right; }
    table { width: 100%; border-collapse: collapse; table-layout: fixed; margin-top: 14pt; border-bottom: 0.5pt solid #e0e0e0; }
    th { background: #e3f2fd; color: #1565c0; font-size: 8.5pt; text-align: left; padding: 6pt; font-weight: 700; }
    td { padding: 6pt; border-top: 0.5pt solid #e0e0e0; vertical-align: middle; font-size: ${body}pt; }
    tr { break-inside: avoid; }
    .c { text-align: center; } .r { text-align: right; }
    th.c { text-align: center; } th.r { text-align: right; }
    td.d { overflow-wrap: break-word; }
    .totals { margin: 10pt 0 0 auto; width: 210pt; break-inside: avoid; }
    .trow { display: flex; justify-content: space-between; padding: 3pt 0; }
    .grand { margin-top: 4pt; padding: 6pt 8pt; background: #1565c0; color: #fff; border-radius: 3pt; display: flex; justify-content: space-between; font-weight: 700; }
    .sig { margin: 64pt 0 0 auto; width: 170pt; border-top: 0.5pt solid #e0e0e0; padding-top: 5pt; text-align: center; font-size: 8pt; color: #616161; break-inside: avoid; }
  </style></head><body>
    <div class="bar"></div>
    <div class="row" style="margin-top:14pt">
      ${logo}
      <div style="flex:1;font-size:${body}pt">
        ${s.printCompanyName ? `<p class="b" style="font-size:${(comp * 1.35).toFixed(1)}pt">${esc(data.companyName)}</p>` : ''}
        ${s.printAddress && data.companyAddress?.trim() ? `<p class="muted" style="margin-top:3pt">${esc(data.companyAddress.trim())}</p>` : ''}
        ${s.printPhone && data.companyPhone?.trim() ? `<p class="muted">Phone: ${esc(data.companyPhone.trim())}</p>` : ''}
        ${s.printGstin && data.companyGstin?.trim() ? `<p class="muted">GSTIN: ${esc(data.companyGstin.trim())}</p>` : ''}
      </div>
      <div style="text-align:right">
        <p class="b" style="font-size:${(comp * 1.45).toFixed(1)}pt;color:#1565c0">${esc(data.title)}</p>
        <p class="b" style="margin-top:4pt">#${esc(data.invoiceNumber)}</p>
        <p class="muted">${dateText(data.invoiceDate, false)}</p>
      </div>
    </div>
    <div class="cards">
      <div class="card"><p class="label">${esc(data.partyHeading)}</p><p class="b" style="margin-top:4pt">${esc(data.customerName?.trim() || 'Walk-in Customer')}</p></div>
      <div class="card tint"><p class="label">Total amount</p><p class="b money" style="margin-top:4pt;color:#1565c0;font-size:${(comp * 1.3).toFixed(1)}pt">${rupee(data.total)}</p></div>
    </div>
    <table>
      <colgroup><col style="width:26pt" /><col style="width:44%" /><col style="width:11%" /><col style="width:18%" /><col style="width:20%" /></colgroup>
      <thead><tr><th class="c">#</th><th>ITEM</th><th class="c">QTY</th><th class="r">RATE</th><th class="r">AMOUNT</th></tr></thead>
      <tbody>${rows}</tbody>
    </table>
    <div class="totals">
      <div class="trow"><span>Subtotal</span><span class="money">${rupee(data.subtotal)}</span></div>
      <div class="trow"><span>Tax</span><span class="money">${rupee(data.tax)}</span></div>
      <div class="grand"><span>Grand Total</span><span class="money">${rupee(data.total)}</span></div>
    </div>
    <p class="label" style="margin-top:10pt">Amount in words</p>
    <p class="b" style="margin-top:2pt">${esc(appAmountWords(data.total))}</p>
    ${s.printTermsAndConditions && s.termsAndConditions.trim() ? `<p class="label" style="margin-top:14pt">Terms &amp; conditions</p><p class="muted" style="margin-top:2pt;white-space:pre-line">${esc(s.termsAndConditions.trim())}</p>` : ''}
    ${
      data.qr
        ? `<div style="display:flex;gap:10pt;align-items:center;margin-top:14pt;border:0.5pt solid #e0e0e0;border-radius:4pt;padding:8pt;width:fit-content;break-inside:avoid"><img src="${data.qr.dataUrl}" width="90" height="90" alt="UPI QR" /><div><p class="b">Scan to pay</p><p class="money">${rupee(data.qr.amount)}</p>${data.qr.upiId ? `<p>UPI: ${esc(data.qr.upiId)}</p>` : ''}</div></div>`
        : ''
    }
    <div class="sig">${data.signatureSrc ? `<img src="${data.signatureSrc}" style="display:block;margin:-50pt auto 6pt auto;max-height:46pt;max-width:150pt" alt="" />` : ''}Authorized Signatory</div>
  </body></html>`;
  const footerTemplate = `<div style="width:100%;padding:0 15mm;box-sizing:border-box;font-size:8pt;color:#616161;font-family:Arial,sans-serif;display:flex;justify-content:space-between;align-items:center"><span style="flex:1">Thank you for your business.</span><span style="display:inline-flex;align-items:center;gap:4px;opacity:0.5"><img src="${BRAND_LOGO_DATA_URI}" style="width:12px;height:12px" /><span>Powered by Billing Baba</span></span><span style="flex:1;text-align:right">Page <span class="pageNumber"></span> of <span class="totalPages"></span></span></div>`;
  return {
    html,
    footerTemplate,
    width: landscape ? '297mm' : '210mm',
    height: landscape ? '210mm' : '297mm',
  };
}

/** The app sizes the roll to the content (see estimateThermalReceiptHeightMm). */
export function thermalHeightMm(
  s: AppPrintSettings,
  itemCount: number,
  hasCustomer: boolean,
): number {
  let lines = 8;
  if (s.printCompanyLogo) lines += 3;
  if (s.printCompanyName) lines += 1.5;
  if (s.printAddress) lines += 2;
  if (s.printGstin) lines += 1.5;
  if (s.printPhone) lines += 1.5;
  if (hasCustomer) lines += 2.5;
  lines += 1;
  lines += itemCount * 2;
  lines += 5;
  if (s.printTermsAndConditions && s.termsAndConditions.trim()) lines += 3;
  lines += s.extraLinesAtEnd;
  return Math.min(380, Math.max(100, lines * 5.5 + 22));
}

function renderThermal(
  data: AppInvoiceData,
  s: AppPrintSettings,
  fontFaceCss: string,
): AppPdfLayout {
  const scale =
    s.thermalPageSize === 'two_inch'
      ? 0.9
      : s.thermalPageSize === 'four_inch'
        ? 1.12
        : 1;
  const base = 9.5 * scale;
  const width = ROLL_MM[s.thermalPageSize];
  const height = Math.round(
    thermalHeightMm(s, data.lines.length, Boolean(data.customerName?.trim())),
  );
  const em = (cls = '') => (s.useTextStylingBold ? 'b' : '') + cls;
  const divider = (before: number, after: number) =>
    `<div style="height:${before}pt"></div><div style="border-top:0.5pt solid #000"></div><div style="height:${after}pt"></div>`;
  const rows = data.lines
    .map(
      (l) => `<tr>
        <td class="item">${esc(l.name)}${lineDetailsHtml(l.details)}</td>
        <td class="c">${qty(l.quantity)}</td>
        <td class="r">${appMoney(l.rate)}</td>
        <td class="r">${appMoney(l.amount)}</td></tr>`,
    )
    .join('');
  const html = `<!DOCTYPE html><html lang="en"><head><meta charset="utf-8" /><title>${esc(data.title)} ${esc(data.invoiceNumber)}</title><style>
    ${fontFaceCss}
    ${fontCss()}
    @page { size: ${width}mm ${height}mm; margin: 6mm 10mm; }
    body { font-size: ${base}pt; line-height: 1.45; }
    .center { text-align: center; }
    .logo { display: flex; justify-content: center; margin-bottom: 6pt; }
    table { width: 100%; border-collapse: collapse; }
    td, th { text-align: left; vertical-align: top; }
    th { padding: 4pt 0 6pt 0; font-weight: ${s.useTextStylingBold ? 700 : 600}; }
    td { padding: 5pt 0; }
    td.item { width: 100%; min-width: 17mm; overflow-wrap: break-word; }
    td.r, th.r { font-size: 0.9em; }
    th.c, td.c { text-align: center; padding-left: 4pt; padding-right: 4pt; white-space: nowrap; }
    th.r, td.r { text-align: right; padding-right: 1pt; padding-left: 4pt; white-space: nowrap; }
    .trow { display: flex; justify-content: space-between; padding: 3pt 1pt 3pt 0; }
    .trow.big { padding-top: 4pt; padding-bottom: 4pt; }
  </style></head><body>
    ${s.printCompanyLogo ? `<div class="logo">${logoHtml(s, data, base)}</div>` : ''}
    <div class="center">
      ${s.printCompanyName ? `<p class="${em()}" style="font-size:${(base * 1.15).toFixed(2)}pt;margin-bottom:3pt">${esc(data.companyName)}</p>` : ''}
      ${s.printAddress && data.companyAddress?.trim() ? `<p style="margin-bottom:3pt">${esc(data.companyAddress.trim())}</p>` : ''}
      ${s.printGstin && data.companyGstin?.trim() ? `<p style="margin-bottom:3pt">GSTIN: ${esc(data.companyGstin.trim())}</p>` : ''}
      ${s.printPhone && data.companyPhone?.trim() ? `<p>Phone: ${esc(data.companyPhone.trim())}</p>` : ''}
    </div>
    ${divider(14, 10)}
    ${data.title !== 'TAX INVOICE' ? `<p class="center ${em()}" style="margin-bottom:6pt">${esc(data.title)}</p>` : ''}
    <div style="display:flex;justify-content:space-between;gap:6pt">
      <p class="${em()}">No: ${esc(data.invoiceNumber)}</p>
      <p style="font-size:${(base * 0.95).toFixed(2)}pt">${dateText(data.invoiceDate, true)}</p>
    </div>
    ${
      data.customerName?.trim()
        ? `<div style="height:10pt"></div><p class="${em()}">${esc(data.partyHeading.toUpperCase())}:</p><div style="height:3pt"></div><p>${esc(data.customerName.trim())}</p>`
        : ''
    }
    ${divider(10, 10)}
    <table>
      <thead><tr><th>Item</th><th class="c">Qty</th><th class="r">Rate</th><th class="r">Total</th></tr></thead>
      <tbody>${rows}</tbody>
    </table>
    ${divider(10, 6)}
    <div class="trow"><span>Sub Total</span><span>${appMoney(data.subtotal)}</span></div>
    <div class="trow"><span>Tax</span><span>${appMoney(data.tax)}</span></div>
    ${divider(6, 6)}
    <div class="trow big ${em()}"><span>Total Amount</span><span>${appMoney(data.total)}</span></div>
    ${s.printTermsAndConditions && s.termsAndConditions.trim() ? `<div style="height:14pt"></div><p class="center" style="font-size:${(base * 0.9).toFixed(2)}pt;white-space:pre-line">${esc(s.termsAndConditions.trim())}</p>` : ''}
    <div style="height:${14 + s.extraLinesAtEnd * 4 * 2.8346}pt"></div>
  </body></html>`;
  return { html, width: `${width}mm`, height: `${height}mm` };
}
