"use client";

import { KeyRound, Pencil, Plus, ShieldOff } from "lucide-react";
import {
  createAdminAction,
  resetAdminPasswordAction,
  resetAdminTwoFactorAction,
  updateAdminAction,
} from "@/actions/admin-actions";
import { Field, FormDialog } from "@/components/app/form-dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import type { AdminUser, RoleItem } from "@/lib/types";

const PASSWORD_HINT = "At least 12 characters, with three of: lowercase, uppercase, digits, symbols. They must change it at first sign-in.";

function RoleSelect({ roles, defaultValue }: { roles: RoleItem[]; defaultValue?: string }) {
  return (
    <NativeSelect className="w-full" id="roleId" name="roleId" defaultValue={defaultValue} required>
      {roles.map((role) => (
        <option key={role.id} value={role.id}>
          {role.name}
        </option>
      ))}
    </NativeSelect>
  );
}

export function CreateAdminDialog({ roles }: { roles: RoleItem[] }) {
  return (
    <FormDialog
      trigger={<Button><Plus /> Add admin</Button>}
      title="Add admin user"
      description="Admins sign in with email, password and an authenticator code."
      submitLabel="Create admin"
      successMessage="Admin created"
      onSubmit={(f) =>
        createAdminAction({
          name: String(f.get("name")),
          email: String(f.get("email")),
          roleId: String(f.get("roleId")),
          password: String(f.get("password")),
        })
      }
    >
      <Field label="Name" htmlFor="name"><Input id="name" name="name" required maxLength={100} /></Field>
      <Field label="Email" htmlFor="email"><Input id="email" name="email" type="email" required autoComplete="off" /></Field>
      <Field label="Role" htmlFor="roleId"><RoleSelect roles={roles} /></Field>
      <Field label="Temporary password" htmlFor="password" hint={PASSWORD_HINT}>
        <Input id="password" name="password" type="password" required minLength={12} autoComplete="new-password" />
      </Field>
    </FormDialog>
  );
}

export function AdminRowActions({
  user,
  roles,
  isSelf,
  canManage,
}: {
  user: AdminUser;
  roles: RoleItem[];
  isSelf: boolean;
  canManage: boolean;
}) {
  if (!canManage) return null;
  return (
    <div className="flex justify-end gap-1">
      <FormDialog
        trigger={<Button variant="ghost" size="icon-sm" aria-label={`Edit ${user.name}`}><Pencil /></Button>}
        title={`Edit ${user.name}`}
        submitLabel="Save"
        successMessage="Admin updated"
        onSubmit={(f) =>
          updateAdminAction(user.id, {
            name: String(f.get("name")),
            ...(isSelf ? {} : { roleId: String(f.get("roleId")) }),
            ...(isSelf ? {} : { isActive: f.get("isActive") === "on" }),
          })
        }
      >
        <Field label="Name" htmlFor={`name-${user.id}`}><Input id={`name-${user.id}`} name="name" defaultValue={user.name} required /></Field>
        {!isSelf && (
          <>
            <Field label="Role" htmlFor="roleId"><RoleSelect roles={roles} defaultValue={user.role.id} /></Field>
            <label className="flex items-center gap-2 text-sm">
              <input type="checkbox" name="isActive" defaultChecked={user.isActive} className="size-4 accent-[var(--brand)]" />
              Active (can sign in)
            </label>
          </>
        )}
      </FormDialog>
      <FormDialog
        trigger={<Button variant="ghost" size="icon-sm" aria-label={`Reset password for ${user.name}`}><KeyRound /></Button>}
        title="Reset password"
        description={`Sets a new temporary password for ${user.email} and signs them out everywhere.`}
        submitLabel="Reset password"
        successMessage="Password reset"
        onSubmit={(f) => resetAdminPasswordAction(user.id, String(f.get("password")))}
      >
        <Field label="New temporary password" htmlFor={`pw-${user.id}`} hint={PASSWORD_HINT}>
          <Input id={`pw-${user.id}`} name="password" type="password" required minLength={12} autoComplete="new-password" />
        </Field>
      </FormDialog>
      {user.totpEnabled && (
        <FormDialog
          trigger={<Button variant="ghost" size="icon-sm" aria-label={`Reset two-factor for ${user.name}`}><ShieldOff /></Button>}
          title="Reset two-factor"
          description={`${user.email} will have to enrol a new authenticator at next sign-in. They are signed out now.`}
          submitLabel="Reset 2FA"
          destructive
          successMessage="Two-factor reset"
          onSubmit={() => resetAdminTwoFactorAction(user.id)}
        >
          <p className="text-sm text-muted-foreground">Use this when someone loses their phone.</p>
        </FormDialog>
      )}
    </div>
  );
}
