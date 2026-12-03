import type { Metadata } from "next";
import Link from "next/link";
import { Search } from "lucide-react";
import { EmptyRow, LoadError } from "@/components/app/state";
import { LicenceBadge } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { Pager } from "@/components/app/pagination";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiList } from "@/lib/api";
import { formatDate } from "@/lib/format";
import { load } from "@/lib/load";
import type { AccountRow } from "@/lib/types";

export const metadata: Metadata = { title: "Accounts" };

export default async function AccountsPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string; status?: string; page?: string }>;
}) {
  const { q, status, page } = await searchParams;
  const pageNo = Math.max(1, Number(page) || 1);
  const result = await load(() => apiList<AccountRow>("/accounts", { q, status, page: pageNo, limit: 25 }));

  return (
    <>
      <PageHeader title="Accounts" description="Search customer accounts and their licence status." />
      <form className="mb-4 flex flex-wrap gap-2" role="search">
        <div className="relative min-w-60 flex-1 sm:max-w-sm">
          <Search className="pointer-events-none absolute top-1/2 left-2.5 size-4 -translate-y-1/2 text-muted-foreground" />
          <Input name="q" defaultValue={q} placeholder="Search name, phone, email or ID" className="pl-8" />
        </div>
        <NativeSelect name="status" defaultValue={status ?? ""} aria-label="Licence status">
          <option value="">All licences</option>
          <option value="licensed">Licensed</option>
          <option value="lapsed">Lapsed</option>
          <option value="free">Never paid</option>
        </NativeSelect>
        <Button type="submit" variant="secondary">Search</Button>
      </form>

      {!result.ok ? (
        <LoadError status={result.status} message={result.message} />
      ) : (
        <Card className="gap-0 overflow-hidden py-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Account</TableHead>
                <TableHead>Phone</TableHead>
                <TableHead>Licence</TableHead>
                <TableHead>Expires</TableHead>
                <TableHead className="text-right">Businesses</TableHead>
                {result.ok && result.data.data[0]?.ai && <TableHead className="text-right">AI · 30d</TableHead>}
                <TableHead>Joined</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {result.data.data.map((a) => (
                <TableRow key={a.id}>
                  <TableCell>
                    <Link href={`/accounts/${a.id}`} className="font-medium hover:underline">
                      {a.name || "Unnamed"}
                    </Link>
                    <div className="text-xs text-muted-foreground">{a.email ?? "No email"}</div>
                  </TableCell>
                  <TableCell className="font-mono text-xs">{a.phone}</TableCell>
                  <TableCell>
                    <LicenceBadge licensed={a.licensed} hasHistory={!!a.planExpiresAt} />
                  </TableCell>
                  <TableCell className="text-muted-foreground">{formatDate(a.planExpiresAt)}</TableCell>
                  <TableCell className="text-right tabular-nums">{a.businesses}</TableCell>
                  {a.ai && (
                    <TableCell className="text-right tabular-nums">
                      {a.ai.turns}
                      <div className="text-xs text-muted-foreground">₹{a.ai.costInr.toFixed(2)}</div>
                    </TableCell>
                  )}
                  <TableCell className="text-muted-foreground">{formatDate(a.createdAt)}</TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
          {result.data.data.length === 0 && <EmptyRow>No accounts match your search.</EmptyRow>}
        </Card>
      )}
      {result.ok && (
        <Pager
          basePath="/accounts"
          params={{ q, status }}
          page={result.data.meta.page}
          totalPages={result.data.meta.totalPages}
          total={result.data.meta.total}
        />
      )}
    </>
  );
}
