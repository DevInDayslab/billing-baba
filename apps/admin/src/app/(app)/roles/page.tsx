import type { Metadata } from "next";
import { Lock } from "lucide-react";
import { Pill } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { RoleDialog } from "@/components/app/role-dialog";
import { LoadError } from "@/components/app/state";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { apiGet } from "@/lib/api";
import { can, requireAdmin } from "@/lib/auth";
import { load } from "@/lib/load";
import type { RolesResponse } from "@/lib/types";

export const metadata: Metadata = { title: "Roles" };

export default async function RolesPage() {
  const admin = await requireAdmin();
  const result = await load(() => apiGet<RolesResponse>("/roles"));
  const manage = can(admin, "roles.manage");

  return (
    <>
      <PageHeader
        title="Roles & permissions"
        description="Built-in roles are fixed. Create a custom role for anything else."
        actions={manage && result.ok && <RoleDialog permissions={result.data.permissions} />}
      />
      {!result.ok ? (
        <LoadError status={result.status} message={result.message} />
      ) : (
        <div className="grid gap-4 md:grid-cols-2">
          {result.data.roles.map((role) => (
            <Card key={role.id}>
              <CardHeader>
                <div className="flex items-start justify-between gap-2">
                  <div>
                    <CardTitle className="flex items-center gap-2">
                      {role.name}
                      {role.isSystem && <Lock className="size-3.5 text-muted-foreground" aria-label="Built-in role" />}
                    </CardTitle>
                    <CardDescription>{role.description ?? "Custom role"}</CardDescription>
                  </div>
                  <Pill>{role.userCount} {role.userCount === 1 ? "admin" : "admins"}</Pill>
                </div>
              </CardHeader>
              <CardContent className="grid gap-3">
                <div className="flex flex-wrap gap-1.5">
                  {role.permissions.length === 0 && <span className="text-xs text-muted-foreground">No permissions</span>}
                  {role.permissions.map((p) => (
                    <span key={p} className="rounded-md bg-muted px-1.5 py-0.5 font-mono text-[11px] text-muted-foreground">{p}</span>
                  ))}
                </div>
                {manage && !role.isSystem && (
                  <div><RoleDialog role={role} permissions={result.data.permissions} /></div>
                )}
              </CardContent>
            </Card>
          ))}
        </div>
      )}
    </>
  );
}
