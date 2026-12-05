import { cn } from "@/lib/utils";

/** The real Billing Baba logo (same artwork as the website and app). */
export function BrandMark({ className }: { className?: string }) {
  return (
    // eslint-disable-next-line @next/next/no-img-element
    <img
      src="/logo.png"
      alt="Billing Baba"
      className={cn("size-9 shrink-0 object-contain", className)}
    />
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
