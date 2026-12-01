import type { Metadata } from "next";
import { Search } from "lucide-react";
import { AuditDetail } from "@/components/app/audit-detail";
import { Pill } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { Pager } from "@/components/app/pagination";
import { EmptyRow, LoadError } from "@/components/app/state";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiList } from "@/lib/api";
import { formatDateTime } from "@/lib/format";
import { load } from "@/lib/load";
import type { AuditRow } from "@/lib/types";

export const metadata: Metadata = { title: "Audit log" };

const GROUPS = [
  ["outreach", "Renewal outreach"],
  ["", "All actions"],
  ["auth", "Sign-ins & security"],
  ["licence", "Licence actions"],
  ["coupon", "Coupons"],
  ["admin_user", "Admin users"],
  ["role", "Roles"],
  ["account", "Account views"],
];

function tone(action: string) {
  if (action.includes("failed") || action.includes("revoke") || action.includes("deactivate")) return "danger" as const;
  if (action.startsWith("auth")) return "neutral" as const;
  return "brand" as const;
}

export default async function AuditPage({
  searchParams,
}: {
  searchParams: Promise<{ action?: string; q?: string; page?: string; admin?: string }>;
}) {
  const { action, q, page, admin: adminId } = await searchParams;
  const pageNo = Math.max(1, Number(page) || 1);
  const result = await load(() => apiList<AuditRow>("/audit-logs", { action, q, adminUserId: adminId, page: pageNo, limit: 30 }));

  return (
    <>
      <PageHeader title="Audit log" description={adminId ? "Showing one admin's activity. Clear the filter in the address bar to see everyone." : "Every admin action, with who, what and the before/after summary. Read-only."} />
      <form className="mb-4 flex flex-wrap gap-2" role="search">
        <div className="relative min-w-60 flex-1 sm:max-w-sm">
          <Search className="pointer-events-none absolute top-1/2 left-2.5 size-4 -translate-y-1/2 text-muted-foreground" />
          <Input name="q" defaultValue={q} placeholder="Search summary, admin or target ID" className="pl-8" />
        </div>
        <NativeSelect name="action" defaultValue={action ?? ""} aria-label="Action type">
          {GROUPS.map(([value, label]) => (
            <option key={value} value={value}>{label}</option>
          ))}
        </NativeSelect>
        {adminId && <input type="hidden" name="admin" value={adminId} />}
        <Button type="submit" variant="secondary">Filter</Button>
      </form>
      {!result.ok ? (
        <LoadError status={result.status} message={result.message} />
      ) : (
        <Card className="gap-0 overflow-hidden py-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>When</TableHead>
                <TableHead>Admin</TableHead>
                <TableHead>Action</TableHead>
                <TableHead>Summary</TableHead>
                <TableHead className="w-10" />
              </TableRow>
            </TableHeader>
            <TableBody>
              {result.data.data.map((row) => (
                <TableRow key={row.id}>
                  <TableCell className="whitespace-nowrap text-muted-foreground">{formatDateTime(row.createdAt)}</TableCell>
                  <TableCell className="max-w-44 truncate">{row.adminEmail ?? "—"}</TableCell>
                  <TableCell><Pill tone={tone(row.action)} className="font-mono text-[11px]">{row.action}</Pill></TableCell>
                  <TableCell className="max-w-md truncate">{row.summary}</TableCell>
                  <TableCell><AuditDetail row={row} /></TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
          {result.data.data.length === 0 && <EmptyRow>No matching activity.</EmptyRow>}
        </Card>
      )}
      {result.ok && (
        <Pager basePath="/audit" params={{ action, q, admin: adminId }} page={result.data.meta.page} totalPages={result.data.meta.totalPages} total={result.data.meta.total} />
      )}
    </>
  );
}
