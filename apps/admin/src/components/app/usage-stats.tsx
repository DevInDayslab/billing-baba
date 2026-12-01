import { formatDate } from "@/lib/format";
import type { UsageStats } from "@/lib/types";

const fmt = (n: number) => new Intl.NumberFormat("en-IN").format(n);

/** Invoice counts only (finalised sales invoices); no amounts or customer data. */
export function UsageSummary({ usage }: { usage: UsageStats | null | undefined }) {
  if (!usage) return <span className="text-xs text-muted-foreground">—</span>;
  const idle = usage.last30Days === 0;
  return (
    <div className="grid gap-0.5">
      <div className="flex items-baseline gap-1.5">
        <span className={idle ? "font-semibold text-warning" : "font-semibold"}>{fmt(usage.last30Days)}</span>
        <span className="text-xs text-muted-foreground">invoices in 30d</span>
      </div>
      <div className="text-xs text-muted-foreground">
        {fmt(usage.thisLicencePeriod)} this licence · {fmt(usage.lifetime)} total
      </div>
      <div className="text-xs text-muted-foreground">
        {usage.lastInvoiceAt ? `Last invoice ${formatDate(usage.lastInvoiceAt)}` : "No invoices yet"}
      </div>
    </div>
  );
}

export function UsageCards({ usage }: { usage: UsageStats | null | undefined }) {
  if (!usage) return null;
  const items = [
    ["Last 30 days", usage.last30Days],
    ["Last 12 months", usage.last12Months],
    ["This licence period", usage.thisLicencePeriod],
    ["Lifetime", usage.lifetime],
  ] as const;
  return (
    <section className="grid gap-2 rounded-xl border p-3">
      <div className="flex items-baseline justify-between gap-2">
        <h3 className="text-sm font-medium">How much they use Billing Baba</h3>
        <span className="text-xs text-muted-foreground">Sales invoices issued</span>
      </div>
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        {items.map(([label, value]) => (
          <div key={label} className="rounded-lg bg-muted/50 p-2">
            <div className="text-lg font-semibold tabular-nums">{fmt(value)}</div>
            <div className="text-[11px] text-muted-foreground">{label}</div>
          </div>
        ))}
      </div>
      <p className="text-xs text-muted-foreground">
        {usage.lastInvoiceAt ? `Last invoice on ${formatDate(usage.lastInvoiceAt)}.` : "They have not issued any invoice yet."}
        {usage.last30Days === 0 && usage.lifetime > 0 ? " No activity in the last 30 days: ask if something is blocking them." : ""}
      </p>
    </section>
  );
}
