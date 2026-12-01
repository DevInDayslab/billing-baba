"use client";

import { Pencil, Plus } from "lucide-react";
import { createRoleAction, updateRoleAction } from "@/actions/admin-actions";
import { Field, FormDialog } from "@/components/app/form-dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import type { RoleItem } from "@/lib/types";

export function RoleDialog({
  role,
  permissions,
}: {
  role?: RoleItem;
  permissions: { key: string; description: string }[];
}) {
  const editing = !!role;
  return (
    <FormDialog
      trigger={
        editing ? (
          <Button variant="ghost" size="sm"><Pencil /> Edit</Button>
        ) : (
          <Button><Plus /> New role</Button>
        )
      }
      title={editing ? `Edit ${role.name}` : "New role"}
      description="Roles bundle permissions. The API checks them on every request."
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
      <Field label="Name" htmlFor="role-name"><Input id="role-name" name="name" required minLength={2} defaultValue={role?.name} /></Field>
      <Field label="Description" htmlFor="role-desc"><Input id="role-desc" name="description" defaultValue={role?.description ?? ""} /></Field>
      <fieldset className="grid gap-2">
        <legend className="text-sm font-medium">Permissions</legend>
        <div className="grid gap-2 rounded-lg border p-3">
          {permissions.map((p) => (
            <label key={p.key} className="flex items-start gap-2 text-sm">
              <input
                type="checkbox"
                name="permission"
                value={p.key}
                defaultChecked={role?.permissions.includes(p.key)}
                className="mt-0.5 size-4 accent-[var(--brand)]"
              />
              <span>
                <span className="font-mono text-xs">{p.key}</span>
                <span className="block text-xs text-muted-foreground">{p.description}</span>
              </span>
            </label>
          ))}
        </div>
      </fieldset>
    </FormDialog>
  );
}
