/**
 * Pure rules for turning a vendor item plus Gemini's answer into a master
 * library row. Vendor values win when valid; Gemini fills the gaps.
 */
import { isEligibleForExternalLookup } from './barcode-confidence';
import { normalizeMoney } from './inventory.utils';

export type VendorProduct = {
  name: string;
  category: string | null;
  brand: string | null;
  hsnCode: string | null;
  mrp: string | null;
  taxRate: string | null;
  baseUnit: string;
  barcode: string | null;
  businessCategory: string | null;
};

/** Gemini's answer for one product. Every value is untrusted. */
export type Enrichment = {
  isProduct?: boolean;
  canonicalName?: unknown;
  brand?: unknown;
  industry?: unknown;
  category?: unknown;
  mrp?: unknown;
  hsnCode?: unknown;
  taxRate?: unknown;
  baseUnit?: unknown;
};

export type TaxonomyPair = { industry: string; category: string };

export type LibraryDraft = TaxonomyPair & {
  brand: string | null;
  name: string;
  mrp: string | null;
  salePrice: string;
  hsnCode: string | null;
  taxRate: string | null;
  baseUnit: string;
  barcode: string | null;
};

/** Details that can end up empty; the unit always has a default. */
export const DETAIL_FIELDS = ['brand', 'mrp', 'hsnCode', 'taxRate'] as const;
export type DetailField = (typeof DETAIL_FIELDS)[number];

const FALLBACK_LABEL = 'Others';
const GST_SLABS = [0, 0.25, 3, 5, 12, 18, 28, 40];
const MAX_MRP = 10_000_000;

const UNIT_ALIASES: Record<string, string> = {
  piece: 'pcs',
  pieces: 'pcs',
  pc: 'pcs',
  packet: 'pkt',
  pack: 'pkt',
  pac: 'pkt',
  litre: 'ltr',
  liter: 'ltr',
  btl: 'bottle',
};

function cleanText(value: unknown, maxLength: number): string | null {
  if (typeof value !== 'string') return null;
  const text = value.replace(/\s+/g, ' ').trim();
  return text.length > 0 && text.length <= maxLength ? text : null;
}

/** Title-cases text typed in a single case; mixed case is left alone. */
function titleCase(value: string): string {
  if (value !== value.toUpperCase() && value !== value.toLowerCase()) {
    return value;
  }
  return value
    .toLowerCase()
    .split(' ')
    .map((word) =>
      /^\d/.test(word)
        ? word.replace(/(\d)l$/, '$1L')
        : word.charAt(0).toUpperCase() + word.slice(1),
    )
    .join(' ');
}

function numbersIn(value: string): string {
  return (value.match(/\d+(?:\.\d+)?/g) ?? []).map(Number).sort().join('|');
}

/** Gemini's spelling is used only when it keeps the vendor's pack sizes. */
function pickName(vendorName: string, suggested: unknown): string {
  const vendor = vendorName.replace(/\s+/g, ' ').trim();
  const candidate = cleanText(suggested, 200);
  if (
    candidate &&
    candidate.length >= 3 &&
    numbersIn(candidate) === numbersIn(vendor)
  ) {
    return titleCase(candidate);
  }
  return titleCase(vendor);
}

function validMrp(value: unknown): string | null {
  if (typeof value !== 'number' && typeof value !== 'string') return null;
  const amount = Number(value);
  if (!Number.isFinite(amount) || amount <= 0 || amount > MAX_MRP) return null;
  return normalizeMoney(amount);
}

function validHsn(value: unknown): string | null {
  const text = cleanText(value, 20)?.replace(/[\s.]/g, '');
  return text && /^\d{4,8}$/.test(text) ? text : null;
}

function validTaxRate(value: unknown): string | null {
  if (typeof value !== 'number' && typeof value !== 'string') return null;
  if (typeof value === 'string' && !value.trim()) return null;
  const rate = Number(value);
  return GST_SLABS.includes(rate) ? normalizeMoney(rate) : null;
}

function validUnit(value: unknown): string | null {
  const unit = cleanText(value, 20)?.toLowerCase();
  if (!unit) return null;
  return UNIT_ALIASES[unit] ?? unit;
}

/** Real GTINs only: in-store codes (13 digits starting with 2) are dropped. */
function validBarcode(value: string | null): string | null {
  const code = value?.trim();
  if (!code || !/^\d+$/.test(code)) return null;
  if (code.length === 13 && code.startsWith('2')) return null;
  return isEligibleForExternalLookup(code) ? code : null;
}

const labelKey = (value: string) =>
  value
    .toLowerCase()
    .replace(/&/g, 'and')
    .replace(/[^\p{L}\p{M}\p{N}]+/gu, '');

/**
 * Places a product in the library taxonomy. A category the vendor chose wins
 * when the library already has it; otherwise Gemini's choice, reusing the
 * library's spelling.
 */
export function alignCategory(
  vendorCategory: string | null,
  suggestion: { industry?: unknown; category?: unknown },
  taxonomy: TaxonomyPair[],
): TaxonomyPair {
  const industry = cleanText(suggestion.industry, 60);
  const category = cleanText(suggestion.category, 60);

  const findCategory = (name: string): TaxonomyPair | undefined => {
    const matches = taxonomy.filter(
      (pair) => labelKey(pair.category) === labelKey(name),
    );
    return (
      matches.find(
        (pair) => industry && labelKey(pair.industry) === labelKey(industry),
      ) ?? matches[0]
    );
  };

  const match =
    (vendorCategory?.trim() ? findCategory(vendorCategory) : undefined) ??
    (category ? findCategory(category) : undefined);
  if (match) {
    return { industry: match.industry, category: match.category };
  }

  const knownIndustry = taxonomy.find(
    (pair) => industry && labelKey(pair.industry) === labelKey(industry),
  )?.industry;

  return {
    industry:
      knownIndustry ?? (industry ? titleCase(industry) : FALLBACK_LABEL),
    category: category ? titleCase(category) : FALLBACK_LABEL,
  };
}

export function buildDraft(
  vendor: VendorProduct,
  ai: Enrichment,
  taxonomy: TaxonomyPair[],
): LibraryDraft {
  const mrp = validMrp(vendor.mrp) ?? validMrp(ai.mrp);
  const vendorBrand = cleanText(vendor.brand, 80);
  const aiBrand = cleanText(ai.brand, 80);

  let brand = vendorBrand ? titleCase(vendorBrand) : aiBrand;
  if (vendorBrand && aiBrand && labelKey(vendorBrand) === labelKey(aiBrand)) {
    brand = aiBrand;
  }

  // "pcs"/"piece" is the item form's default, so Gemini may know better.
  const vendorUnit = validUnit(vendor.baseUnit);
  const aiUnit = validUnit(ai.baseUnit);

  return {
    ...alignCategory(vendor.category, ai, taxonomy),
    brand,
    name: pickName(vendor.name, ai.canonicalName),
    mrp,
    // The vendor's own selling price is never published.
    salePrice: mrp ?? normalizeMoney(0),
    hsnCode: validHsn(vendor.hsnCode) ?? validHsn(ai.hsnCode),
    taxRate: validTaxRate(vendor.taxRate) ?? validTaxRate(ai.taxRate),
    baseUnit:
      vendorUnit && vendorUnit !== 'pcs'
        ? vendorUnit
        : (aiUnit ?? vendorUnit ?? 'pcs'),
    barcode: validBarcode(vendor.barcode),
  };
}

export function missingDetails(draft: LibraryDraft): DetailField[] {
  return DETAIL_FIELDS.filter((field) => draft[field] === null);
}
