import type { Metadata } from "next";
import Link from "next/link";
import { LoadError } from "@/components/app/state";
import { PageHeader } from "@/components/app/page-header";
import { StatCard } from "@/components/app/stat-card";
import { PlanDistributionChart, RevenueChart, SignupsChart } from "@/components/app/dashboard-charts";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { buttonVariants } from "@/components/ui/button";
import { apiGet } from "@/lib/api";
import { requireAdmin } from "@/lib/auth";
import { formatInr, formatNumber, formatPercent, percentChange } from "@/lib/format";
import { load } from "@/lib/load";
import { AiDashboardSection } from "@/components/app/ai-dashboard-section";
import { can } from "@/lib/auth";
import type { AiOverview, DashboardData } from "@/lib/types";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Dashboard" };

const RANGES = [7, 30, 90];

export default async function DashboardPage({
  searchParams,
}: {
  searchParams: Promise<{ range?: string; aiRange?: string }>;
}) {
  const { range: rawRange, aiRange: rawAiRange } = await searchParams;
  const aiRange = ["7", "30", "90", "180", "365", "all"].includes(rawAiRange ?? "") ? (rawAiRange as string) : "30";
  const range = RANGES.includes(Number(rawRange)) ? Number(rawRange) : 30;
  const admin = await requireAdmin();
  const result = await load(() => apiGet<DashboardData>("/dashboard", { range }));
  const ai = can(admin, "ai.view") ? await load(() => apiGet<AiOverview>("/ai/overview", { range: aiRange })) : null;

  return (
    <>
      <PageHeader
        title={`Welcome back, ${admin.name.split(" ")[0]}`}
        description="Aggregate numbers only. Customers’ business data is never shown here."
        actions={
          <div className="flex rounded-full border bg-card p-0.5 text-xs">
            {RANGES.map((r) => (
              <Link
                key={r}
                href={`/?range=${r}&aiRange=${aiRange}`}
                className={cn(
                  "rounded-full px-3 py-1 transition-colors",
                  r === range ? "bg-primary text-primary-foreground" : "text-muted-foreground hover:text-foreground",
                )}
              >
                {r}d
              </Link>
            ))}
          </div>
        }
      />
      {!result.ok ? (
        <LoadError status={result.status} message={result.message} />
      ) : (
        <Dashboard data={result.data} range={range} ai={ai?.ok ? ai.data : null} aiRange={aiRange} />
      )}
    </>
  );
}

function Dashboard({ data, range, ai, aiRange }: { data: DashboardData; range: number; ai: AiOverview | null; aiRange: string }) {
  const { totals, signups, conversion, revenue, expiring } = data;
  return (
    <div className="grid gap-4">
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard label="Total accounts" value={formatNumber(totals.accounts)} hint={`${formatNumber(totals.businesses)} businesses`} />
        <StatCard label="Licensed accounts" value={formatNumber(totals.licensedAccounts)} hint="Active paid licence today" />
        <StatCard label="Active (30 days)" value={formatNumber(totals.activeAccounts30d)} hint="Signed in or synced recently" />
        <StatCard
          label={`Signups · ${range}d`}
          value={formatNumber(signups.current)}
          trend={percentChange(signups.current, signups.previous)}
          hint={`${formatNumber(signups.previous)} in the previous ${range}d`}
        />
      </div>

      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard
          label="Free → paid · this range"
          value={formatPercent(conversion.rangeRate)}
          hint={`${conversion.rangeSignupsPaid} of ${conversion.rangeSignups} new signups paid`}
        />
        <StatCard
          label="Free → paid · all time"
          value={formatPercent(conversion.overallRate)}
          hint={`${formatNumber(conversion.everPaidAccounts)} accounts have paid`}
        />
        {revenue ? (
          <>
            <StatCard
              label={`Revenue · ${range}d`}
              value={formatInr(revenue.current)}
              trend={percentChange(revenue.current, revenue.previous)}
              hint={`${formatInr(revenue.total)} all time`}
            />
            <StatCard label={`Coupon discounts · ${range}d`} value={formatInr(revenue.couponDiscountGiven)} hint="Given away at checkout" />
          </>
        ) : (
          <>
            <StatCard label="Expiring in 7 days" value={formatNumber(expiring.in7Days)} />
            <StatCard label="Expiring in 30 days" value={formatNumber(expiring.in30Days)} />
          </>
        )}
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        <Card className="lg:col-span-2">
          <CardHeader>
            <CardTitle>New signups</CardTitle>
            <CardDescription>Accounts created per day, last {range} days</CardDescription>
          </CardHeader>
          <CardContent>
            <SignupsChart data={data.signupSeries} />
          </CardContent>
        </Card>
        <Card>
          <CardHeader>
            <CardTitle>Plan distribution</CardTitle>
            <CardDescription>All accounts by licence state</CardDescription>
          </CardHeader>
          <CardContent>
            <PlanDistributionChart data={data.planDistribution} />
          </CardContent>
        </Card>
      </div>

      <div className="grid gap-4 lg:grid-cols-3">
        {revenue && (
          <Card className="lg:col-span-2">
            <CardHeader>
              <CardTitle>Revenue</CardTitle>
              <CardDescription>Paid checkouts per day, last {range} days (₹)</CardDescription>
            </CardHeader>
            <CardContent>
              <RevenueChart data={revenue.series} />
            </CardContent>
          </Card>
        )}
        <Card className={revenue ? "" : "lg:col-span-3"}>
          <CardHeader>
            <CardTitle>Renewals coming up</CardTitle>
            <CardDescription>Licences that will lapse soon</CardDescription>
          </CardHeader>
          <CardContent className="grid gap-3">
            <div className="flex items-baseline justify-between">
              <span className="text-sm text-muted-foreground">Next 7 days</span>
              <span className="text-xl font-semibold tabular-nums">{expiring.in7Days}</span>
            </div>
            <div className="flex items-baseline justify-between">
              <span className="text-sm text-muted-foreground">Next 30 days</span>
              <span className="text-xl font-semibold tabular-nums">{expiring.in30Days}</span>
            </div>
            <Link href="/licences" className={cn(buttonVariants({ variant: "outline" }), "mt-1")}>
              View expiry list
            </Link>
          </CardContent>
        </Card>
      </div>
      {ai && <AiDashboardSection data={ai} range={range} aiRange={aiRange} />}
    </div>
  );
}
