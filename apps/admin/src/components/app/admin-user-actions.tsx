"use client";

import { useState } from "react";
import Link from "next/link";
import { Copy, History, KeyRound, LogOut, Pencil, Plus, ShieldOff, Wand2 } from "lucide-react";
import { toast } from "sonner";
import {
  createAdminAction,
  resetAdminPasswordAction,
  resetAdminTwoFactorAction,
  revokeAdminSessionsAction,
  updateAdminAction,
} from "@/actions/admin-actions";
import { Field, FormDialog } from "@/components/app/form-dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { NativeSelect } from "@/components/ui/native-select";
import type { AdminUser, PermissionInfo, RoleItem } from "@/lib/types";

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

function generatePassword(): string {
  const sets = ["abcdefghijkmnpqrstuvwxyz", "ABCDEFGHJKLMNPQRSTUVWXYZ", "23456789", "!@#$%&*?"];
  const all = sets.join("");
  const pick = (chars: string) => chars[crypto.getRandomValues(new Uint32Array(1))[0] % chars.length];
  const chars = [...sets.map(pick), ...Array.from({ length: 12 }, () => pick(all))];
  for (let i = chars.length - 1; i > 0; i--) {
    const k = crypto.getRandomValues(new Uint32Array(1))[0] % (i + 1);
    [chars[i], chars[k]] = [chars[k], chars[i]];
  }
  return chars.join("");
}

/** Password field with a strong-password generator and copy button. */
export function TemporaryPasswordField({ id }: { id: string }) {
  const [value, setValue] = useState("");
  const [shown, setShown] = useState(false);
  return (
    <div className="grid gap-2">
      <div className="flex gap-2">
        <Input
          id={id}
          name="password"
          type={shown ? "text" : "password"}
          required
          minLength={12}
          autoComplete="new-password"
          value={value}
          onChange={(e) => setValue(e.target.value)}
          className="font-mono"
        />
        <Button type="button" variant="outline" onClick={() => { setValue(generatePassword()); setShown(true); }}>
          <Wand2 /> Generate
        </Button>
        <Button
          type="button"
          variant="outline"
          size="icon"
          aria-label="Copy password"
          disabled={!value}
          onClick={() => { void navigator.clipboard.writeText(value); toast.success("Password copied"); }}
        >
          <Copy />
        </Button>
      </div>
      <p className="text-xs text-muted-foreground">
        Share it with the person privately (it is shown only now). At their first sign-in they are asked to choose their own password,
        and this temporary one stops working. Later, if they forget it, a super admin sets a new temporary one here. There is no
        email reset yet.
      </p>
    </div>
  );
}

export function CreateAdminDialog({ roles, permissions }: { roles: RoleItem[]; permissions: PermissionInfo[] }) {
  const [roleId, setRoleId] = useState(roles[0]?.id ?? "");
  const role = roles.find((r) => r.id === roleId);
  const labels = (role?.permissions ?? []).map((k) => permissions.find((p) => p.key === k)?.label ?? k);
  return (
    <FormDialog
      className="sm:max-w-xl"
      trigger={<Button><Plus /> Add admin</Button>}
      title="Add admin user"
      description="Give a teammate access to this console. They only see what their role allows."
      submitLabel="Create admin"
      successMessage="Admin created"
      onSubmit={(f) =>
        createAdminAction({
          name: String(f.get("name")),
          email: String(f.get("email")),
          roleId,
          password: String(f.get("password")),
          phone: String(f.get("phone") ?? "").trim() || null,
          note: String(f.get("note") ?? "").trim() || null,
        })
      }
    >
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Full name" htmlFor="name"><Input id="name" name="name" required maxLength={100} /></Field>
        <Field label="Work email" htmlFor="email" hint="They sign in with this."><Input id="email" name="email" type="email" required autoComplete="off" /></Field>
      </div>
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Contact number" htmlFor="phone" hint="Optional. Searchable by admins.">
          <Input id="phone" name="phone" type="tel" maxLength={20} placeholder="+91 98765 43210" />
        </Field>
        <Field label="Assigned to / note" htmlFor="note" hint="Who holds this login, e.g. “Riya, Sales Delhi”.">
          <Input id="note" name="note" maxLength={300} />
        </Field>
      </div>
      <Field label="Role" htmlFor="roleId">
        <NativeSelect className="w-full" id="roleId" value={roleId} onChange={(e) => setRoleId(e.target.value)}>
          {roles.map((r) => (
            <option key={r.id} value={r.id}>{r.name}</option>
          ))}
        </NativeSelect>
      </Field>
      {role && (
        <div className="rounded-xl border bg-muted/30 p-3 text-xs">
          <p className="font-medium text-foreground">{role.name} can:</p>
          <p className="mt-1 text-muted-foreground">{role.description}</p>
          <div className="mt-3 flex flex-wrap gap-1.5">
            {labels.map((l) => (
              <span key={l} className="rounded-md bg-muted px-1.5 py-0.5 text-muted-foreground">{l}</span>
            ))}
          </div>
        </div>
      )}
      <Field label="Temporary password" htmlFor="password">
        <TemporaryPasswordField id="password" />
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
      <Link
        href={`/audit?admin=${user.id}`}
        aria-label={`View activity of ${user.name}`}
        title="View activity"
        className="inline-flex size-7 items-center justify-center rounded-lg text-muted-foreground hover:bg-muted hover:text-foreground"
      >
        <History className="size-4" />
      </Link>
      <FormDialog
        trigger={<Button variant="ghost" size="icon-sm" aria-label={`Edit ${user.name}`}><Pencil /></Button>}
        title={`Edit ${user.name}`}
        submitLabel="Save"
        successMessage="Admin updated"
        onSubmit={(f) =>
          updateAdminAction(user.id, {
            name: String(f.get("name")),
            phone: String(f.get("phone") ?? "").trim() || null,
            note: String(f.get("note") ?? "").trim() || null,
            ...(isSelf ? {} : { roleId: String(f.get("roleId")) }),
            ...(isSelf ? {} : { isActive: f.get("isActive") === "on" }),
          })
        }
      >
        <Field label="Name" htmlFor={`name-${user.id}`}><Input id={`name-${user.id}`} name="name" defaultValue={user.name} required /></Field>
        <Field label="Contact number" htmlFor={`phone-${user.id}`}><Input id={`phone-${user.id}`} name="phone" type="tel" maxLength={20} defaultValue={user.phone ?? ""} /></Field>
        <Field label="Assigned to / note" htmlFor={`note-${user.id}`}><Input id={`note-${user.id}`} name="note" maxLength={300} defaultValue={user.note ?? ""} /></Field>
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
        <Field label="New temporary password" htmlFor={`pw-${user.id}`}>
          <TemporaryPasswordField id={`pw-${user.id}`} />
        </Field>
      </FormDialog>
      <FormDialog
        trigger={<Button variant="ghost" size="icon-sm" aria-label={`Sign ${user.name} out everywhere`} title="Sign out everywhere"><LogOut /></Button>}
        title="Sign out everywhere"
        description={`${user.name} is signed out of every device now and must sign in again. Use this if a laptop is lost or a login may be shared.`}
        submitLabel="Sign out"
        destructive
        successMessage="Signed out everywhere"
        onSubmit={() => revokeAdminSessionsAction(user.id)}
      >
        <p className="text-sm text-muted-foreground">Their password and permissions are unchanged.</p>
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
