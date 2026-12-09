import type { Metadata } from "next";
import Link from "next/link";
import { Download } from "lucide-react";
import { Pill } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { Pager } from "@/components/app/pagination";
import { UsageSummary } from "@/components/app/usage-stats";
import { RenewalContactDialog } from "@/components/app/renewal-contact-dialog";
import { RenewalReminderButton } from "@/components/app/renewal-reminder-button";
import { RenewalReminderSettingsForm } from "@/components/app/renewal-reminder-settings";
import { SearchBox } from "@/components/app/search-box";
import { EmptyRow, LoadError } from "@/components/app/state";
import { Button, buttonVariants } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { NativeSelect } from "@/components/ui/native-select";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiGet, apiList } from "@/lib/api";
import { can, requireAdmin } from "@/lib/auth";
import { formatDate, formatDateTime } from "@/lib/format";
import { load } from "@/lib/load";
import { channelLabel, outcomeLabel, outcomeTone } from "@/lib/outreach";
import type { ExpiringRow, OfferCoupon, RenewalReminderSettings } from "@/lib/types";
import { cn } from "@/lib/utils";

export const metadata: Metadata = { title: "Licence expiry" };

type SP = { window?: string; days?: string; page?: string; q?: string; contact?: string };

export default async function LicencesPage({ searchParams }: { searchParams: Promise<SP> }) {
  const sp = await searchParams;
  const admin = await requireAdmin();
  const window = sp.window === "expired" ? "expired" : "upcoming";
  const days = [7, 14, 30, 60, 90].includes(Number(sp.days)) ? Number(sp.days) : 30;
  const pageNo = Math.max(1, Number(sp.page) || 1);
  const contact = ["never", "contacted", "followup_due"].includes(sp.contact ?? "") ? sp.contact : undefined;

  const outreach = can(admin, "outreach.view");
  const canLog = can(admin, "outreach.log");
  const canExport = can(admin, "outreach.export");
  const canSend = can(admin, "outreach.send");

  const filters = { window, days, q: sp.q, contact };
  const [result, coupons, reminders] = await Promise.all([
    load(() => apiList<ExpiringRow>("/licences/expiring", { ...filters, page: pageNo, limit: 25 })),
    canLog ? load(() => apiGet<OfferCoupon[]>("/outreach/coupons")) : Promise.resolve(null),
    outreach ? load(() => apiGet<RenewalReminderSettings>("/outreach/reminder-settings")) : Promise.resolve(null),
  ]);
  const couponList = coupons?.ok ? coupons.data : [];

  const exportQs = new URLSearchParams(
    Object.entries(filters).filter(([, v]) => v !== undefined && v !== "").map(([k, v]) => [k, String(v)]),
  ).toString();

  return (
    <>
      <PageHeader
        title="Licence expiry"
        description="Customers whose licence is about to lapse. Call them, offer a coupon, log what happened, and export the list for the sales team."
        actions={
          canExport && (
            <a href={`/licences/export?${exportQs}`} className={cn(buttonVariants({ variant: "outline" }))}>
              <Download /> Export CSV
            </a>
          )
        }
      />

      {reminders?.ok && (
        <Card className="mb-6">
          <CardHeader>
            <CardTitle>Automatic WhatsApp reminders</CardTitle>
            <CardDescription>
              Sends the approved renewal template to customers whose plan ends on the chosen days. At most one reminder per
              customer per day (manual sends count); Apple plans are skipped. Checked every hour.
            </CardDescription>
          </CardHeader>
          <CardContent>
            <RenewalReminderSettingsForm settings={reminders.data} canManage={canSend} />
          </CardContent>
        </Card>
      )}

      <div className="mb-3 flex flex-wrap items-center gap-3">
        <div className="flex rounded-full border bg-card p-0.5 text-xs">
          {(["upcoming", "expired"] as const).map((w) => (
            <Link
              key={w}
              href={`/licences?window=${w}&days=${days}`}
              className={cn("rounded-full px-3 py-1 transition-colors", w === window ? "bg-primary text-primary-foreground" : "text-muted-foreground hover:text-foreground")}
            >
              {w === "upcoming" ? "Expiring soon" : "Recently expired"}
            </Link>
          ))}
        </div>
        <form className="flex flex-wrap items-center gap-2">
          <input type="hidden" name="window" value={window} />
          {sp.q && <input type="hidden" name="q" value={sp.q} />}
          <NativeSelect name="days" defaultValue={String(days)} aria-label="Time window">
            {[7, 14, 30, 60, 90].map((d) => (
              <option key={d} value={d}>{window === "upcoming" ? `Next ${d} days` : `Last ${d} days`}</option>
            ))}
          </NativeSelect>
          {outreach && (
            <>
              <NativeSelect name="contact" defaultValue={contact ?? ""} aria-label="Contact status">
                <option value="">Any contact status</option>
                <option value="never">Never contacted</option>
                <option value="contacted">Contacted</option>
                <option value="followup_due">Follow-up due</option>
              </NativeSelect>
            </>
          )}
          <Button type="submit" variant="secondary">Apply</Button>
        </form>
      </div>

      <SearchBox q={sp.q} placeholder="Search name, phone or email" hidden={{ window, days: String(days), contact }} />

      {!result.ok ? (
        <LoadError status={result.status} message={result.message} />
      ) : (
        <Card className="gap-0 overflow-hidden py-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Customer</TableHead>
                <TableHead>{window === "upcoming" ? "Expires" : "Expired"}</TableHead>
                {outreach && <TableHead>Usage</TableHead>}
                {outreach && <TableHead>Last contact</TableHead>}
                {outreach && <TableHead>Follow-up</TableHead>}
                <TableHead className="w-28 text-right">Action</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {result.data.data.map((r) => {
                const n = Math.abs(r.daysLeft);
                return (
                  <TableRow key={r.id}>
                    <TableCell>
                      <Link href={`/accounts/${r.id}`} className="font-medium hover:underline">{r.name || "Unnamed"}</Link>
                      <div className="font-mono text-xs text-muted-foreground">{r.phone}</div>
                    </TableCell>
                    <TableCell>
                      <div>{formatDate(r.planExpiresAt)}</div>
                      <Pill tone={window === "expired" ? "danger" : n <= 7 ? "warning" : "neutral"}>
                        {window === "expired" ? `${n}d ago` : `${n}d left`}
                      </Pill>
                    </TableCell>
                    {outreach && (
                      <TableCell>
                        <UsageSummary usage={r.usage} />
                      </TableCell>
                    )}
                    {outreach && (
                      <TableCell className="max-w-56">
                        {r.lastContactAt ? (
                          <>
                            <Pill tone={outcomeTone(r.lastOutcome)}>{outcomeLabel(r.lastOutcome)}</Pill>
                            <div className="mt-0.5 text-xs text-muted-foreground">
                              {channelLabel(r.lastChannel)} · {r.lastContactBy ?? "Staff"} · {formatDateTime(r.lastContactAt)}
                              {r.contactCount && r.contactCount > 1 ? ` · ${r.contactCount} contacts` : ""}
                            </div>
                            {r.lastCoupon && <div className="text-xs text-muted-foreground">Offered {r.lastCoupon}</div>}
                          </>
                        ) : (
                          <span className="text-xs text-muted-foreground">Not contacted</span>
                        )}
                      </TableCell>
                    )}
                    {outreach && (
                      <TableCell>
                        {r.followUpAt ? (
                          <Pill tone={r.followUpDue ? "danger" : "neutral"}>
                            {r.followUpDue ? "Due " : ""}{formatDate(r.followUpAt)}
                          </Pill>
                        ) : (
                          <span className="text-xs text-muted-foreground">—</span>
                        )}
                      </TableCell>
                    )}
                    <TableCell className="text-right">
                      <div className="flex justify-end gap-1.5">
                      {canSend && r.phone && <RenewalReminderButton accountId={r.id} name={r.name ?? r.phone} />}
                      {outreach ? (
                        <RenewalContactDialog
                          lead={r}
                          repName={admin.name}
                          coupons={couponList}
                          canLog={canLog}
                        />
                      ) : (
                        <Link href={`/accounts/${r.id}`} className={buttonVariants({ variant: "outline", size: "sm" })}>Open</Link>
                      )}
                      </div>
                    </TableCell>
                  </TableRow>
                );
              })}
            </TableBody>
          </Table>
          {result.data.data.length === 0 && <EmptyRow>Nothing here. No licences match these filters.</EmptyRow>}
        </Card>
      )}
      {result.ok && (
        <Pager
          basePath="/licences"
          params={{ window, days: String(days), q: sp.q, contact }}
          page={result.data.meta.page}
          totalPages={result.data.meta.totalPages}
          total={result.data.meta.total}
        />
      )}
    </>
  );
}
