import type { AppConfig } from '../../config/app_config';
import { extensionFor } from '../drive/drive.service';
import { createShortLink } from './short-links';

const titleCase = (s: string) =>
  s
    .toLowerCase()
    .replace(
      /(^|[\s&(/:.-])([a-z])/g,
      (_m, a: string, b: string) => `${a}${b.toUpperCase()}`,
    );

const clean = (s: string) =>
  s
    .replace(/[\\/:*?"<>|\u0000-\u001f]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

const DOC_LABEL: Record<string, string> = {
  estimate: 'Quotation',
  delivery_challan: 'Delivery Challan',
  tax_invoice: 'Invoice',
  bill_of_supply: 'Invoice',
  purchase_bill: 'Purchase Bill',
};

/** "Quotation EST5 - Veer Singh.pdf" */
export function documentFileName(
  type: string,
  number: string,
  partyName: string,
): string {
  const label = DOC_LABEL[type] ?? 'Document';
  return `${clean(`${label} ${number} - ${titleCase(partyName)}`).slice(0, 120)}.pdf`;
}

/** "Sharma Traders GST Registration Certificate.pdf" */
export function driveFileName(title: string, mimeType: string): string {
  const base = clean(title).slice(0, 110) || 'File';
  const ext = extensionFor(mimeType);
  return base.toLowerCase().endsWith(`.${ext}`) ? base : `${base}.${ext}`;
}

/**
 * WhatsApp shows the last part of the file link as the file name, and storage links end in an id.
 * This wraps a signed storage link in one of ours that ends in the readable name.
 */
export async function namedFileLink(
  config: Pick<AppConfig, 'publicApiUrl' | 'apiPrefix'>,
  url: string,
  fileName: string,
): Promise<string> {
  if (!config.publicApiUrl) return url;
  const token = await createShortLink(url);
  return `${config.publicApiUrl.replace(/\/$/, '')}${config.apiPrefix}/drive/dl/${dlPath(token, fileName)}`;
}

/** The part of a /drive/dl link after "/drive/dl/": "<token>/<file name>". Template buttons end in it. */
export function dlPath(token: string, fileName: string): string {
  return `${token}/${encodeURIComponent(fileName)}`;
}
