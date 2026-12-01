import type { Metadata } from "next";
import Link from "next/link";
import { Pill } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { Pager } from "@/components/app/pagination";
import { SearchBox } from "@/components/app/search-box";
import { EmptyRow, LoadError } from "@/components/app/state";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { NativeSelect } from "@/components/ui/native-select";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiList } from "@/lib/api";
import { formatDate } from "@/lib/format";
import { load } from "@/lib/load";
import type { ExpiringRow } from "@/lib/types";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Licence expiry" };

export default async function LicencesPage({
  searchParams,
}: {
  searchParams: Promise<{ window?: string; days?: string; page?: string; q?: string }>;
}) {
  const sp = await searchParams;
  const window = sp.window === "expired" ? "expired" : "upcoming";
  const days = [7, 14, 30, 60, 90].includes(Number(sp.days)) ? Number(sp.days) : 30;
  const pageNo = Math.max(1, Number(sp.page) || 1);
  const result = await load(() => apiList<ExpiringRow>("/licences/expiring", { window, days, q: sp.q, page: pageNo, limit: 25 }));

  return (
    <>
      <PageHeader
        title="Licence expiry"
        description="Accounts whose licence is about to lapse, or lapsed recently. Reminders are not sent from here yet."
      />
      <div className="mb-4 flex flex-wrap items-center gap-3">
        <div className="flex rounded-full border bg-card p-0.5 text-xs">
          {(["upcoming", "expired"] as const).map((w) => (
            <Link
              key={w}
              href={`/licences?window=${w}&days=${days}`}
              className={cn(
                "rounded-full px-3 py-1 capitalize transition-colors",
                w === window ? "bg-primary text-primary-foreground" : "text-muted-foreground hover:text-foreground",
              )}
            >
              {w === "upcoming" ? "Expiring soon" : "Recently expired"}
            </Link>
          ))}
        </div>
        <form className="flex items-center gap-2">
          <input type="hidden" name="window" value={window} />
          <NativeSelect name="days" defaultValue={String(days)} aria-label="Time window">
            {[7, 14, 30, 60, 90].map((d) => (
              <option key={d} value={d}>
                {window === "upcoming" ? `Next ${d} days` : `Last ${d} days`}
              </option>
            ))}
          </NativeSelect>
          <Button type="submit" variant="secondary">Apply</Button>
        </form>
      </div>

      <SearchBox q={sp.q} placeholder="Search name, phone or email" hidden={{ window, days: String(days) }} />
      {!result.ok ? (
        <LoadError status={result.status} message={result.message} />
      ) : (
        <Card className="gap-0 overflow-hidden py-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Account</TableHead>
                <TableHead>Phone</TableHead>
                <TableHead>Billing</TableHead>
                <TableHead>{window === "upcoming" ? "Expires" : "Expired"}</TableHead>
                <TableHead className="text-right">{window === "upcoming" ? "Days left" : "Days ago"}</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {result.data.data.map((r) => {
                const n = Math.abs(r.daysLeft);
                return (
                  <TableRow key={r.id}>
                    <TableCell>
                      <Link href={`/accounts/${r.id}`} className="font-medium hover:underline">{r.name || "Unnamed"}</Link>
                      <div className="text-xs text-muted-foreground">{r.email ?? "No email"}</div>
                    </TableCell>
                    <TableCell className="font-mono text-xs">{r.phone}</TableCell>
                    <TableCell className="capitalize text-muted-foreground">{r.provider ?? "—"}</TableCell>
                    <TableCell>{formatDate(r.planExpiresAt)}</TableCell>
                    <TableCell className="text-right">
                      <Pill tone={window === "expired" ? "danger" : n <= 7 ? "warning" : "neutral"}>{n}d</Pill>
                    </TableCell>
                  </TableRow>
                );
              })}
            </TableBody>
          </Table>
          {result.data.data.length === 0 && <EmptyRow>Nothing here. No licences in this window.</EmptyRow>}
        </Card>
      )}
      {result.ok && (
        <Pager
          basePath="/licences"
          params={{ window, days: String(days), q: sp.q }}
          page={result.data.meta.page}
          totalPages={result.data.meta.totalPages}
          total={result.data.meta.total}
        />
      )}
    </>
  );
}
