import type { AppPrintSettings } from './app-template.renderer';

/**
 * The app's Print settings (Settings > Print > Regular) applied to the
 * GST commercial and Modern templates: orientation, text sizes and what
 * the company block shows. Same mapping as the app's own prints
 * (apps/client `PrintTemplateLayout`).
 */
export type TemplateLayout = {
  landscape: boolean;
  /** Invoice text size: small 0.88, medium 1 (template default), large 1.15. */
  bodyZoom: number;
  /** Company text size: small 0.76, medium 0.88, large 1 (template default). */
  companyZoom: number;
  showCompanyName: boolean;
  showLogo: boolean;
  showAddress: boolean;
  showPhone: boolean;
  showGstin: boolean;
  /** Terms printed under the totals, or null when off or empty. */
  terms: string | null;
};

const BODY_ZOOM = { small: 0.88, medium: 1, large: 1.15 } as const;
const COMPANY_ZOOM = { small: 0.76, medium: 0.88, large: 1 } as const;

export function templateLayoutFrom(
  s: AppPrintSettings | null | undefined,
): TemplateLayout {
  const terms = s?.printTermsAndConditions
    ? s.termsAndConditions.trim().slice(0, 600)
    : '';
  return {
    landscape: s?.orientation === 'landscape',
    bodyZoom: BODY_ZOOM[s?.invoiceTextSize ?? 'medium'] ?? 1,
    companyZoom: COMPANY_ZOOM[s?.companyTextSize ?? 'large'] ?? 1,
    showCompanyName: s?.printCompanyName ?? true,
    showLogo: s?.printCompanyLogo ?? true,
    showAddress: s?.printAddress ?? true,
    showPhone: s?.printPhone ?? true,
    showGstin: s?.printGstin ?? true,
    terms: terms || null,
  };
}

/** CSS number without trailing zeros ("1.15", "0.661"). */
export const zoomCss = (n: number) => String(Number(n.toFixed(3)));
