import type { Metadata } from "next";
import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import { LicenceBadge, PaymentStatusBadge, Pill } from "@/components/app/badges";
import { LicenceActions } from "@/components/app/licence-actions";
import { PageHeader } from "@/components/app/page-header";
import { EmptyRow, LoadError } from "@/components/app/state";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiGet } from "@/lib/api";
import { can, requireAdmin } from "@/lib/auth";
import { formatDate, formatDateTime, formatInr, formatInr2 } from "@/lib/format";
import { whatsappNumber } from "@/lib/outreach";
import { StatCard } from "@/components/app/stat-card";
import { UsageCards } from "@/components/app/usage-stats";
import { Smartphone } from "lucide-react";
import { AiAccountCard } from "@/components/app/ai-account-card";
import { load } from "@/lib/load";
import { channelLabel, outcomeLabel, outcomeTone } from "@/lib/outreach";
import type { AccountAi, AccountDetail, ContactHistory } from "@/lib/types";

export const metadata: Metadata = { title: "Account" };

const EVENT_LABELS: Record<string, string> = {
  PURCHASED: "Purchased",
  RENEWED: "Renewed",
  EXPIRED: "Expired",
  DOWNGRADED: "Downgraded",
  CANCELLED: "Cancelled",
  ADMIN_ACTIVATED: "Activated by admin",
  ADMIN_EXTENDED: "Extended by admin",
  ADMIN_REVOKED: "Revoked by admin",
};

function Row({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="flex items-center justify-between gap-4 border-b py-2.5 text-sm last:border-0">
      <dt className="text-muted-foreground">{label}</dt>
      <dd className="text-right font-medium">{children}</dd>
    </div>
  );
}

export default async function AccountPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const admin = await requireAdmin();
  const result = await load(() => apiGet<AccountDetail>(`/accounts/${id}`));
  const aiRes = can(admin, "ai.view") ? await load(() => apiGet<AccountAi>(`/accounts/${id}/ai`)) : null;
  const outreach = can(admin, "outreach.view") ? await load(() => apiGet<ContactHistory>(`/accounts/${id}/contacts`)) : null;

  const back = (
    <Link href="/accounts" className="mb-3 inline-flex items-center gap-1 text-xs text-muted-foreground hover:text-foreground">
      <ArrowLeft className="size-3.5" /> All accounts
    </Link>
  );
  if (!result.ok) {
    return (
      <>
        {back}
        <LoadError status={result.status} message={result.message} />
      </>
    );
  }
  const a = result.data;

  return (
    <>
      {back}
      <PageHeader
        title={a.name || "Unnamed account"}
        description={`${a.phone}${a.email ? ` · ${a.email}` : ""}`}
        actions={
          <>
            <a href={`tel:${a.phone}`} className="inline-flex h-8 items-center gap-1.5 rounded-lg border px-2.5 text-sm hover:bg-muted">Call</a>
            <a href={`https://wa.me/${whatsappNumber(a.phone)}`} target="_blank" rel="noopener noreferrer" className="inline-flex h-8 items-center gap-1.5 rounded-lg border px-2.5 text-sm hover:bg-muted">WhatsApp</a>
            <LicenceBadge licensed={a.licensed} hasHistory={!!a.planExpiresAt} />
          </>
        }
      />
      <div className="mb-4 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard label="Total paid" value={formatInr(a.revenue.totalPaid)} hint={`${a.revenue.paidPayments} paid purchase${a.revenue.paidPayments === 1 ? "" : "s"}`} />
        <StatCard label="Coupon savings" value={formatInr(a.revenue.couponSavings)} hint="Discount they received" />
        <StatCard label="Last active" value={a.activity.lastActiveAt ? formatDate(a.activity.lastActiveAt) : "Never"} hint={`${a.activity.liveSessions} signed-in session${a.activity.liveSessions === 1 ? "" : "s"}`} />
        <StatCard label="First purchase" value={a.revenue.firstPaidAt ? formatDate(a.revenue.firstPaidAt) : "None yet"} hint={a.revenue.lastPaidAt ? `Latest ${formatDate(a.revenue.lastPaidAt)}` : undefined} />
      </div>
      {a.usage && (
        <div className="mb-4">
          <UsageCards usage={a.usage} />
        </div>
      )}
      <div className="grid gap-4 lg:grid-cols-3">
        <Card className="lg:col-span-2">
          <CardHeader>
            <CardTitle>Licence</CardTitle>
            <CardDescription>Current plan and manual actions. Every action is audited.</CardDescription>
          </CardHeader>
          <CardContent className="grid gap-4">
            <dl>
              <Row label="Plan">{a.plan === "no_plan" ? "Free" : a.plan.toUpperCase()}</Row>
              <Row label="Expires">{formatDate(a.planExpiresAt)}</Row>
              <Row label="Customer since">{formatDate(a.createdAt)}</Row>
              <Row label="Language / timezone">{a.language.toUpperCase()} · {a.timezone}</Row>
              <Row label="Account ID"><span className="font-mono text-xs">{a.id}</span></Row>
            </dl>
            <LicenceActions
              accountId={a.id}
              licensed={a.licensed}
              canActivate={can(admin, "licences.activate")}
              canExtend={can(admin, "licences.extend")}
              canRevoke={can(admin, "licences.revoke")}
            />
          </CardContent>
        </Card>
        <Card>
          <CardHeader>
            <CardTitle>Businesses</CardTitle>
            <CardDescription>Profile facts only, no business records</CardDescription>
          </CardHeader>
          <CardContent>
            {a.businesses.length === 0 ? (
              <p className="text-sm text-muted-foreground">No businesses yet.</p>
            ) : (
              <ul className="grid gap-3 text-sm">
                {a.businesses.map((b) => (
                  <li key={b.id} className="grid gap-1 rounded-lg border p-2.5">
                    <div className="flex items-center justify-between gap-2">
                      <span className="truncate font-medium">{b.name}</span>
                      {b.deleted && <Pill tone="danger">Deleted</Pill>}
                    </div>
                    <div className="flex flex-wrap gap-1.5">
                      {b.type && <Pill>{b.type}</Pill>}
                      {b.category && <Pill>{b.category}</Pill>}
                      <Pill tone={b.gstRegistered ? "success" : "neutral"}>{b.gstRegistered ? "GST registered" : "No GSTIN"}</Pill>
                    </div>
                    <div className="text-xs text-muted-foreground">
                      State {b.stateCode} · {b.teamSize} team member{b.teamSize === 1 ? "" : "s"} · {b.invoices.toLocaleString("en-IN")} invoices · since {formatDate(b.createdAt)}
                    </div>
                  </li>
                ))}
              </ul>
            )}
          </CardContent>
        </Card>

        <Card className="gap-0 overflow-hidden py-0 lg:col-span-3">
          <CardHeader className="pt-4">
            <CardTitle>Payments</CardTitle>
          </CardHeader>
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Date</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Provider</TableHead>
                <TableHead>Coupon</TableHead>
                <TableHead className="text-right">List price</TableHead>
                <TableHead className="text-right">Charged</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {a.payments.map((p) => (
                <TableRow key={p.id}>
                  <TableCell>{formatDateTime(p.paidAt ?? p.createdAt)}</TableCell>
                  <TableCell><PaymentStatusBadge status={p.status} /></TableCell>
                  <TableCell className="capitalize">{p.provider}</TableCell>
                  <TableCell>{p.couponCode ? <Pill tone="brand">{p.couponCode}</Pill> : "—"}</TableCell>
                  <TableCell className="text-right tabular-nums text-muted-foreground">{formatInr2(p.originalAmount ?? p.amount)}</TableCell>
                  <TableCell className="text-right tabular-nums">{formatInr2(p.amount)}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
          {a.payments.length === 0 && <EmptyRow>No payments yet.</EmptyRow>}
        </Card>

        {aiRes?.ok && <AiAccountCard ai={aiRes.data} />}

        <Card className="lg:col-span-3">
          <CardHeader>
            <CardTitle>Devices</CardTitle>
            <CardDescription>Where Billing Baba is installed and when it last synced</CardDescription>
          </CardHeader>
          <CardContent>
            {a.activity.devices.length === 0 ? (
              <p className="text-sm text-muted-foreground">No devices have synced yet.</p>
            ) : (
              <ul className="grid gap-2 text-sm sm:grid-cols-2">
                {a.activity.devices.map((d) => (
                  <li key={`${d.name}-${d.platform}`} className="flex items-center gap-3 rounded-lg border p-2.5">
                    <Smartphone className="size-4 shrink-0 text-muted-foreground" />
                    <span className="min-w-0 flex-1">
                      <span className="block truncate font-medium">{d.name}</span>
                      <span className="block text-xs text-muted-foreground">
                        {d.platform} · v{d.appVersion} · {d.lastSyncAt ? `synced ${formatDateTime(d.lastSyncAt)}` : "never synced"}
                      </span>
                    </span>
                  </li>
                ))}
              </ul>
            )}
          </CardContent>
        </Card>

        {outreach?.ok && (
          <Card className="lg:col-span-3">
            <CardHeader>
              <CardTitle>Renewal outreach</CardTitle>
              <CardDescription>
                Log new contacts from the Licence expiry list.
              </CardDescription>
            </CardHeader>
            <CardContent>
              {outreach.data.contacts.length === 0 ? (
                <p className="text-sm text-muted-foreground">Nobody has contacted this customer yet.</p>
              ) : (
                <ol className="grid gap-3 text-sm">
                  {outreach.data.contacts.map((c) => (
                    <li key={c.id}>
                      <div className="flex flex-wrap items-center gap-2">
                        <Pill tone={outcomeTone(c.outcome)}>{outcomeLabel(c.outcome)}</Pill>
                        <span className="text-xs text-muted-foreground">
                          {channelLabel(c.channel)} · {c.adminName ?? "Staff"} · {formatDateTime(c.createdAt)}
                        </span>
                      </div>
                      {c.note && <p className="mt-1">{c.note}</p>}
                      {(c.couponCode || c.followUpAt) && (
                        <p className="text-xs text-muted-foreground">
                          {c.couponCode ? `Offered ${c.couponCode}. ` : ""}
                          {c.followUpAt ? `Follow up ${formatDate(c.followUpAt)}.` : ""}
                        </p>
                      )}
                    </li>
                  ))}
                </ol>
              )}
            </CardContent>
          </Card>
        )}

        <Card className="lg:col-span-3">
          <CardHeader>
            <CardTitle>Licence history</CardTitle>
          </CardHeader>
          <CardContent>
            {a.history.length === 0 ? (
              <p className="text-sm text-muted-foreground">No licence events yet.</p>
            ) : (
              <ol className="relative grid gap-4 border-l pl-5">
                {a.history.map((h) => {
                  const reason = typeof h.metadata?.reason === "string" ? h.metadata.reason : null;
                  return (
                    <li key={h.id} className="relative text-sm">
                      <span className="absolute -left-[25px] top-1.5 size-2 rounded-full bg-brand" />
                      <div className="font-medium">{EVENT_LABELS[h.event] ?? h.event}</div>
                      <div className="text-xs text-muted-foreground">
                        {formatDateTime(h.createdAt)}
                        {reason ? ` · ${reason}` : ""}
                      </div>
                    </li>
                  );
                })}
              </ol>
            )}
          </CardContent>
        </Card>
      </div>
    </>
  );
}
