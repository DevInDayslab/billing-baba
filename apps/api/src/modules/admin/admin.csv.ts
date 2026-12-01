/**
 * Minimal CSV writer. Cells starting with = + - @ (or tab/CR), unless they are plain numbers or phone numbers, are prefixed
 * with an apostrophe so spreadsheet apps never run them as formulas
 * (CSV injection), which matters because notes and names are user-entered.
 */
export function csvCell(value: unknown): string {
  if (value === null || value === undefined) return '';
  let text = String(value);
  // Phone-like or numeric values ("+91 98765 43210", "-5") are safe and must stay intact.
  const numeric = /^[+-]?\d[\d\s().-]*$/.test(text);
  if (!numeric && /^[=+\-@\t\r]/.test(text)) text = `'${text}`;
  return /[",\n\r]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

export function toCsv(header: string[], rows: unknown[][]): string {
  const lines = [header, ...rows].map((row) => row.map(csvCell).join(','));
  // BOM so Excel opens UTF-8 (names, rupee sign) correctly.
  return `﻿${lines.join('\r\n')}\r\n`;
}
