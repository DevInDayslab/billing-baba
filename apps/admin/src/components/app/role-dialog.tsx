"use client";

import { Pencil, Plus } from "lucide-react";
import { createRoleAction, updateRoleAction } from "@/actions/admin-actions";
import { Field, FormDialog } from "@/components/app/form-dialog";
import { PermissionPicker } from "@/components/app/permission-picker";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import type { PermissionInfo, RoleItem } from "@/lib/types";

export function RoleDialog({
  role,
  permissions,
}: {
  role?: RoleItem;
  permissions: PermissionInfo[];
}) {
  const editing = !!role;
  return (
    <FormDialog
      className="sm:max-w-3xl"
      trigger={
        editing ? (
          <Button variant="ghost" size="sm"><Pencil /> Edit</Button>
        ) : (
          <Button><Plus /> New role</Button>
        )
      }
      title={editing ? `Edit ${role.name}` : "New role"}
      description="A role is a named bundle of permissions, for example Sales Manager or Support Agent. Every permission below is enforced by the server, not just hidden in the menu."
      submitLabel={editing ? "Save role" : "Create role"}
      successMessage={editing ? "Role updated" : "Role created"}
      onSubmit={(f) => {
        const values = {
          name: String(f.get("name")),
          description: String(f.get("description") ?? ""),
          permissions: f.getAll("permission").map(String),
        };
        return editing ? updateRoleAction(role.id, values) : createRoleAction(values);
      }}
    >
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Role name" htmlFor="role-name">
          <Input id="role-name" name="name" required minLength={2} defaultValue={role?.name} placeholder="e.g. Regional sales lead" />
        </Field>
        <Field label="Who is this for?" htmlFor="role-desc">
          <Input id="role-desc" name="description" defaultValue={role?.description ?? ""} placeholder="e.g. Runs coupons for the south region" />
        </Field>
      </div>
      <PermissionPicker permissions={permissions} defaultSelected={role?.permissions} />
    </FormDialog>
  );
}
