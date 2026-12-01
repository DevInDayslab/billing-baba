import type { Metadata } from "next";
import Link from "next/link";
import { CouponFormDialog } from "@/components/app/coupon-form-dialog";
import { CouponStatusBadge } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { SearchBox } from "@/components/app/search-box";
import { EmptyRow, LoadError } from "@/components/app/state";
import { Card } from "@/components/ui/card";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiGet, getPlanOptions } from "@/lib/api";
import { can, requireAdmin } from "@/lib/auth";
import { formatDate, formatInr } from "@/lib/format";
import { load } from "@/lib/load";
import type { CouponListItem } from "@/lib/types";

export const metadata: Metadata = { title: "Coupons" };

export default async function CouponsPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string }>;
}) {
  const { q } = await searchParams;
  const admin = await requireAdmin();
  const [result, plans] = await Promise.all([load(() => apiGet<CouponListItem[]>("/coupons", { q })), getPlanOptions()]);

  return (
    <>
      <PageHeader
        title="Coupons"
        description="Percentage discounts at Razorpay checkout. Usage counts only paid checkouts."
        actions={can(admin, "coupons.manage") && <CouponFormDialog plans={plans} />}
      />
      <SearchBox q={q} placeholder="Search coupon code or description" />
      {!result.ok ? (
        <LoadError status={result.status} message={result.message} />
      ) : (
        <Card className="gap-0 overflow-hidden py-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Code</TableHead>
                <TableHead>Discount</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Valid until</TableHead>
                <TableHead className="text-right">Started</TableHead>
                <TableHead className="text-right">Paid</TableHead>
                <TableHead className="text-right">Discount given</TableHead>
                <TableHead className="text-right">Revenue</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {result.data.map((c) => (
                <TableRow key={c.id}>
                  <TableCell>
                    <Link href={`/coupons/${c.id}`} className="font-mono text-sm font-medium hover:underline">
                      {c.code}
                    </Link>
                    {c.description && <div className="max-w-56 truncate text-xs text-muted-foreground">{c.description}</div>}
                  </TableCell>
                  <TableCell className="tabular-nums">
                    {c.discountPercent}%{c.maxDiscountAmount ? <span className="text-xs text-muted-foreground"> up to {formatInr(c.maxDiscountAmount)}</span> : null}
                  </TableCell>
                  <TableCell><CouponStatusBadge status={c.status} /></TableCell>
                  <TableCell className="text-muted-foreground">{c.validTo ? formatDate(c.validTo) : "No end"}</TableCell>
                  <TableCell className="text-right tabular-nums">{c.stats.checkoutsStarted}</TableCell>
                  <TableCell className="text-right tabular-nums">
                    {c.stats.checkoutsPaid}
                    {c.usageLimit ? <span className="text-muted-foreground"> / {c.usageLimit}</span> : null}
                  </TableCell>
                  <TableCell className="text-right tabular-nums">{formatInr(c.stats.discountGiven)}</TableCell>
                  <TableCell className="text-right tabular-nums">{formatInr(c.stats.revenue)}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
          {result.data.length === 0 && <EmptyRow>No coupons yet. Create the first one.</EmptyRow>}
        </Card>
      )}
    </>
  );
}
