"use client";

import { Area, AreaChart, Bar, BarChart, CartesianGrid, Cell, Pie, PieChart, XAxis, YAxis } from "recharts";
import {
  ChartContainer,
  ChartLegend,
  ChartLegendContent,
  ChartTooltip,
  ChartTooltipContent,
  type ChartConfig,
} from "@/components/ui/chart";

const dayLabel = (value: string) =>
  new Date(`${value}T00:00:00`).toLocaleDateString("en-IN", { day: "numeric", month: "short" });

export function SignupsChart({ data }: { data: { date: string; count: number }[] }) {
  const config = { count: { label: "Signups", color: "var(--chart-1)" } } satisfies ChartConfig;
  return (
    <ChartContainer config={config} className="h-56 w-full">
      <AreaChart data={data} margin={{ left: 0, right: 8, top: 8 }}>
        <defs>
          <linearGradient id="fillSignups" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="var(--color-count)" stopOpacity={0.4} />
            <stop offset="100%" stopColor="var(--color-count)" stopOpacity={0} />
          </linearGradient>
        </defs>
        <CartesianGrid vertical={false} strokeDasharray="3 3" />
        <XAxis dataKey="date" tickFormatter={dayLabel} tickLine={false} axisLine={false} minTickGap={24} tickMargin={8} />
        <YAxis allowDecimals={false} tickLine={false} axisLine={false} width={28} />
        <ChartTooltip content={<ChartTooltipContent labelFormatter={(v) => dayLabel(String(v))} />} />
        <Area dataKey="count" type="monotone" stroke="var(--color-count)" strokeWidth={2} fill="url(#fillSignups)" />
      </AreaChart>
    </ChartContainer>
  );
}

export function RevenueChart({ data }: { data: { date: string; amount: number }[] }) {
  const config = { amount: { label: "Revenue (₹)", color: "var(--chart-2)" } } satisfies ChartConfig;
  return (
    <ChartContainer config={config} className="h-56 w-full">
      <BarChart data={data} margin={{ left: 0, right: 8, top: 8 }}>
        <CartesianGrid vertical={false} strokeDasharray="3 3" />
        <XAxis dataKey="date" tickFormatter={dayLabel} tickLine={false} axisLine={false} minTickGap={24} tickMargin={8} />
        <YAxis tickLine={false} axisLine={false} width={44} tickFormatter={(v) => (v >= 1000 ? `${v / 1000}k` : String(v))} />
        <ChartTooltip content={<ChartTooltipContent labelFormatter={(v) => dayLabel(String(v))} />} />
        <Bar dataKey="amount" fill="var(--color-amount)" radius={[4, 4, 0, 0]} />
      </BarChart>
    </ChartContainer>
  );
}

const PLAN_LABELS: Record<string, string> = {
  pro: "Pro (licensed)",
  gold: "Gold (licensed)",
  platinum: "Platinum (licensed)",
  lapsed: "Lapsed",
  free: "Never paid",
};
const PLAN_COLORS = ["var(--chart-1)", "var(--chart-4)", "var(--chart-3)", "var(--chart-2)", "var(--chart-5)"];

export function PlanDistributionChart({ data }: { data: { label: string; count: number }[] }) {
  const rows = data.map((d, i) => ({
    key: d.label,
    name: PLAN_LABELS[d.label] ?? d.label,
    count: d.count,
    fill: PLAN_COLORS[i % PLAN_COLORS.length],
  }));
  const config = Object.fromEntries(
    rows.map((r) => [r.key, { label: r.name, color: r.fill }]),
  ) satisfies ChartConfig;
  return (
    <ChartContainer config={config} className="mx-auto h-56 w-full">
      <PieChart>
        <ChartTooltip content={<ChartTooltipContent nameKey="key" hideLabel />} />
        <Pie data={rows} dataKey="count" nameKey="key" innerRadius={52} outerRadius={80} strokeWidth={2} paddingAngle={2}>
          {rows.map((r) => (
            <Cell key={r.key} fill={r.fill} />
          ))}
        </Pie>
        <ChartLegend content={<ChartLegendContent nameKey="key" />} />
      </PieChart>
    </ChartContainer>
  );
}

function bucketLabel(value: string, bucket: "day" | "week" | "month") {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return value; // monthly labels are already "Nov 2026"
  const d = dayLabel(value);
  return bucket === "week" ? `Wk ${d}` : d;
}

export function AiUsageChart({
  data,
  bucket = "day",
}: {
  data: { date: string; turns: number; costInr: number }[];
  bucket?: "day" | "week" | "month";
}) {
  const config = {
    turns: { label: bucket === "day" ? "AI messages" : bucket === "week" ? "AI messages (week)" : "AI messages (month)", color: "var(--chart-1)" },
  } satisfies ChartConfig;
  return (
    <ChartContainer config={config} className="h-56 w-full">
      <BarChart data={data} margin={{ left: 0, right: 8, top: 8 }}>
        <CartesianGrid vertical={false} strokeDasharray="3 3" />
        <XAxis dataKey="date" tickFormatter={(v) => bucketLabel(String(v), bucket)} tickLine={false} axisLine={false} minTickGap={24} tickMargin={8} />
        <YAxis allowDecimals={false} tickLine={false} axisLine={false} width={36} />
        <ChartTooltip content={<ChartTooltipContent labelFormatter={(v) => bucketLabel(String(v), bucket)} />} />
        <Bar dataKey="turns" fill="var(--color-turns)" radius={[4, 4, 0, 0]} />
      </BarChart>
    </ChartContainer>
  );
}
