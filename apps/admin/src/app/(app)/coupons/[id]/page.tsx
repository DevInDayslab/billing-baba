import type { Metadata } from "next";
import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import { CouponStatusBadge } from "@/components/app/badges";
import { CouponFormDialog } from "@/components/app/coupon-form-dialog";
import { CouponToggle } from "@/components/app/coupon-toggle";
import { PageHeader } from "@/components/app/page-header";
import { StatCard } from "@/components/app/stat-card";
import { EmptyRow, LoadError } from "@/components/app/state";
import { Card, CardHeader, CardTitle } from "@/components/ui/card";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiGet, getPlanOptions } from "@/lib/api";
import { can, requireAdmin } from "@/lib/auth";
import { formatDate, formatDateTime, formatInr, formatInr2, formatPercent } from "@/lib/format";
import { load } from "@/lib/load";
import type { CouponDetail } from "@/lib/types";

export const metadata: Metadata = { title: "Coupon" };

export default async function CouponPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const admin = await requireAdmin();
  const [result, plans] = await Promise.all([load(() => apiGet<CouponDetail>(`/coupons/${id}`)), getPlanOptions()]);

  const back = (
    <Link href="/coupons" className="mb-3 inline-flex items-center gap-1 text-xs text-muted-foreground hover:text-foreground">
      <ArrowLeft className="size-3.5" /> All coupons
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
  const c = result.data;
  const manage = can(admin, "coupons.manage");
  const completion = c.stats.checkoutsStarted ? c.stats.checkoutsPaid / c.stats.checkoutsStarted : 0;

  return (
    <>
      {back}
      <PageHeader
        title={c.code}
        description={c.description ?? `${c.discountPercent}% off${c.maxDiscountAmount ? `, up to ${formatInr(c.maxDiscountAmount)}` : ""}`}
        actions={
          <>
            <CouponStatusBadge status={c.status} />
            {manage && <CouponFormDialog coupon={c} plans={plans} />}
            {manage && <CouponToggle id={c.id} isActive={c.isActive} />}
          </>
        }
      />
      <div className="grid gap-4">
        <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <StatCard label="Checkouts started" value={c.stats.checkoutsStarted} />
          <StatCard label="Checkouts paid" value={c.stats.checkoutsPaid} hint={`${formatPercent(completion)} completion`} />
          <StatCard label="Discount given" value={formatInr(c.stats.discountGiven)} />
          <StatCard label="Revenue generated" value={formatInr(c.stats.revenue)} />
        </div>

        <Card>
          <CardHeader>
            <CardTitle>Rules</CardTitle>
          </CardHeader>
          <dl className="grid gap-x-8 gap-y-3 px-4 pb-4 text-sm sm:grid-cols-2 lg:grid-cols-3">
            {[
              ["Discount", `${c.discountPercent}%`],
              ["Max discount", c.maxDiscountAmount ? formatInr(c.maxDiscountAmount) : "None"],
              ["Valid from", c.validFrom ? formatDateTime(c.validFrom) : "Immediately"],
              ["Valid until", c.validTo ? formatDateTime(c.validTo) : "No end date"],
              ["Total uses", c.usageLimit ? `${c.stats.checkoutsPaid} of ${c.usageLimit}` : "Unlimited"],
              ["Per account", c.perAccountLimit ?? "Unlimited"],
              [
                "Plans",
                c.applicablePlanIds.length === 0
                  ? "All plans"
                  : c.applicablePlanIds.map((pid) => plans.find((p) => p.id === pid)?.name ?? "Plan").join(", "),
              ],
              ["Created", formatDate(c.createdAt)],
            ].map(([k, v]) => (
              <div key={String(k)}>
                <dt className="text-xs text-muted-foreground">{k}</dt>
                <dd className="font-medium">{v}</dd>
              </div>
            ))}
          </dl>
        </Card>

        <Card className="gap-0 overflow-hidden py-0">
          <CardHeader className="pt-4">
            <CardTitle>Purchases using this coupon</CardTitle>
          </CardHeader>
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Customer</TableHead>
                <TableHead>Date</TableHead>
                <TableHead className="text-right">List price</TableHead>
                <TableHead className="text-right">Discount</TableHead>
                <TableHead className="text-right">Paid</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {c.purchases.map((p) => (
                <TableRow key={p.id}>
                  <TableCell>
                    {p.accountId ? (
                      <Link href={`/accounts/${p.accountId}`} className="font-medium hover:underline">
                        {p.accountName || p.accountPhone || "Account"}
                      </Link>
                    ) : (
                      <span className="text-muted-foreground">Deleted account</span>
                    )}
                  </TableCell>
                  <TableCell className="text-muted-foreground">{formatDateTime(p.redeemedAt)}</TableCell>
                  <TableCell className="text-right tabular-nums">{formatInr2(p.originalAmount)}</TableCell>
                  <TableCell className="text-right tabular-nums">−{formatInr2(p.discountAmount)}</TableCell>
                  <TableCell className="text-right tabular-nums">{formatInr2(p.finalAmount)}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
          {c.purchases.length === 0 && <EmptyRow>No paid purchases yet.</EmptyRow>}
        </Card>
      </div>
    </>
  );
}
