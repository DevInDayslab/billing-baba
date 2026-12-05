"use client";

import { useState, useTransition } from "react";
import Link from "next/link";
import { MailCheck } from "lucide-react";
import { forgotPasswordAction } from "@/actions/auth";
import { Alert, AlertDescription } from "@/components/ui/alert";
import { Button, buttonVariants } from "@/components/ui/button";
import { Card, CardContent } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";

export function ForgotPasswordForm() {
  const [error, setError] = useState<string | null>(null);
  const [sent, setSent] = useState(false);
  const [pending, start] = useTransition();

  function submit(form: FormData) {
    setError(null);
    start(async () => {
      const res = await forgotPasswordAction(String(form.get("email")));
      if (!res.ok) return setError(res.error);
      setSent(true);
    });
  }

  return (
    <Card className="border-border/80 bg-card/80 backdrop-blur">
      <CardContent className="pt-6">
        {sent ? (
          <div className="grid gap-4 text-center">
            <MailCheck className="mx-auto size-8 text-muted-foreground" />
            <p className="text-sm">
              If that email belongs to an active admin, a reset link is on its way. It expires in 30 minutes.
            </p>
            <Link href="/login" className={buttonVariants({ variant: "outline" })}>Back to sign in</Link>
          </div>
        ) : (
          <form action={submit} className="grid gap-4">
            {error && (
              <Alert variant="destructive" role="alert">
                <AlertDescription>{error}</AlertDescription>
              </Alert>
            )}
            <div className="grid gap-1.5">
              <Label htmlFor="email">Work email</Label>
              <Input id="email" name="email" type="email" autoComplete="username" required autoFocus />
            </div>
            <Button type="submit" size="lg" disabled={pending}>
              {pending ? "Sending…" : "Send reset link"}
            </Button>
            <Link href="/login" className="text-center text-xs text-muted-foreground hover:text-foreground hover:underline">
              Back to sign in
            </Link>
          </form>
        )}
      </CardContent>
    </Card>
  );
}
