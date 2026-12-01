import type { Metadata } from "next";
import { AdminRowActions, CreateAdminDialog } from "@/components/app/admin-user-actions";
import { Pill } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { SearchBox } from "@/components/app/search-box";
import { EmptyRow, LoadError } from "@/components/app/state";
import { Card } from "@/components/ui/card";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { apiGet } from "@/lib/api";
import { can, requireAdmin } from "@/lib/auth";
import { formatDateTime } from "@/lib/format";
import { load } from "@/lib/load";
import type { AdminUser, RolesResponse } from "@/lib/types";

export const metadata: Metadata = { title: "Admin users" };

export default async function AdminsPage({
  searchParams,
}: {
  searchParams: Promise<{ q?: string }>;
}) {
  const { q } = await searchParams;
  const admin = await requireAdmin();
  const [users, roles] = await Promise.all([
    load(() => apiGet<AdminUser[]>("/admins", { q })),
    load(() => apiGet<RolesResponse>("/roles")),
  ]);
  const manage = can(admin, "admins.manage");

  return (
    <>
      <PageHeader
        title="Admin users"
        description="Staff who can sign in to this console. Customers are never listed here."
        actions={manage && roles.ok && <CreateAdminDialog roles={roles.data.roles} permissions={roles.data.permissions} />}
      />
      <SearchBox q={q} placeholder="Search name, email, phone, note or role" />
      {!users.ok ? (
        <LoadError status={users.status} message={users.message} />
      ) : (
        <Card className="gap-0 overflow-hidden py-0">
          <Table>
            <TableHeader>
              <TableRow>
                <TableHead>Admin</TableHead>
                <TableHead>Contact / assigned to</TableHead>
                <TableHead>Role</TableHead>
                <TableHead>2FA</TableHead>
                <TableHead>Status</TableHead>
                <TableHead>Last sign-in</TableHead>
                <TableHead className="w-32" />
              </TableRow>
            </TableHeader>
            <TableBody>
              {users.data.map((u) => (
                <TableRow key={u.id}>
                  <TableCell>
                    <div className="font-medium">{u.name}{u.id === admin.id && <span className="ml-1.5 text-xs text-muted-foreground">(you)</span>}</div>
                    <div className="text-xs text-muted-foreground">{u.email}</div>
                  </TableCell>
                  <TableCell className="max-w-48">
                    <div className="font-mono text-xs">{u.phone ?? "—"}</div>
                    <div className="truncate text-xs text-muted-foreground">{u.note ?? ""}</div>
                  </TableCell>
                  <TableCell><Pill tone="brand">{u.role.name}</Pill></TableCell>
                  <TableCell>{u.totpEnabled ? <Pill tone="success">On</Pill> : <Pill tone="warning">Not set up</Pill>}</TableCell>
                  <TableCell>
                    {!u.isActive ? <Pill tone="danger">Disabled</Pill> : u.mustChangePassword ? <Pill tone="warning">Password change pending</Pill> : <Pill tone="success">Active</Pill>}
                  </TableCell>
                  <TableCell className="text-muted-foreground">{formatDateTime(u.lastLoginAt)}</TableCell>
                  <TableCell>
                    <AdminRowActions user={u} roles={roles.ok ? roles.data.roles : []} isSelf={u.id === admin.id} canManage={manage && roles.ok} />
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
          {users.data.length === 0 && <EmptyRow>No admins match your search.</EmptyRow>}
        </Card>
      )}
    </>
  );
}
