import type { Metadata } from "next";
import { Lock } from "lucide-react";
import { Pill } from "@/components/app/badges";
import { PageHeader } from "@/components/app/page-header";
import { DeleteRoleButton } from "@/components/app/delete-role-button";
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
      {result.ok && (
        <Card className="mb-4">
          <CardContent className="grid gap-1 py-4 text-sm text-muted-foreground">
            <p>
              <span className="font-medium text-foreground">How access works:</span> every admin has exactly one role.
              The <span className="text-foreground">Super admin</span> (the owner or CEO) sees everything and manages the team.
              Everyone else sees only what their role allows, for example Sales can run coupons but cannot touch licences, and Finance sees revenue but cannot change anything.
            </p>
            <p>Need something in between? Create a custom role and tick exactly the permissions you want.</p>
          </CardContent>
        </Card>
      )}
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
                    <span key={p} title={p} className="rounded-md bg-muted px-1.5 py-0.5 text-[11px] text-muted-foreground">
                      {result.data.permissions.find((x) => x.key === p)?.label ?? p}
                    </span>
                  ))}
                </div>
                {manage && !role.isSystem && (
                  <div className="flex gap-1"><RoleDialog role={role} permissions={result.data.permissions} /><DeleteRoleButton id={role.id} name={role.name} userCount={role.userCount} /></div>
                )}
              </CardContent>
            </Card>
          ))}
        </div>
      )}
    </>
  );
}
