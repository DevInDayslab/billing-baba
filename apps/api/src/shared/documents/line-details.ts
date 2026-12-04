/**
 * Optional per-line details of a sales document (invoice, quotation, challan):
 * the same fields the app's line editor has. Purchase lines have none.
 */
export type LineDetails = {
  serialNo?: string | null;
  batchNo?: string | null;
  modelNo?: string | null;
  mfgDate?: string | null;
  expDate?: string | null;
  size?: string | null;
};

/** Display order and labels (shared by WhatsApp previews and PDFs). */
const FIELDS: [keyof LineDetails, string, string][] = [
  ['serialNo', 'Serial', 'serial_no'],
  ['batchNo', 'Batch', 'batch_no'],
  ['modelNo', 'Model', 'model_no'],
  ['mfgDate', 'Mfg', 'mfg_date'],
  ['expDate', 'Exp', 'exp_date'],
  ['size', 'Size', 'size'],
];

const clean = (v: unknown): string | null =>
  typeof v === 'string' && v.trim() ? v.trim() : null;

/** "Serial: A1 · Batch: B7 · Exp: 2027-03", or null when nothing is set. */
export function formatLineDetails(d: LineDetails | null | undefined): string | null {
  if (!d) return null;
  const parts = FIELDS.flatMap(([key, label]) => {
    const v = clean(d[key]);
    return v ? [`${label}: ${v}`] : [];
  });
  return parts.length ? parts.join(' · ') : null;
}

/** From a snake_case line (API record or model arguments); undefined when empty. */
export function lineDetailsFromRow(
  row: Record<string, unknown>,
): LineDetails | undefined {
  const out: LineDetails = {};
  for (const [key, , snake] of FIELDS) {
    const v = clean(row[snake]);
    if (v) out[key] = v;
  }
  return Object.keys(out).length ? out : undefined;
}

/** To the snake_case fields of the sales add-line body (only the set ones). */
export function lineDetailsToApi(
  d: LineDetails | null | undefined,
): Record<string, string> {
  const out: Record<string, string> = {};
  if (!d) return out;
  for (const [key, , snake] of FIELDS) {
    const v = clean(d[key]);
    if (v) out[snake] = v;
  }
  return out;
}

/** All six line columns from a stored line record (unset ones become null). */
export function lineDetailsColumns(row: Record<string, unknown>): {
  [K in keyof LineDetails]-?: string | null;
} {
  return {
    serialNo: clean(row.serial_no),
    batchNo: clean(row.batch_no),
    modelNo: clean(row.model_no),
    mfgDate: clean(row.mfg_date),
    expDate: clean(row.exp_date),
    size: clean(row.size),
  };
}
