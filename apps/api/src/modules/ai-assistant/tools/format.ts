/** Indian digit grouping: 245000 → ₹2,45,000. Tools return this ready-made so the model never formats money itself. */
export function rupees(value: string | number | null | undefined): string {
  const n = typeof value === 'number' ? value : Number(value ?? 0);
  if (!Number.isFinite(n)) return '₹0';
  const negative = n < 0;
  const [intPart = '0', dec] = Math.abs(n).toFixed(2).split('.');
  let grouped = intPart;
  if (intPart.length > 3) {
    const last3 = intPart.slice(-3);
    const rest = intPart.slice(0, -3).replace(/\B(?=(\d{2})+(?!\d))/g, ',');
    grouped = `${rest},${last3}`;
  }
  const decimals = dec && dec !== '00' ? `.${dec}` : '';
  return `${negative ? '-' : ''}₹${grouped}${decimals}`;
}

export const PERIOD_LABELS: Record<string, string> = {
  today: 'Today',
  yesterday: 'Yesterday',
  this_week: 'This week',
  last_week: 'Last week',
  this_month: 'This month',
  last_month: 'Last month',
  this_year: 'This year',
};
