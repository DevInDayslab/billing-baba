import type { ReactNode } from "react";

import { cn } from "@/lib/utils";

/** Indian-grouped number, e.g. 1,24,180 */
export const inr = (n: number, digits = 0) =>
  n.toLocaleString("en-IN", { minimumFractionDigits: digits, maximumFractionDigits: digits });

/** App-window frame shared by every product mock. */
export function MockWindow({
  title,
  status,
  children,
  className,
  label,
}: {
  title: string;
  status?: ReactNode;
  children: ReactNode;
  className?: string;
  label: string;
}) {
  return (
    <figure
      aria-label={label}
      className={cn("overflow-hidden rounded-xl border border-border bg-card shadow-frame", className)}
    >
      <div className="flex items-center justify-between gap-4 border-b border-border bg-paper-deep px-4 py-2.5">
        <div className="flex min-w-0 items-center gap-3">
          <span className="hidden gap-1.5 sm:flex" aria-hidden="true">
            <span className="size-2.5 rounded-full bg-border" />
            <span className="size-2.5 rounded-full bg-border" />
            <span className="size-2.5 rounded-full bg-border" />
          </span>
          <span className="truncate text-xs font-medium text-muted-foreground">{title}</span>
        </div>
        {status}
      </div>
      {children}
    </figure>
  );
}

export function Chip({
  tone = "neutral",
  children,
  className,
}: {
  tone?: "neutral" | "due" | "ok";
  children: ReactNode;
  className?: string;
}) {
  return (
    <span
      className={cn(
        "inline-flex shrink-0 items-center gap-1.5 whitespace-nowrap rounded-full border px-2.5 py-0.5 text-[0.7rem] font-medium",
        tone === "due" && "border-due/25 bg-due-soft text-due",
        tone === "ok" && "border-primary/20 bg-accent text-accent-foreground",
        tone === "neutral" && "border-border bg-muted text-muted-foreground",
        className,
      )}
    >
      {children}
    </span>
  );
}

/** Small caption under illustrative screens so sample data is never mistaken for real data. */
export function SampleNote({ className, inverse = false }: { className?: string; inverse?: boolean }) {
  return (
    <p className={cn("text-xs", inverse ? "text-ink-muted" : "text-muted-foreground", className)}>
      Screens show sample data.
    </p>
  );
}
