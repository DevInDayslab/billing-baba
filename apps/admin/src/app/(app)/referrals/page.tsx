import type { Metadata } from "next";
import Link from "next/link";
import { Pill } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { Pager } from "@/components/app/pagination";
import { ReferralRewardDialog } from "@/components/app/referral-reward-dialog";
import { ReferralSettingsForm } from "@/components/app/referral-settings-form";
import { SearchBox } from "@/components/app/search-box";
import { StatCard } from "@/components/app/stat-card";
import { EmptyRow, LoadError } from "@/components/app/state";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiGet, apiList } from "@/lib/api";
import { can, requireAdmin } from "@/lib/auth";
import { formatDate } from "@/lib/format";
import { load } from "@/lib/load";
import type { ReferralOverview, ReferralRow } from "@/lib/types";

export const metadata: Metadata = { title: "Referrals" };

const REWARD: Record<ReferralRow["rewardState"], { label: string; tone: "success" | "warning" | "neutral" }> = {
  none: { label: "Waiting for purchase", tone: "neutral" },
  applied: { label: "Applied", tone: "success" },
  banked: { label: "Banked for next purchase", tone: "warning" },
  capped: { label: "No reward", tone: "neutral" },
};

function Party({ p }: { p: ReferralRow["referrer"] }) {
  return (
    <Link href={`/accounts/${p.id}`} className="hover:underline">
      <div className="font-medium">{p.name ?? "Unnamed"}</div>
      {p.phone && <div className="text-xs text-muted-foreground">{p.phone}</div>}
    </Link>
  );
}

export default async function ReferralsPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string; page?: string }>;
}) {
  const sp = await searchParams;
  const admin = await requireAdmin();
  const canManage = can(admin, "referrals.manage");
  const pageNo = Math.max(1, Number(sp.page) || 1);
  const [overview, list] = await Promise.all([
    load(() => apiGet<ReferralOverview>("/referrals/overview")),
    load(() => apiList<ReferralRow>("/referrals", { q: sp.q, page: pageNo, limit: 25 })),
  ]);

  return (
    <>
      <PageHeader title="Referrals" description="Who referred whom, and the free days each referrer earned." />
      {!overview.ok ? (
        <LoadError status={overview.status} message={overview.message} />
      ) : (
        <div className="mb-6 grid gap-4 lg:grid-cols-[1fr_22rem]">
          <div className="grid content-start gap-4 sm:grid-cols-2 xl:grid-cols-3">
            <StatCard label="Referrals" value={overview.data.totals.referrals.toLocaleString("en-IN")} hint={`${overview.data.totals.referrers} referrers`} />
            <StatCard label="Went on to buy" value={overview.data.totals.purchased.toLocaleString("en-IN")} />
            <StatCard
              label="Reward days given"
              value={overview.data.totals.daysApplied.toLocaleString("en-IN")}
              hint={`${overview.data.totals.daysBanked} days waiting for the referrer's next purchase`}
            />
          </div>
          <Card>
            <CardHeader>
              <CardTitle>Programme settings</CardTitle>
              <CardDescription>Changes apply to future rewards only.</CardDescription>
            </CardHeader>
            <CardContent>
              <ReferralSettingsForm settings={overview.data.settings} canManage={can(admin, "referrals.manage")} />
            </CardContent>
          </Card>
        </div>
      )}

      <SearchBox q={sp.q} placeholder="Search name, phone or referral code" />
      {!list.ok ? (
        <LoadError status={list.status} message={list.message} />
      ) : (
        <>
          <Card className="gap-0 overflow-hidden py-0">
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>Referrer</TableHead>
                  <TableHead>Referred account</TableHead>
                  <TableHead>Code</TableHead>
                  <TableHead>Signed up</TableHead>
                  <TableHead>Bought</TableHead>
                  <TableHead>Reward</TableHead>
                  {canManage && <TableHead className="w-0" />}
                </TableRow>
              </TableHeader>
              <TableBody>
                {list.data.data.map((r) => (
                  <TableRow key={r.id}>
                    <TableCell><Party p={r.referrer} /></TableCell>
                    <TableCell><Party p={r.referee} /></TableCell>
                    <TableCell className="font-mono text-xs">{r.code}</TableCell>
                    <TableCell className="text-muted-foreground">{r.signedUpAt ? formatDate(r.signedUpAt) : "—"}</TableCell>
                    <TableCell className="text-muted-foreground">{r.purchasedAt ? formatDate(r.purchasedAt) : "Not yet"}</TableCell>
                    <TableCell>
                      <Pill tone={REWARD[r.rewardState]?.tone ?? "neutral"}>
                        {r.rewardDays > 0 ? `${r.rewardDays} days · ` : ""}
                        {REWARD[r.rewardState]?.label ?? r.rewardState}
                      </Pill>
                    </TableCell>
                    {canManage && (
                      <TableCell>
                        {r.rewardState !== "applied" && <ReferralRewardDialog referralId={r.id} days={r.rewardDays} />}
                      </TableCell>
                    )}
                  </TableRow>
                ))}
              </TableBody>
            </Table>
            {list.data.data.length === 0 && <EmptyRow>No referrals yet.</EmptyRow>}
          </Card>
          <Pager
            basePath="/referrals"
            params={{ q: sp.q }}
            page={list.data.meta.page}
            totalPages={list.data.meta.totalPages}
            total={list.data.meta.total}
          />
        </>
      )}
    </>
  );
}
