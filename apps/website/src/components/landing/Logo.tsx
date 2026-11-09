import { cn } from "@/lib/utils";

export function Logo({ className, inverse = false }: { className?: string; inverse?: boolean }) {
  return (
    <span className={cn("inline-flex items-center gap-2.5", className)}>
      <span
        aria-hidden="true"
        className={cn(
          "grid size-8 place-items-center rounded-md font-display text-[1.05rem] leading-none",
          inverse ? "bg-ink-foreground text-ink" : "bg-primary text-primary-foreground",
        )}
      >
        ₹
      </span>
      <span
        className={cn(
          "font-display text-[1.2rem] font-medium tracking-tight",
          inverse ? "text-ink-foreground" : "text-foreground",
        )}
      >
        Billing Baba
      </span>
    </span>
  );
}
