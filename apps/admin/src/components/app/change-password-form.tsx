"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { changePasswordAction } from "@/actions/auth";
import { Field } from "@/components/app/form-dialog";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";

export function ChangePasswordForm({ forced }: { forced: boolean }) {
  const router = useRouter();
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();

  function submit(form: FormData) {
    setError(null);
    const next = String(form.get("next"));
    if (next !== String(form.get("confirm"))) return setError("The new passwords do not match.");
    start(async () => {
      const res = await changePasswordAction(String(form.get("current")), next);
      if (!res.ok) return setError(res.error);
      toast.success("Password changed");
      router.replace("/");
      router.refresh();
    });
  }

  return (
    <form action={submit} className="grid max-w-sm gap-4">
      {forced && (
        <Alert>
          <AlertDescription>You must choose a new password before using the console.</AlertDescription>
        </Alert>
      )}
      {error && (
        <Alert variant="destructive" role="alert">
          <AlertDescription>{error}</AlertDescription>
        </Alert>
      )}
      <Field label="Current password" htmlFor="current">
        <Input id="current" name="current" type="password" autoComplete="current-password" required />
      </Field>
      <Field label="New password" htmlFor="next" hint="At least 12 characters, with three of: lowercase, uppercase, digits, symbols.">
        <Input id="next" name="next" type="password" autoComplete="new-password" required minLength={12} />
      </Field>
      <Field label="Confirm new password" htmlFor="confirm">
        <Input id="confirm" name="confirm" type="password" autoComplete="new-password" required minLength={12} />
      </Field>
      <div><Button type="submit" disabled={pending}>{pending ? "Saving…" : "Change password"}</Button></div>
    </form>
  );
}
