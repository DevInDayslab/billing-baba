import { Badge } from "@/components/ui/badge";
import { cn } from "@/lib/utils";

const tones = {
  success: "bg-success/15 text-success",
  warning: "bg-warning/15 text-warning",
  danger: "bg-destructive/15 text-destructive",
  neutral: "bg-muted text-muted-foreground",
  brand: "bg-accent text-accent-foreground",
} as const;

export function Pill({
  tone = "neutral",
  children,
  className,
}: {
  tone?: keyof typeof tones;
  children: React.ReactNode;
  className?: string;
}) {
  return (
    <Badge variant="secondary" className={cn("rounded-full font-medium", tones[tone], className)}>
      {children}
    </Badge>
  );
}

export function LicenceBadge({ licensed, hasHistory }: { licensed: boolean; hasHistory: boolean }) {
  if (licensed) return <Pill tone="success">Licensed</Pill>;
  return hasHistory ? <Pill tone="warning">Lapsed</Pill> : <Pill>Free</Pill>;
}

export function CouponStatusBadge({ status }: { status: string }) {
  const map: Record<string, keyof typeof tones> = {
    active: "success",
    scheduled: "brand",
    expired: "warning",
    inactive: "neutral",
  };
  return <Pill tone={map[status] ?? "neutral"}>{status[0].toUpperCase() + status.slice(1)}</Pill>;
}

export function PaymentStatusBadge({ status }: { status: string }) {
  const tone = status === "paid" ? "success" : status === "failed" ? "danger" : "neutral";
  return <Pill tone={tone}>{status}</Pill>;
}
