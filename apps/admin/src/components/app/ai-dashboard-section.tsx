import Link from "next/link";
import { Bot } from "lucide-react";
import { Pill } from "@/components/app/badges";
import { AiPricingNote } from "@/components/app/ai-pricing-note";
import { AiUsageChart } from "@/components/app/dashboard-charts";
import { StatCard } from "@/components/app/stat-card";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { cn } from "@/lib/utils";
import { formatInr, formatNumber } from "@/lib/format";
import type { AiOverview } from "@/lib/types";

const inr2 = (n: number) => `₹${n.toLocaleString("en-IN", { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
const tokens = (n: number) => (n >= 1_000_000 ? `${(n / 1_000_000).toFixed(1)}M` : n >= 1000 ? `${(n / 1000).toFixed(0)}k` : String(n));

export const AI_RANGE_OPTIONS = [
  { value: "7", label: "7 days" },
  { value: "30", label: "30 days" },
  { value: "90", label: "90 days" },
  { value: "180", label: "6 months" },
  { value: "365", label: "1 year" },
  { value: "all", label: "All time" },
];

export function AiDashboardSection({ data, range, aiRange }: { data: AiOverview; range: number; aiRange: string }) {
  const t = data.totals;
  const periodLabel = AI_RANGE_OPTIONS.find((o) => o.value === aiRange)?.label ?? `${data.rangeDays} days`;
  const short = data.allTime ? "all time" : aiRange === "180" ? "6 mo" : aiRange === "365" ? "1 yr" : `${aiRange}d`;
  return (
    <section className="grid gap-4">
      <div id="ai" className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex items-center gap-2">
          <Bot className="size-5 text-brand" />
          <h2 className="text-lg font-semibold tracking-tight">Billing Baba AI</h2>
        </div>
        <div className="flex flex-wrap rounded-full border bg-card p-0.5 text-xs" role="group" aria-label="AI period">
          {AI_RANGE_OPTIONS.map((o) => (
            <Link
              key={o.value}
              href={`/?range=${range}&aiRange=${o.value}#ai`}
              scroll={false}
              className={cn("rounded-full px-3 py-1 transition-colors", o.value === aiRange ? "bg-primary text-primary-foreground" : "text-muted-foreground hover:text-foreground")}
            >
              {o.label}
            </Link>
          ))}
        </div>
      </div>
      <p className="-mt-2 text-xs text-muted-foreground">Only customers with an active paid licence can use the AI. Customers listed as &ldquo;licence since lapsed&rdquo; used it while licensed.</p>
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard label={`AI messages · ${short}`} value={formatNumber(t.turns)} hint={`${formatNumber(data.lifetime.turns)} all time`} />
        <StatCard label="Customers using AI" value={formatNumber(data.activeUsers)} hint={`${formatNumber(data.lifetime.users)} ever`} />
        <StatCard label={`Estimated cost · ${short}`} value={inr2(t.costInr)} hint={`${inr2(data.lifetime.costInr)} all time`} />
        <StatCard label="Cost per active customer" value={inr2(data.costPerActiveUserInr)} hint={`${inr2(data.costPerTurnInr)} per message · ${tokens(t.inputTokens + t.outputTokens)} tokens`} />
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        <Card className="lg:col-span-2">
          <CardHeader>
            <CardTitle>AI messages {data.bucket === "day" ? "per day" : data.bucket === "week" ? "per week" : "per month"}</CardTitle>
            <CardDescription>Conversations handled, {periodLabel.toLowerCase()}</CardDescription>
          </CardHeader>
          <CardContent>
            <AiUsageChart data={data.series} bucket={data.bucket} />
          </CardContent>
        </Card>
        <Card>
          <CardHeader>
            <CardTitle>By plan</CardTitle>
            <CardDescription>Who is using it, and what it costs</CardDescription>
          </CardHeader>
          <CardContent className="grid gap-3">
            {data.byPlan.length === 0 && <p className="text-sm text-muted-foreground">No AI usage in this period.</p>}
            {data.byPlan.map((b) => (
              <div key={b.bucket} className="grid gap-0.5 rounded-lg border p-2.5 text-sm">
                <div className="flex items-center justify-between">
                  <span className="font-medium">{b.bucket}</span>
                  <span className="tabular-nums">{inr2(b.costInr)}</span>
                </div>
                <span className="text-xs text-muted-foreground">{b.users} customers · {formatNumber(b.turns)} messages · {tokens(b.tokens)} tokens</span>
              </div>
            ))}
          </CardContent>
        </Card>
      </div>

      <Card className="gap-0 overflow-hidden py-0">
        <CardHeader className="pt-4">
          <CardTitle>Heaviest AI users</CardTitle>
          <CardDescription>Top 10 by tokens, {periodLabel.toLowerCase()}, with cost against what their plan earns</CardDescription>
        </CardHeader>
        <Table>
          <TableHeader>
            <TableRow>
              <TableHead>Customer</TableHead>
              <TableHead className="text-right">Messages</TableHead>
              <TableHead className="text-right">Tokens</TableHead>
              <TableHead className="text-right">Est. cost</TableHead>
              {data.topUsers.some((u) => u.planMonthlyInr !== null) && <TableHead className="text-right">Plan / month</TableHead>}
              {data.topUsers.some((u) => u.costShareOfPlan !== null) && <TableHead className="text-right">Cost vs plan</TableHead>}
            </TableRow>
          </TableHeader>
          <TableBody>
            {data.topUsers.map((u) => (
              <TableRow key={u.id}>
                <TableCell>
                  <Link href={`/accounts/${u.id}`} className="font-medium hover:underline">{u.name || u.phone}</Link>
                  <div className="mt-0.5">{u.licensed ? <Pill tone="success">Licensed</Pill> : <Pill tone="warning">Licence lapsed</Pill>}</div>
                </TableCell>
                <TableCell className="text-right tabular-nums">{formatNumber(u.turns)}</TableCell>
                <TableCell className="text-right tabular-nums">{tokens(u.tokens)}</TableCell>
                <TableCell className="text-right tabular-nums">{inr2(u.costInr)}</TableCell>
                {data.topUsers.some((x) => x.planMonthlyInr !== null) && <TableCell className="text-right tabular-nums">{u.planMonthlyInr === null ? "—" : formatInr(u.planMonthlyInr)}</TableCell>}
                {data.topUsers.some((x) => x.costShareOfPlan !== null) && (
                  <TableCell className="text-right">
                    {u.costShareOfPlan === null ? "—" : <Pill tone={u.costShareOfPlan >= 50 ? "danger" : u.costShareOfPlan >= 20 ? "warning" : "success"}>{u.costShareOfPlan}% of plan</Pill>}
                  </TableCell>
                )}
              </TableRow>
            ))}
          </TableBody>
        </Table>
        {data.topUsers.length === 0 && <p className="py-8 text-center text-sm text-muted-foreground">Nobody has used the AI in this period.</p>}
      </Card>
      <AiPricingNote pricing={data.pricing} />
    </section>
  );
}
