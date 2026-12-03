/** Indian states and union territories with their GST state codes. */
export const GST_STATES: { name: string; code: string; aliases?: string[] }[] =
  [
    {
      name: 'Jammu and Kashmir',
      code: '01',
      aliases: ['j&k', 'jammu', 'kashmir'],
    },
    { name: 'Himachal Pradesh', code: '02', aliases: ['hp'] },
    { name: 'Punjab', code: '03' },
    { name: 'Chandigarh', code: '04' },
    { name: 'Uttarakhand', code: '05', aliases: ['uttaranchal'] },
    { name: 'Haryana', code: '06' },
    { name: 'Delhi', code: '07', aliases: ['new delhi', 'ncr'] },
    { name: 'Rajasthan', code: '08' },
    { name: 'Uttar Pradesh', code: '09', aliases: ['up'] },
    { name: 'Bihar', code: '10' },
    { name: 'Sikkim', code: '11' },
    { name: 'Arunachal Pradesh', code: '12' },
    { name: 'Nagaland', code: '13' },
    { name: 'Manipur', code: '14' },
    { name: 'Mizoram', code: '15' },
    { name: 'Tripura', code: '16' },
    { name: 'Meghalaya', code: '17' },
    { name: 'Assam', code: '18' },
    { name: 'West Bengal', code: '19', aliases: ['wb', 'bengal'] },
    { name: 'Jharkhand', code: '20' },
    { name: 'Odisha', code: '21', aliases: ['orissa'] },
    { name: 'Chhattisgarh', code: '22', aliases: ['cg'] },
    { name: 'Madhya Pradesh', code: '23', aliases: ['mp'] },
    { name: 'Gujarat', code: '24' },
    {
      name: 'Dadra and Nagar Haveli and Daman and Diu',
      code: '26',
      aliases: ['daman', 'diu', 'dadra'],
    },
    { name: 'Maharashtra', code: '27', aliases: ['mh'] },
    { name: 'Karnataka', code: '29' },
    { name: 'Goa', code: '30' },
    { name: 'Lakshadweep', code: '31' },
    { name: 'Kerala', code: '32' },
    { name: 'Tamil Nadu', code: '33', aliases: ['tn'] },
    { name: 'Puducherry', code: '34', aliases: ['pondicherry'] },
    { name: 'Andaman and Nicobar Islands', code: '35', aliases: ['andaman'] },
    { name: 'Telangana', code: '36' },
    { name: 'Andhra Pradesh', code: '37', aliases: ['ap'] },
    { name: 'Ladakh', code: '38' },
  ];

export const BUSINESS_TYPES: { id: string; label: string }[] = [
  { id: 'retail', label: 'Retail shop' },
  { id: 'wholesale', label: 'Wholesale' },
  { id: 'distributor', label: 'Distributor' },
  { id: 'manufacturer', label: 'Manufacturer' },
  { id: 'services', label: 'Services' },
  { id: 'restaurant', label: 'Restaurant or cafe' },
  { id: 'other', label: 'Other' },
];

const norm = (s: string) =>
  s
    .toLowerCase()
    .replace(/[^a-z0-9&ऀ-ॿ ]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

export function isCancel(text: string): boolean {
  return /^\s*(cancel|stop setup|exit|quit|band karo)\s*$/i.test(text);
}

const YES = new Set([
  'yes',
  'y',
  'yeah',
  'yep',
  'ok',
  'okay',
  'haan',
  'han',
  'ha',
  'ji',
  'confirm',
  'sahi',
  'हाँ',
  'हां',
  'जी',
]);
const NO = new Set(['no', 'n', 'nope', 'nahi', 'nahin', 'na', 'नहीं', 'नही']);

/** "1"/"yes" → true, "2"/"no" → false, anything else → null. */
export function parseYesNo(
  text: string,
  yesNumber = '1',
  noNumber = '2',
): boolean | null {
  const t = norm(text);
  if (t === yesNumber || YES.has(t)) return true;
  if (t === noNumber || NO.has(t)) return false;
  return null;
}

/** Picks an option by its number ("2") or by matching its label ("retail"). */
export function parseChoice<T extends { label: string }>(
  text: string,
  options: T[],
): T | null {
  const t = norm(text);
  if (!t) return null;
  const n = /^(\d{1,2})\b/.exec(t)?.[1];
  if (n) return options[Number(n) - 1] ?? null;
  const exact = options.find((o) => norm(o.label) === t);
  if (exact) return exact;
  const matches = options.filter(
    (o) => norm(o.label).includes(t) || t.includes(norm(o.label)),
  );
  return matches.length === 1 ? (matches[0] ?? null) : null;
}

export function matchState(
  text: string,
): { name: string; code: string } | null {
  const t = norm(text);
  if (!t) return null;
  const exact = GST_STATES.find(
    (s) => norm(s.name) === t || s.aliases?.includes(t),
  );
  if (exact) return { name: exact.name, code: exact.code };
  const partial = GST_STATES.filter(
    (s) =>
      norm(s.name).startsWith(t) || (t.length >= 4 && norm(s.name).includes(t)),
  );
  return partial.length === 1 && partial[0]
    ? { name: partial[0].name, code: partial[0].code }
    : null;
}

export function stateFromGstin(
  gstin: string,
): { name: string; code: string } | null {
  const code = gstin.slice(0, 2);
  const state = GST_STATES.find((s) => s.code === code);
  return state ? { name: state.name, code: state.code } : null;
}

export function parseEmail(text: string): string | null {
  const t = text.trim().toLowerCase();
  return /^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$/.test(t) && t.length <= 200
    ? t
    : null;
}

export function cleanText(
  text: string,
  min: number,
  max: number,
): string | null {
  const t = text.replace(/\s+/g, ' ').trim();
  return t.length >= min && t.length <= max ? t : null;
}

export function isSkip(text: string): boolean {
  return /^\s*(skip|later|nahi|no|none|na|-)\s*$/i.test(text);
}

export function formatRupees(price: string): string {
  const n = Number(price);
  if (!Number.isFinite(n)) return price;
  return `₹${n.toLocaleString('en-IN', { maximumFractionDigits: 2 })}`;
}

export function formatDuration(days: number): string {
  if (days >= 360 && days % 365 <= 5)
    return `${Math.round(days / 365)} year${days >= 540 ? 's' : ''}`;
  if (days >= 28 && days % 30 <= 2)
    return `${Math.round(days / 30)} month${days >= 45 ? 's' : ''}`;
  return `${days} days`;
}
