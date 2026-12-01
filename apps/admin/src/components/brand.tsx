import { cn } from "@/lib/utils";

export function BrandMark({ className }: { className?: string }) {
  return (
    <span
      className={cn(
        "grid size-8 place-items-center rounded-xl bg-gradient-to-br from-[oklch(0.62_0.21_285)] to-[oklch(0.45_0.24_290)] text-sm font-bold text-white shadow-[0_0_24px_-6px_var(--brand)]",
        className,
      )}
      aria-hidden
    >
      B
    </span>
  );
}

export function Wordmark({ className }: { className?: string }) {
  return (
    <span className={cn("flex items-center gap-2.5", className)}>
      <BrandMark />
      <span className="leading-tight">
        <span className="block text-sm font-semibold tracking-tight">Billing Baba</span>
        <span className="block text-[11px] text-muted-foreground">Admin console</span>
      </span>
    </span>
  );
}
