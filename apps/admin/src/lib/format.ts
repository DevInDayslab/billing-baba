const inr = new Intl.NumberFormat("en-IN", {
  style: "currency",
  currency: "INR",
  maximumFractionDigits: 0,
});
const inr2 = new Intl.NumberFormat("en-IN", {
  style: "currency",
  currency: "INR",
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

export const formatInr = (value: number | string | null | undefined) =>
  inr.format(Number(value ?? 0));
export const formatInr2 = (value: number | string | null | undefined) =>
  inr2.format(Number(value ?? 0));
export const formatNumber = (value: number) =>
  new Intl.NumberFormat("en-IN").format(value);
export const formatPercent = (ratio: number) => `${(ratio * 100).toFixed(1)}%`;

const dateFmt = new Intl.DateTimeFormat("en-IN", {
  day: "2-digit",
  month: "short",
  year: "numeric",
  timeZone: "Asia/Kolkata",
});
const dateTimeFmt = new Intl.DateTimeFormat("en-IN", {
  day: "2-digit",
  month: "short",
  year: "numeric",
  hour: "2-digit",
  minute: "2-digit",
  timeZone: "Asia/Kolkata",
});

export const formatDate = (iso: string | null | undefined) =>
  iso ? dateFmt.format(new Date(iso)) : "—";
export const formatDateTime = (iso: string | null | undefined) =>
  iso ? dateTimeFmt.format(new Date(iso)) : "—";

export function percentChange(current: number, previous: number): string | null {
  if (previous === 0) return current === 0 ? null : "new";
  const delta = ((current - previous) / previous) * 100;
  return `${delta >= 0 ? "+" : ""}${delta.toFixed(0)}%`;
}
