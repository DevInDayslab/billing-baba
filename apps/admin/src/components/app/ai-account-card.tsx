import { Bot } from "lucide-react";
import { Pill } from "@/components/app/badges";
import { AiPricingNote } from "@/components/app/ai-pricing-note";
import { AiUsageChart } from "@/components/app/dashboard-charts";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { formatDate, formatInr } from "@/lib/format";
import type { AccountAi, AiTotals } from "@/lib/types";

const inr2 = (n: number) => `₹${n.toLocaleString("en-IN", { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
const tokens = (n: number) => (n >= 1_000_000 ? `${(n / 1_000_000).toFixed(1)}M` : n >= 1000 ? `${(n / 1000).toFixed(0)}k` : String(n));

function Cell({ label, t }: { label: string; t: AiTotals }) {
  return (
    <div className="rounded-lg bg-muted/50 p-2.5">
      <div className="text-xs text-muted-foreground">{label}</div>
      <div className="text-lg font-semibold tabular-nums">{t.turns.toLocaleString("en-IN")} <span className="text-xs font-normal text-muted-foreground">messages</span></div>
      <div className="text-xs text-muted-foreground">{tokens(t.inputTokens + t.outputTokens)} tokens · {inr2(t.costInr)}</div>
    </div>
  );
}

export function AiAccountCard({ ai }: { ai: AccountAi }) {
  const share = ai.costShareOfPlan30d;
  return (
    <Card className="lg:col-span-3">
      <CardHeader>
        <CardTitle className="flex items-center gap-2"><Bot className="size-4 text-brand" /> Billing Baba AI usage</CardTitle>
        <CardDescription>
          {ai.lastUsedOn ? `Last used ${formatDate(ai.lastUsedOn)}.` : "Has not used the AI."}
          {ai.planMonthlyInr !== null ? ` Plan earns ${formatInr(ai.planMonthlyInr)} per month.` : ""}
        </CardDescription>
      </CardHeader>
      <CardContent className="grid gap-4">
        <div className="grid gap-3 sm:grid-cols-3">
          <Cell label="Last 30 days" t={ai.last30Days} />
          <Cell label="Last 90 days" t={ai.last90Days} />
          <Cell label="Lifetime" t={ai.lifetime} />
        </div>
        {share !== null && (
          <p className="text-sm">
            AI cost in the last 30 days is <Pill tone={share >= 50 ? "danger" : share >= 20 ? "warning" : "success"}>{share}% of the monthly plan price</Pill>
          </p>
        )}
        <AiUsageChart data={ai.series} />
        <AiPricingNote pricing={ai.pricing} />
      </CardContent>
    </Card>
  );
}
