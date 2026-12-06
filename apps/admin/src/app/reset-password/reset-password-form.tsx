"use client";

import { useState, useTransition } from "react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { resetPasswordAction } from "@/actions/auth";
import { Field } from "@/components/app/form-dialog";
import { PasswordInput } from "@/components/app/password-input";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";

export function ResetPasswordForm({ token }: { token: string }) {
  const router = useRouter();
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();

  function submit(form: FormData) {
    setError(null);
    const next = String(form.get("next"));
    if (next !== String(form.get("confirm"))) return setError("The passwords do not match.");
    start(async () => {
      const res = await resetPasswordAction(token, next);
      if (!res.ok) return setError(res.error);
      toast.success("Password changed. Sign in with your new password.");
      router.replace("/login");
    });
  }

  return (
    <Card className="border-border/80 bg-card/80 backdrop-blur">
      <CardContent className="pt-6">
        {!token ? (
          <div className="grid gap-3 text-center text-sm">
            <p>This link is missing its code. Open the link from the email again, or ask for a new one.</p>
            <Link href="/forgot-password" className="text-xs underline">Ask for a new link</Link>
          </div>
        ) : (
          <form action={submit} className="grid gap-4">
            {error && (
              <Alert variant="destructive" role="alert">
                <AlertDescription>
                  {error}{" "}
                  <Link href="/forgot-password" className="underline">Ask for a new link</Link>
                </AlertDescription>
              </Alert>
            )}
            <Field label="New password" htmlFor="next" hint="At least 12 characters, with three of: lowercase, uppercase, digits, symbols.">
              <PasswordInput id="next" name="next" autoComplete="new-password" required minLength={12} autoFocus />
            </Field>
            <Field label="Confirm new password" htmlFor="confirm">
              <PasswordInput id="confirm" name="confirm" autoComplete="new-password" required minLength={12} />
            </Field>
            <Button type="submit" size="lg" disabled={pending}>
              {pending ? "Saving…" : "Set new password"}
            </Button>
          </form>
        )}
      </CardContent>
    </Card>
  );
}
